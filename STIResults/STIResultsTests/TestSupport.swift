import Foundation
import Testing
@testable import STIResults

/// Synthetic fixtures shared across suites; nothing is read from the app container.
enum TestReports {
    static let negative = STIReport(
        patientName: "Example, Alex", date: "2026-12-06", dateLabel: "Collection date",
        results: [STITestResult(testName: "HIV Ag/Ab", result: "Nonreactive")]
    )
    static let positive = STIReport(
        patientName: "Example, Alex", date: "2026-12-07", dateLabel: "Collection date",
        results: [STITestResult(testName: "HIV Ag/Ab", result: "Reactive")]
    )

    static func export(_ report: STIReport = negative) throws -> SavedResultsExport {
        SavedResultsExport(report: report, json: try JSONEncoder().encode(SavedSTIReport(report: report)))
    }

    static func scan(_ report: STIReport? = negative) -> ResultsScan {
        ResultsScan(report: report, skippedUnreadableFiles: false)
    }
}

enum TestFailure: Error, Sendable {
    case sourceUnavailable
}

/// A continuation gate makes task ordering explicit. Tests release every waiter;
/// no wall-clock sleeps, polling, filesystem timing, or production tasks are involved.
actor TestGate<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, any Error>?
    private var entered = false
    private var observers: [CheckedContinuation<Void, Never>] = []

    func wait() async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            entered = true
            observers.forEach { $0.resume() }
            observers.removeAll()
        }
    }

    func waitUntilEntered() async {
        guard !entered else { return }
        await withCheckedContinuation { observers.append($0) }
    }

    func finish(_ result: Result<Value, any Error>) {
        guard let continuation else {
            Issue.record("Test gate completed before the operation entered.")
            return
        }
        self.continuation = nil
        continuation.resume(with: result)
    }
}

/// Each test owns a fresh actor. Configurable outcomes and gates isolate presentation
/// rules from real PDFs; counts detect accidental scans/exports, not private helpers.
actor ResultsProviderStub: ResultsProviding {
    struct Calls: Sendable {
        var loads = 0
        var scans = 0
        var exports = 0
    }

    private var calls = Calls()
    private var defaultResult: Result<ResultsScan, TestFailure>
    private var scanResult: Result<ResultsScan, TestFailure>
    private var exportResult: Result<SavedResultsExport?, TestFailure>
    private let loadGate: TestGate<ResultsScan>?
    private let scanGate: TestGate<ResultsScan>?
    private let exportGate: TestGate<SavedResultsExport?>?

    init(
        defaultResult: Result<ResultsScan, TestFailure> = .success(TestReports.scan()),
        scanResult: Result<ResultsScan, TestFailure> = .success(TestReports.scan(TestReports.positive)),
        exportResult: Result<SavedResultsExport?, TestFailure> = .success(nil),
        loadGate: TestGate<ResultsScan>? = nil,
        scanGate: TestGate<ResultsScan>? = nil,
        exportGate: TestGate<SavedResultsExport?>? = nil
    ) {
        self.defaultResult = defaultResult
        self.scanResult = scanResult
        self.exportResult = exportResult
        self.loadGate = loadGate
        self.scanGate = scanGate
        self.exportGate = exportGate
    }

    func loadDefault() async throws -> ResultsScan {
        calls.loads += 1
        if let loadGate { return try await loadGate.wait() }
        return try defaultResult.get()
    }

    func scanForNewResults() async throws -> ResultsScan {
        calls.scans += 1
        if let scanGate { return try await scanGate.wait() }
        return try scanResult.get()
    }

    func savedJSONForSharing() async throws -> SavedResultsExport? {
        calls.exports += 1
        if let exportGate { return try await exportGate.wait() }
        return try exportResult.get()
    }

    func setDefault(_ result: Result<ResultsScan, TestFailure>) { defaultResult = result }
    func setExport(_ result: Result<SavedResultsExport?, TestFailure>) { exportResult = result }
    func callCounts() -> Calls { calls }
}

/// Mutable time is MainActor-owned, like the sharing model that consults it. This
/// lets tests move past expiration precisely without sleeping for two minutes.
@MainActor
final class TestClock {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
}

/// Captures callbacks without routing URLs to installed apps. Completions remain
/// explicit so tests can model a failed route, retries, and a delayed old completion.
@MainActor
final class URLRouterSpy {
    typealias Completion = @MainActor (Bool) -> Void
    private(set) var urls: [URL] = []
    private var completions: [Completion] = []

    func open(_ url: URL, completion: @escaping Completion) {
        urls.append(url)
        completions.append(completion)
    }

    func complete(_ index: Int = 0, accepted: Bool) {
        guard completions.indices.contains(index) else {
            Issue.record("No URL route exists for this completion.")
            return
        }
        completions[index](accepted)
    }
}
