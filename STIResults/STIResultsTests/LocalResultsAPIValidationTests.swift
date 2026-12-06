import CryptoKit
import Foundation
import Testing
@testable import STIResults

struct LocalResultsAPIValidationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func futureToleranceAndExpiryBoundariesAreExplicit() throws {
        let request = try makeRequest()
        // Same-device clocks allow a small future tolerance, but no expired success.
        _ = try LocalResultsAPI.parseRequest(request.url, now: now.addingTimeInterval(-5))
        #expect(throws: LocalResultsAPI.ProtocolError.expired) {
            try LocalResultsAPI.parseRequest(request.url, now: now.addingTimeInterval(-6))
        }
        _ = try LocalResultsAPI.parseRequest(request.url, now: now.addingTimeInterval(119.999))
        #expect(throws: LocalResultsAPI.ProtocolError.expired) {
            try LocalResultsAPI.parseRequest(request.url, now: now.addingTimeInterval(120))
        }
    }

    @Test(arguments: ["credentials", "port", "fragment", "host", "path", "empty", "missing"])
    func requestEnvelopeRejectsUnexpectedRoutingAndMissingFields(_ mutation: String) throws {
        let request = try makeRequest()
        var components = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
        switch mutation {
        case "credentials": components.user = "unexpected"
        case "port": components.port = 123
        case "fragment": components.fragment = "unexpected"
        case "host": components.host = "other"
        case "path": components.path = "/v1/delete-results"
        case "empty":
            components.queryItems = (components.queryItems ?? []).map {
                $0.name == "public_key" ? URLQueryItem(name: $0.name, value: "") : $0
            }
        default: components.queryItems = (components.queryItems ?? []).filter { $0.name != "public_key" }
        }
        let url = try #require(components.url)
        #expect(throws: LocalResultsAPI.ProtocolError.self) { try LocalResultsAPI.parseRequest(url, now: now) }
    }

    @Test func publicKeyMustHaveCanonicalBase64urlSpellingAndCorrectByteCount() throws {
        let request = try makeRequest()
        var components = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
        let original = try #require(components.queryItems?.first { $0.name == "public_key" }?.value)
        for invalid in [original + "=", String(original.dropFirst()), "++//", "AA", original + "\n"] {
            components.queryItems = (components.queryItems ?? []).map {
                $0.name == "public_key" ? URLQueryItem(name: $0.name, value: invalid) : $0
            }
            let url = try #require(components.url)
            #expect(throws: LocalResultsAPI.ProtocolError.self) { try LocalResultsAPI.parseRequest(url, now: now) }
        }
    }

    @Test func oversizedAndUnknownResponsesAreRejectedBeforeClinicalDisplay() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key: key)
        let valid = try LocalResultsAPI.successCallback(json: Data("{}".utf8), for: request, now: now)
        var components = try #require(URLComponents(url: valid, resolvingAgainstBaseURL: false))
        components.queryItems = (components.queryItems ?? []).map {
            $0.name == "status" ? URLQueryItem(name: "status", value: "future_success") : $0
        }
        let unknown = try #require(components.url)
        #expect(throws: LocalResultsAPI.ProtocolError.self) {
            try LocalResultsAPI.decodeCallback(unknown, for: request, privateKey: key, now: now)
        }
        let oversized = try #require(URL(string: valid.absoluteString + "&padding=" + String(repeating: "x", count: 33 * 1_024)))
        #expect(throws: LocalResultsAPI.ProtocolError.self) {
            try LocalResultsAPI.decodeCallback(oversized, for: request, privateKey: key, now: now)
        }
    }

    @Test func modifiedRequestTranscriptCannotDecryptAnOtherwiseMatchingResponse() throws {
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request = try makeRequest(key: key)
        let callback = try LocalResultsAPI.successCallback(json: Data("{}".utf8), for: request, now: now)
        var components = try #require(URLComponents(url: request.url, resolvingAgainstBaseURL: false))
        components.queryItems = (components.queryItems ?? []).map {
            $0.name == "issued_at" ? URLQueryItem(name: "issued_at", value: String(request.issuedAt - 1)) : $0
        }
        let altered = try LocalResultsAPI.parseRequest(try #require(components.url), now: now)
        // UUID, key, and callback still match. Authentication must bind issue time too.
        #expect(throws: (any Error).self) {
            try LocalResultsAPI.decodeCallback(callback, for: altered, privateKey: key, now: now)
        }
    }

    private func makeRequest(
        key: Curve25519.KeyAgreement.PrivateKey = Curve25519.KeyAgreement.PrivateKey()
    ) throws -> LocalResultsAPI.Request {
        let callback = try #require(URL(string: "com.example.validationtests://mystatus-results/v1/saved-results"))
        return try LocalResultsAPI.makeRequest(callback: callback, publicKey: key.publicKey, now: now)
    }
}
