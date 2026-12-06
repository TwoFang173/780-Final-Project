import Foundation
import Testing
@testable import STIResults

@Suite("Dashboard behavior", .timeLimit(.minutes(1)))
@MainActor
struct DashboardModelTests {
    @Test func defaultRefreshAndExplicitScanUseDifferentRepositoryOperations() async {
        let repository = ResultsProviderStub()
        let model = DashboardModel(repository: repository)

        await model.load()
        #expect(model.report == TestReports.negative)
        await model.load(scanNew: true)
        #expect(model.report == TestReports.positive)
        let calls = await repository.callCounts()
        #expect(calls.loads == 1)
        #expect(calls.scans == 1)
        #expect(calls.exports == 0)
        #expect(!model.isWorking)
    }

    @Test func emptyReloadRemovesAnOutdatedVisibleReport() async {
        let repository = ResultsProviderStub()
        let model = DashboardModel(repository: repository)
        await model.load()
        await repository.setDefault(.success(TestReports.scan(nil)))

        await model.load()

        #expect(model.report == nil)
        #expect(model.errorMessage == nil)
        #expect(!model.isWorking)
    }

    @Test func failedScanKeepsVisibleReportAndAllowsRecovery() async {
        let repository = ResultsProviderStub(scanResult: .failure(.sourceUnavailable))
        let model = DashboardModel(repository: repository)
        await model.load()

        await model.load(scanNew: true)

        #expect(model.report == TestReports.negative)
        #expect(model.errorMessage != nil)
        #expect(!model.isWorking)
        await model.load()
        #expect(model.report == TestReports.negative)
        #expect(model.errorMessage == nil)
    }

    @Test func firstLoadFailureIsAnErrorRatherThanAnEmptySuccess() async {
        let model = DashboardModel(repository: ResultsProviderStub(defaultResult: .failure(.sourceUnavailable)))
        await model.load()
        #expect(model.report == nil)
        #expect(model.errorMessage != nil)
        #expect(!model.isWorking)
    }

    @Test(arguments: 0..<4)
    func warningsDescribeFallbackAndRetentionWithoutChangingResults(_ flags: Int) async {
        let scan = ResultsScan(
            report: TestReports.negative, skippedUnreadableFiles: flags & 1 != 0,
            keptPreviousReport: flags & 2 != 0
        )
        let repository = ResultsProviderStub(defaultResult: .success(scan))
        let model = DashboardModel(repository: repository)
        await model.load()

        #expect(model.report == TestReports.negative)
        #expect((model.notice?.contains("could not be read") ?? false) == (flags & 1 != 0))
        #expect((model.notice?.contains("previous saved display") ?? false) == (flags & 2 != 0))
        await repository.setDefault(.success(TestReports.scan()))
        await model.load()
        #expect(model.notice == nil)
    }

    @Test func alreadyCancelledLoadDoesNotReadTheRepository() async {
        let repository = ResultsProviderStub()
        let model = DashboardModel(repository: repository)
        let task = Task {
            // Cancel this child task, not the Swift Testing task running the suite.
            withUnsafeCurrentTask { $0?.cancel() }
            await model.load()
        }
        await task.value
        let calls = await repository.callCounts()
        #expect(calls.loads == 0)
        #expect(model.report == nil)
    }

    @Test func cancellingInFlightWorkCannotPublishItsResults() async {
        let gate = TestGate<ResultsScan>()
        let model = DashboardModel(repository: ResultsProviderStub(loadGate: gate))
        let task = Task { await model.load() }
        await gate.waitUntilEntered()
        #expect(model.isWorking)
        task.cancel()
        await gate.finish(.success(TestReports.scan()))
        await task.value
        #expect(model.report == nil)
        #expect(model.errorMessage == nil)
        #expect(!model.isWorking)
    }

    @Test(arguments: [false, true])
    func olderSuccessOrFailureCannotReplaceANewerScan(_ failOld: Bool) async {
        let gate = TestGate<ResultsScan>()
        let model = DashboardModel(repository: ResultsProviderStub(loadGate: gate))
        let old = Task { await model.load() }
        await gate.waitUntilEntered()
        await model.load(scanNew: true)
        await gate.finish(failOld ? .failure(TestFailure.sourceUnavailable) : .success(TestReports.scan()))
        await old.value
        #expect(model.report == TestReports.positive)
        #expect(model.errorMessage == nil)
        #expect(!model.isWorking)
    }

    @Test func oldCleanupDoesNotHideNewerWorkInProgress() async {
        let oldGate = TestGate<ResultsScan>()
        let newGate = TestGate<ResultsScan>()
        let model = DashboardModel(repository: ResultsProviderStub(loadGate: oldGate, scanGate: newGate))
        let old = Task { await model.load() }
        await oldGate.waitUntilEntered()
        let newer = Task { await model.load(scanNew: true) }
        await newGate.waitUntilEntered()
        await oldGate.finish(.success(TestReports.scan()))
        await old.value
        #expect(model.isWorking)
        #expect(model.report == nil)
        await newGate.finish(.success(TestReports.scan(TestReports.positive)))
        await newer.value
        #expect(!model.isWorking)
        #expect(model.report == TestReports.positive)
    }
}
