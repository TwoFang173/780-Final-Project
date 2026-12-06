import CryptoKit
import Foundation

/// Versioned, local URL-scheme protocol shared by this app and cooperating callers.
/// No HTTP server, API account, network request, clipboard, or temporary export file.
/// Copy this file into a caller target; it has no dependency on the app's report models.
nonisolated enum LocalResultsAPI {
    // Keep protocol identifiers independent of user-facing branding. Lifetime/byte
    // caps bound pending requests and decoding work; they do not guarantee that iOS
    // or another app will accept every URL up to the configured maximum.
    static let scheme = "mystatus"
    static let lifetime: TimeInterval = 120
    static let maximumJSONBytes = 16 * 1_024
    static let maximumCallbackBytes = 32 * 1_024
    private static let callbackHost = "mystatus-results"
    private static let path = "/v1/saved-results"

    /// Correlates one callback with its request and holds only routing/public-key
    /// metadata. Identifiable also gives SwiftUI a stable identity for the consent sheet.
    struct Request: Identifiable, Sendable {
        let id: UUID
        let issuedAt: Int64
        let callback: URL
        let publicKey: Data
        let url: URL

        var expiresAt: Date { Date(timeIntervalSince1970: Double(issuedAt) + lifetime) }
    }

    enum FailureStatus: String, CaseIterable, Sendable {
        case declined
        case noSavedResults = "no_saved_results"
        case unavailable
        case payloadTooLarge = "payload_too_large"
        case expired
    }

    /// Keep success bytes separate from failures so a status cannot be mistaken for
    /// a clinical result. The caller, not this transport helper, validates JSON fields.
    enum Response: Sendable {
        case savedJSON(Data)
        case failure(FailureStatus)
    }

    enum ProtocolError: Error, Equatable {
        case invalidRequest, invalidCallback, expired, payloadTooLarge, invalidResponse
    }

    /// Foundation's URLComponents encodes nested callback URLs and key bytes safely.
    /// The caller keeps its private key in memory and sends only the public half.
    static func makeRequest(
        callback: URL, publicKey: Curve25519.KeyAgreement.PublicKey, now: Date = Date()
    ) throws -> Request {
        let destination = try validatedCallback(callback)
        var components = URLComponents()
        components.scheme = scheme
        components.host = "api"
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "request_id", value: UUID().uuidString.lowercased()),
            URLQueryItem(name: "issued_at", value: String(Int64(now.timeIntervalSince1970))),
            URLQueryItem(name: "callback", value: destination.absoluteString),
            URLQueryItem(name: "public_key", value: encode(publicKey.rawRepresentation))
        ]
        guard let url = components.url else { throw ProtocolError.invalidRequest }
        // Use the inbound validator for locally built requests too, so the example
        // caller cannot generate a URL that the provider interprets differently.
        return try parseRequest(url, now: now)
    }

    /// Treat every deep link as untrusted input. No data is read or sent by this parser.
    static func parseRequest(_ url: URL, now: Date = Date()) throws -> Request {
        guard url.absoluteString.utf8.count <= 4_096,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == scheme,
              components.host?.lowercased() == "api", components.path == path,
              hasNoCredentialsOrFragment(components) else { throw ProtocolError.invalidRequest }
        let fields = try query(components)
        // An exact field set prevents ambiguous parameters/future operations from
        // being silently accepted under this version's narrower consent contract.
        guard Set(fields.keys) == ["request_id", "issued_at", "callback", "public_key"],
              let id = UUID(uuidString: fields["request_id"] ?? ""),
              let issuedAt = Int64(fields["issued_at"] ?? ""),
              let callback = URL(string: fields["callback"] ?? ""),
              let publicKey = decode(fields["public_key"] ?? ""), publicKey.count == 32 else {
            throw ProtocolError.invalidRequest
        }
        let request = Request(
            id: id, issuedAt: issuedAt, callback: try validatedCallback(callback),
            publicKey: publicKey, url: url
        )
        try requireFresh(request, now: now)
        return request
    }

    /// Only an explicitly approved snapshot is passed here by the consent view.
    /// X25519 + HKDF derives a fresh key; AES-GCM encrypts and authenticates the JSON.
    /// URL routing metadata is visible to iOS, but names/results are never plaintext URLs.
    static func successCallback(
        json: Data, for request: Request, now: Date = Date()
    ) throws -> URL {
        try requireFresh(request, now: now)
        guard json.count <= maximumJSONBytes else { throw ProtocolError.payloadTooLarge }
        let privateKey = Curve25519.KeyAgreement.PrivateKey()
        let recipient = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: request.publicKey)
        let key = try symmetricKey(privateKey: privateKey, publicKey: recipient, request: request)
        let sealed = try AES.GCM.seal(json, using: key, authenticating: context(request))
        // CryptoKit's combined representation includes the nonce and authentication
        // tag needed by the receiver. Only ciphertext and public key material travel.
        guard let combined = sealed.combined else { throw ProtocolError.invalidResponse }
        return try callbackURL(for: request, fields: [
            URLQueryItem(name: "status", value: "success"),
            URLQueryItem(name: "sender_key", value: encode(privateKey.publicKey.rawRepresentation)),
            URLQueryItem(name: "payload", value: encode(combined))
        ])
    }

    /// Failure responses contain no report, name, date, key, or PDF information.
    /// They are sent only after a button action, never in response to malformed links.
    static func failureCallback(_ status: FailureStatus, for request: Request) throws -> URL {
        try callbackURL(for: request, fields: [URLQueryItem(name: "status", value: status.rawValue)])
    }

    /// The receiver matches a single pending request before decrypting. It must consume
    /// that request once, clear its private key, and implement its own JSON schema checks.
    /// Encryption does not authenticate the app or laboratory: custom schemes have no
    /// verified owner, and a sender public key is not a signing/identity credential.
    static func decodeCallback(
        _ url: URL, for request: Request, privateKey: Curve25519.KeyAgreement.PrivateKey,
        now: Date = Date()
    ) throws -> Response {
        guard url.absoluteString.utf8.count <= maximumCallbackBytes,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              hasNoCredentialsOrFragment(components) else { throw ProtocolError.invalidResponse }
        let fields = try query(components)
        components.queryItems = nil
        // Match the callback route, request UUID, and key pair before attempting
        // decryption; unrelated URLs must not consume the caller's pending request.
        guard let base = components.url, try validatedCallback(base) == request.callback,
              UUID(uuidString: fields["request_id"] ?? "") == request.id,
              privateKey.publicKey.rawRepresentation == request.publicKey else {
            throw ProtocolError.invalidResponse
        }
        if let failure = FailureStatus(rawValue: fields["status"] ?? "") {
            // Late failure statuses contain no health data. Only successful responses
            // require freshness here; the caller separately times out its pending key.
            guard Set(fields.keys) == ["request_id", "status"] else { throw ProtocolError.invalidResponse }
            return .failure(failure)
        }
        try requireFresh(request, now: now)
        // AES-GCM's combined bytes add a 12-byte nonce and 16-byte tag. Bound that
        // encoded response before asking CryptoKit to allocate/decrypt the plaintext.
        guard fields["status"] == "success",
              Set(fields.keys) == ["request_id", "status", "sender_key", "payload"],
              let sender = decode(fields["sender_key"] ?? ""), sender.count == 32,
              let payload = decode(fields["payload"] ?? ""),
              payload.count <= maximumJSONBytes + 28 else { throw ProtocolError.invalidResponse }
        let publicKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: sender)
        let key = try symmetricKey(privateKey: privateKey, publicKey: publicKey, request: request)
        let box = try AES.GCM.SealedBox(combined: payload)
        let json = try AES.GCM.open(box, using: key, authenticating: context(request))
        guard json.count <= maximumJSONBytes else { throw ProtocolError.payloadTooLarge }
        return .savedJSON(json)
    }

    /// Recheck not just at link arrival but after file loading and at approval time;
    /// a user may leave the consent view open beyond the request's lifetime.
    static func requireFresh(_ request: Request, now: Date = Date()) throws {
        // Both apps use the same device clock. A small future tolerance handles rounding.
        let age = now.timeIntervalSince1970 - Double(request.issuedAt)
        guard age >= -5, age < lifetime else { throw ProtocolError.expired }
    }

    private static func validatedCallback(_ url: URL) throws -> URL {
        guard url.absoluteString.utf8.count <= 512,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              scheme.contains("."), scheme.count <= 100,
              scheme.range(of: #"^[a-z][a-z0-9-]*(?:\.[a-z0-9][a-z0-9-]*)+$"#,
                           options: .regularExpression) != nil,
              scheme != "com.apple", !scheme.hasPrefix("com.apple."),
              components.host?.lowercased() == callbackHost, components.path == path,
              components.query == nil, hasNoCredentialsOrFragment(components) else {
            throw ProtocolError.invalidCallback
        }
        // A fixed host/path and custom reverse-DNS scheme prevent network callbacks,
        // nested action parameters, and built-in schemes such as tel, file, or shortcuts.
        // This validates syntax, not ownership. Show the scheme as unverified in the UI.
        components.scheme = scheme
        components.host = callbackHost
        guard let canonical = components.url else { throw ProtocolError.invalidCallback }
        return canonical
    }

    private static func hasNoCredentialsOrFragment(_ components: URLComponents) -> Bool {
        // This protocol needs only scheme/host/path/query. Reject unrelated authority
        // and fragment fields rather than allowing callers to imply extra semantics.
        components.user == nil && components.password == nil &&
        components.port == nil && components.fragment == nil
    }

    private static func query(_ components: URLComponents) throws -> [String: String] {
        var fields: [String: String] = [:]
        for item in components.queryItems ?? [] {
            // Do not collapse duplicate keys by taking first/last: provider and caller
            // could otherwise approve or decrypt different interpretations of one URL.
            guard let value = item.value, !value.isEmpty, fields[item.name] == nil else {
                throw ProtocolError.invalidRequest
            }
            fields[item.name] = value
        }
        return fields
    }

    private static func callbackURL(for request: Request, fields: [URLQueryItem]) throws -> URL {
        guard var components = URLComponents(url: request.callback, resolvingAgainstBaseURL: false) else {
            throw ProtocolError.invalidCallback
        }
        // The already validated destination has no query. Build a fresh response and
        // echo only the correlation ID plus the specific success/failure fields.
        components.queryItems = [URLQueryItem(name: "request_id", value: request.id.uuidString.lowercased())] + fields
        guard let url = components.url, url.absoluteString.utf8.count <= maximumCallbackBytes else {
            throw ProtocolError.payloadTooLarge
        }
        return url
    }

    private static func symmetricKey(
        privateKey: Curve25519.KeyAgreement.PrivateKey,
        publicKey: Curve25519.KeyAgreement.PublicKey, request: Request
    ) throws -> SymmetricKey {
        let secret = try privateKey.sharedSecretFromKeyAgreement(with: publicKey)
        // HKDF binds the key to this request/callback, rather than reusing a raw secret.
        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(request.id.uuidString.lowercased().utf8),
            sharedInfo: context(request), outputByteCount: 32
        )
    }

    private static func context(_ request: Request) -> Data {
        // Both apps must produce these exact UTF-8 bytes: bind version, UUID, issue
        // time, and canonical destination to the derived key and authenticated data.
        Data("mystatus-api-v1\n\(request.id.uuidString.lowercased())\n\(request.issuedAt)\n\(request.callback.absoluteString)".utf8)
    }

    private static func encode(_ data: Data) -> String {
        // Unpadded base64url keeps binary key/ciphertext bytes safe in URL query values.
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func decode(_ value: String) -> Data? {
        guard !value.isEmpty else { return nil }
        let base64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padding = String(repeating: "=", count: (4 - base64.count % 4) % 4)
        // Require the canonical spelling, rejecting added padding/alternate alphabets
        // instead of accepting multiple textual encodings of the same key or payload.
        guard let data = Data(base64Encoded: base64 + padding), encode(data) == value else { return nil }
        return data
    }
}
