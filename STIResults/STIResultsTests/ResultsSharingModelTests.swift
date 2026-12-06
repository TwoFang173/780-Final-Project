import CryptoKit
import Foundation
import Testing
@testable import STIResults

@Suite("Sharing approval behavior", .timeLimit(.minutes(1)))
@MainActor
struct ResultsSharingModelTests {
    @Test func loadingReadsOneSnapshotWithoutScanningOrSending() async throws {
        let fixture = try Fixture()
        let saved = try TestReports.export()
        let repository = ResultsProviderStub(exportResult: .success(saved))
        let model = fixture.model(repository)
        let router = URLRouterSpy()
        model.approve(openURL: router.open) // A pre-loading tap cannot send anything.
        await model.load()
        await model.load() // Repeated appearance must not silently swap the preview.

        #expect(model.snapshot?.report == saved.report)
        #expect(model.snapshot?.json == saved.json)
        #expect(!model.isLoading)
        #expect(model.failure == nil)
        #expect(!model.didReturn)
        #expect(router.urls.isEmpty)
        let calls = await repository.callCounts()
        #expect(calls.exports == 1)
        #expect(calls.loads == 0)
        #expect(calls.scans == 0)
    }

    @Test func approvalSendsExactlyThePreviewEvenIfSavedFileChanges() async throws {
        let fixture = try Fixture()
        let original = try TestReports.export()
        let repository = ResultsProviderStub(exportResult: .success(original))
        let model = fixture.model(repository)
        let router = URLRouterSpy()
        await model.load()
        await repository.setExport(.success(try TestReports.export(TestReports.positive)))

        model.approve(openURL: router.open)

        let url = try #require(router.urls.first)
        guard case .savedJSON(let received) = try LocalResultsAPI.decodeCallback(
            url, for: fixture.request, privateKey: fixture.key, now: fixture.clock.date
        ) else { Issue.record("Expected an approved encrypted response."); return }
        #expect(received == original.json)
        #expect(model.isReturning)
        #expect(!model.didReturn)
        router.complete(accepted: true)
        #expect(model.didReturn)
        #expect(model.snapshot == nil)
        #expect(model.isReturning)
        let calls = await repository.callCounts()
        #expect(calls.exports == 1)
    }

    @Test func routingFailureCanRetryButDuplicateTapsAndOldCompletionsCannotSendTwice() async throws {
        let fixture = try Fixture()
        let model = fixture.model(ResultsProviderStub(exportResult: .success(try TestReports.export())))
        let router = URLRouterSpy()
        await model.load()
        model.approve(openURL: router.open)
        model.approve(openURL: router.open)
        model.returnFailure(.declined, openURL: router.open)
        #expect(router.urls.count == 1)
        router.complete(accepted: false)
        #expect(!model.isReturning)
        #expect(model.message != nil)
        #expect(model.snapshot != nil)
        model.approve(openURL: router.open)
        #expect(router.urls.count == 2)
        router.complete(0, accepted: true) // Obsolete completion from failed attempt.
        #expect(!model.didReturn)
        router.complete(1, accepted: true)
        model.approve(openURL: router.open)
        model.returnFailure(.declined, openURL: router.open)
        #expect(model.didReturn)
        #expect(router.urls.count == 2)
    }

    @Test func decliningSharesOnlyStatusAndNeverEncryptedHealthData() async throws {
        let fixture = try Fixture()
        let model = fixture.model(ResultsProviderStub(exportResult: .success(try TestReports.export())))
        let router = URLRouterSpy()
        await model.load()
        model.returnFailure(.declined, openURL: router.open)
        let url = try #require(router.urls.first)
        guard case .failure(.declined) = try LocalResultsAPI.decodeCallback(
            url, for: fixture.request, privateKey: fixture.key, now: fixture.clock.date
        ) else { Issue.record("Expected a decline without results."); return }
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(Set((components.queryItems ?? []).map(\.name)) == ["request_id", "status"])
    }

