import CryptoKit
import Foundation
import Testing
@testable import STIResults

/// Exercise the wire contract without launching another app or sending any real data.
/// The helper accepts opaque bytes; repository/caller code owns JSON schema validation.
struct LocalResultsAPITests {
    // Inject a fixed clock into both sides so expiry tests need no sleeps and do not
    // depend on the calendar date when Product > Test is run.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let json = Data(#"{"report":{"patientName":"Synthetic Person","results":[{"testName":"HIV","result":"Nonreactive"}]}}"#.utf8)

    @Test func encryptedCallbackRoundTripsWithoutPlaintextHealthFields() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key)
        let parsed = try LocalResultsAPI.parseRequest(request.url, now: now)
        #expect(parsed.id == request.id)
        #expect(parsed.callback == request.callback)
        let callback = try LocalResultsAPI.successCallback(json: json, for: parsed, now: now)
        #expect(!callback.absoluteString.contains("Synthetic"))
        #expect(!callback.absoluteString.contains("Nonreactive"))
        #expect(!callback.absoluteString.contains("patientName"))
        guard case .savedJSON(let received) = try LocalResultsAPI.decodeCallback(
            callback, for: request, privateKey: key, now: now
        ) else { Issue.record("Expected decrypted JSON."); return }
        #expect(received == json)
    }

    @Test func changedCiphertextWrongKeyAndWrongRequestAreRejected() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key)
        let callback = try LocalResultsAPI.successCallback(json: json, for: request, now: now)
        var components = try #require(URLComponents(url: callback, resolvingAgainstBaseURL: false))
        var fields = try #require(components.queryItems)
        let index = try #require(fields.firstIndex { $0.name == "payload" })
        let payload = try #require(fields[index].value)
        // Change ciphertext-envelope bytes while keeping valid base64url syntax, so
        // this checks authentication failure rather than just malformed URL rejection.
        fields[index].value = (payload.hasPrefix("A") ? "B" : "A") + String(payload.dropFirst())
        components.queryItems = fields
        let tampered = try #require(components.url)
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(tampered, for: request, privateKey: key, now: now)
        }
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(
                callback, for: request, privateKey: Curve25519.KeyAgreement.PrivateKey(), now: now
            )
        }
        let differentRequest = try makeRequest(key)
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(callback, for: differentRequest, privateKey: key, now: now)
        }
        components = try #require(URLComponents(url: callback, resolvingAgainstBaseURL: false))
        components.scheme = "com.example.anotherclient"
        let wrongDestination = try #require(components.url)
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(wrongDestination, for: request, privateKey: key, now: now)
        }
    }

    @Test func decryptsIndependentInteroperabilityVector() throws {
        // Independently generated with Node's built-in crypto (not an app dependency):
        // recipient raw private key 0...31, sender 32...63, nonce 0...11.
        // This checks the documented transcript/KDF and AES-GCM layout, beyond using
        // the same Swift implementation for both sides of a round-trip test.
        let key = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data((0..<32).map { UInt8($0) }))
        let requestURL = try #require(URL(string: "mystatus://api/v1/saved-results?request_id=01234567-89ab-4cde-8fab-0123456789ab&issued_at=1800000000&callback=com.example.testclient%3A%2F%2Fmystatus-results%2Fv1%2Fsaved-results&public_key=j0DFrbaPJWJK5bIU6nZ6bslNgp09e14a0bpvPiE4KF8"))
        let responseURL = try #require(URL(string: "com.example.testclient://mystatus-results/v1/saved-results?request_id=01234567-89ab-4cde-8fab-0123456789ab&status=success&sender_key=NYBy1jZYgNGu6jKa35EhODhR7SGijjt16WXQ0s0WYlQ&payload=AAECAwQFBgcICQoLbt-ec-d_wA-C9qsIs-salG89GcGlRbeEdm6malK9Nu-DlAUf0bo0"))
        let request = try LocalResultsAPI.parseRequest(requestURL, now: now)
        guard case .savedJSON(let received) = try LocalResultsAPI.decodeCallback(
            responseURL, for: request, privateKey: key, now: now
        ) else { Issue.record("Expected interoperable decrypted JSON."); return }
        #expect(received == Data(#"{"fixture":"synthetic"}"#.utf8))
    }

    @Test func unsupportedRoutesAndResponseParametersAreRejected() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key)
        for invalid in [
            request.url.absoluteString.replacingOccurrences(of: "/v1/", with: "/v2/"),
            request.url.absoluteString.replacingOccurrences(of: "mystatus://", with: "https://"),
            request.url.absoluteString + "#fragment",
            request.url.absoluteString + "&%72equest_id=" + request.id.uuidString,
            request.url.absoluteString + "&padding=" + String(repeating: "a", count: 4_096)
        ] {
            let url = try #require(URL(string: invalid))
            #expect(throws: (any Error).self) { try LocalResultsAPI.parseRequest(url, now: now) }
        }
        let callback = try LocalResultsAPI.successCallback(json: json, for: request, now: now)
        let duplicate = try #require(URL(string: callback.absoluteString + "&status=success"))
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(duplicate, for: request, privateKey: key, now: now)
        }
        let failure = try LocalResultsAPI.failureCallback(.declined, for: request)
        let unexpectedData = try #require(URL(string: failure.absoluteString + "&payload=unexpected"))
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(unexpectedData, for: request, privateKey: key, now: now)
        }
    }

    @Test(arguments: [
        "https://mystatus-results/v1/saved-results",
        "file://mystatus-results/v1/saved-results",
        "shortcuts://mystatus-results/v1/saved-results",
        "mystatus://mystatus-results/v1/saved-results",
        "com.apple.test://mystatus-results/v1/saved-results",
        "com.example.client://user@mystatus-results/v1/saved-results",
        "com.example.client://mystatus-results:123/v1/saved-results",
        "com.example.client://mystatus-results/v1/saved-results?other=action",
        "com.example.client://mystatus-results/v1/saved-results#fragment",
        "com.example.client://another-action/v1/saved-results"
    ])
    func unsafeCallbackDestinationsAreRejected(_ address: String) throws {
        let callback = try #require(URL(string: address))
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.makeRequest(
                callback: callback, publicKey: Curve25519.KeyAgreement.PrivateKey().publicKey, now: now
            )
        }
    }

    @Test func duplicateUnknownAndInvalidRequestFieldsAreRejected() throws {
        let request = try makeRequest(Curve25519.KeyAgreement.PrivateKey())
        for extra in [
            URLQueryItem(name: "request_id", value: request.id.uuidString),
            URLQueryItem(name: "other", value: "action")
        ] {
            var components = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
            components.queryItems = (components.queryItems ?? []) + [extra]
            let invalid = try #require(components.url)
            #expect(throws: (any Error).self) { try LocalResultsAPI.parseRequest(invalid, now: now) }
        }
        for name in ["request_id", "public_key", "issued_at", "callback"] {
            var components = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
            var fields = try #require(components.queryItems)
            let index = try #require(fields.firstIndex { $0.name == name })
            fields[index].value = "invalid"
            components.queryItems = fields
            let invalid = try #require(components.url)
            #expect(throws: (any Error).self) { try LocalResultsAPI.parseRequest(invalid, now: now) }
        }
    }

    @Test func expiryAppliesToRequestsExportsAndSuccessfulResponses() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key)
        let later = now.addingTimeInterval(LocalResultsAPI.lifetime)
        let callback = try LocalResultsAPI.successCallback(json: json, for: request, now: now)
        #expect(throws: (any Error).self) { try LocalResultsAPI.parseRequest(request.url, now: later) }
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.successCallback(json: json, for: request, now: later)
        }
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(callback, for: request, privateKey: key, now: later)
        }
        let future = try LocalResultsAPI.makeRequest(
            callback: request.callback, publicKey: key.publicKey, now: now.addingTimeInterval(30)
        )
        #expect(throws: (any Error).self) { try LocalResultsAPI.parseRequest(future.url, now: now) }
    }

    @Test(arguments: LocalResultsAPI.FailureStatus.allCases)
    func failuresContainOnlyCorrelationAndStatus(_ status: LocalResultsAPI.FailureStatus) throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key)
        let callback = try LocalResultsAPI.failureCallback(status, for: request)
        let components = try #require(URLComponents(url: callback, resolvingAgainstBaseURL: false))
        #expect(Set((components.queryItems ?? []).map(\.name)) == ["request_id", "status"])
        guard case .failure(let received) = try LocalResultsAPI.decodeCallback(
            callback, for: request, privateKey: key, now: now
        ) else { Issue.record("Expected a failure without JSON."); return }
        #expect(received == status)
    }

    @Test func oversizedExportsAreRejectedWithoutTruncation() throws {
        let request = try makeRequest(Curve25519.KeyAgreement.PrivateKey())
        #expect(throws: LocalResultsAPI.ProtocolError.self) {
            try LocalResultsAPI.successCallback(
                json: Data(repeating: 65, count: LocalResultsAPI.maximumJSONBytes + 1),
                for: request, now: now
            )
        }
    }

    @Test func maximumSizeExportArrivesIntact() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key)
        // A known-size opaque payload tests the exact transport cap independently of
        // JSON formatting. The opposite boundary test checks rejection without truncation.
        let boundary = Data(repeating: 65, count: LocalResultsAPI.maximumJSONBytes)
        let callback = try LocalResultsAPI.successCallback(json: boundary, for: request, now: now)
        #expect(callback.absoluteString.utf8.count <= LocalResultsAPI.maximumCallbackBytes)
        guard case .savedJSON(let received) = try LocalResultsAPI.decodeCallback(
            callback, for: request, privateKey: key, now: now
        ) else { Issue.record("Expected a complete boundary-size payload."); return }
        #expect(received == boundary)
    }

    private func makeRequest(_ key: Curve25519.KeyAgreement.PrivateKey) throws -> LocalResultsAPI.Request {
        let callback = try #require(URL(string: "com.example.testclient://mystatus-results/v1/saved-results"))
        return try LocalResultsAPI.makeRequest(callback: callback, publicKey: key.publicKey, now: now)
    }
}