    @Test(arguments: [LocalResultsAPI.FailureStatus.noSavedResults, .unavailable, .payloadTooLarge])
    func failedPreviewBlocksApprovalAndCanReturnADataFreeStatus(
        _ expected: LocalResultsAPI.FailureStatus
    ) async throws {
        let fixture = try Fixture()
        let outcome: Result<SavedResultsExport?, TestFailure>
        switch expected {
        case .unavailable: outcome = .failure(.sourceUnavailable)
        case .payloadTooLarge:
            outcome = .success(SavedResultsExport(
                report: TestReports.negative,
                json: Data(repeating: 65, count: LocalResultsAPI.maximumJSONBytes + 1)
            ))
        default: outcome = .success(nil)
        }
        let model = fixture.model(ResultsProviderStub(exportResult: outcome))
        let router = URLRouterSpy()
        await model.load()
        model.approve(openURL: router.open)
        #expect(model.failure == expected)
        #expect(model.snapshot == nil)
        #expect(model.message != nil)
        #expect(router.urls.isEmpty)
        model.returnFailure(expected, openURL: router.open)
        let url = try #require(router.urls.first)
        guard case .failure(let status) = try LocalResultsAPI.decodeCallback(
            url, for: fixture.request, privateKey: fixture.key, now: fixture.clock.date
        ) else { Issue.record("Expected a data-free error status."); return }
        #expect(status == expected)
    }

    @Test func expiredRequestDoesNotReadSavedData() async throws {
        let fixture = try Fixture()
        let repository = ResultsProviderStub(exportResult: .success(try TestReports.export()))
        let model = fixture.model(repository)
        fixture.clock.date.addTimeInterval(LocalResultsAPI.lifetime)
        await model.load()
        #expect(model.failure == .expired)
        let calls = await repository.callCounts()
        #expect(calls.exports == 0)
    }

    @Test func expirationDuringLoadingAndBeforeApprovalBothPreventExport() async throws {
        let fixture = try Fixture()
        let gate = TestGate<SavedResultsExport?>()
        let loading = fixture.model(ResultsProviderStub(exportGate: gate))
        let task = Task { await loading.load() }
        await gate.waitUntilEntered()
        fixture.clock.date.addTimeInterval(LocalResultsAPI.lifetime)
        await gate.finish(.success(try TestReports.export()))
        await task.value
        #expect(loading.failure == .expired)
        #expect(loading.snapshot == nil)

        let second = try Fixture()
        let ready = second.model(ResultsProviderStub(exportResult: .success(try TestReports.export())))
        let router = URLRouterSpy()
        await ready.load()
        second.clock.date.addTimeInterval(LocalResultsAPI.lifetime)
        ready.approve(openURL: router.open)
        #expect(ready.failure == .expired)
        #expect(router.urls.isEmpty)
    }

    @Test func cancelledPreviewDoesNotPublishOrSendAndConcurrentLoadDoesNotReadTwice() async throws {
        let fixture = try Fixture()
        let gate = TestGate<SavedResultsExport?>()
        let repository = ResultsProviderStub(exportGate: gate)
        let model = fixture.model(repository)
        let task = Task { await model.load() }
        await gate.waitUntilEntered()
        await model.load()
        task.cancel()
        await gate.finish(.success(try TestReports.export()))
        await task.value
        let router = URLRouterSpy()
        model.approve(openURL: router.open)
        #expect(model.snapshot == nil)
        #expect(router.urls.isEmpty)
        #expect(!model.isLoading)
        let calls = await repository.callCounts()
        #expect(calls.exports == 1)
    }

    /// Every request gets its own ephemeral key and injected clock. No URL is opened.
    @MainActor
    private struct Fixture {
        let clock = TestClock()
        let key = Curve25519.KeyAgreement.PrivateKey()
        let request: LocalResultsAPI.Request

        init() throws {
            let callback = try #require(URL(string: "com.example.sharingtests://mystatus-results/v1/saved-results"))
            request = try LocalResultsAPI.makeRequest(callback: callback, publicKey: key.publicKey, now: clock.date)
        }

        func model(_ repository: any ResultsProviding) -> ResultsSharingModel {
            ResultsSharingModel(request: request, repository: repository, now: { clock.date })
        }
    }
}
