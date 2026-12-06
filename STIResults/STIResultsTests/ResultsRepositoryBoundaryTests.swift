import Foundation
import Testing
@testable import STIResults

struct ResultsRepositoryBoundaryTests {
    private let reader: @Sendable (URL) throws -> String = { try String(contentsOf: $0, encoding: .utf8) }

    @Test func allUnreadableSourcesProduceWarningWithoutSavingANegativeReport() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("unreadable.pdf", text: "", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: { _ in
            throw ResultsError.unreadableDocument
        })
        let scan = try await repository.loadDefault()
        #expect(scan.report == nil)
        #expect(scan.skippedUnreadableFiles)
        #expect(!scan.keptPreviousReport)
        #expect(!FileManager.default.fileExists(atPath: files.savedURL.path))
    }

    @Test func cancellationFromReaderPropagatesWithoutTryingOlderSourcesOrWriting() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("cancel.pdf", text: "", modified: 2)
        try files.add("older.pdf", text: "RPR: Reactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: { url in
            if url.lastPathComponent == "cancel.pdf" { throw CancellationError() }
            Issue.record("A cancelled scan must not proceed to an older source.")
            return "RPR: Reactive"
        })
        await #expect(throws: CancellationError.self) { try await repository.loadDefault() }
        #expect(!FileManager.default.fileExists(atPath: files.savedURL.path))
    }

    @Test func cancellationDuringExtractionPreservesPreviousSavedBytes() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("source.pdf", text: "RPR: Nonreactive", modified: 1)
        let initial = ResultsRepository(documentsDirectory: files.documents, readText: reader)
        _ = try await initial.loadDefault()
        let original = try Data(contentsOf: files.savedURL)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: { _ in
            // Simulate cancellation while synchronous OCR is returning its result.
            withUnsafeCurrentTask { $0?.cancel() }
            return "RPR: Reactive"
        })
        let task = Task { try await repository.scanForNewResults() }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: files.savedURL) == original)
    }

    @Test func concurrentDefaultLoadsProduceOneValidDisplayAndLeaveSourcesUntouched() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let source = try files.add("source.pdf", text: "RPR: Nonreactive", modified: 1)
        let bytes = try Data(contentsOf: source)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: reader)
        async let first = repository.loadDefault()
        async let second = repository.loadDefault()
        let (firstScan, secondScan) = try await (first, second)
        #expect(firstScan.report == secondScan.report)
        let saved = try JSONDecoder().decode(SavedSTIReport.self, from: Data(contentsOf: files.savedURL))
        #expect(saved.isValid)
        #expect(try Data(contentsOf: source) == bytes)
        let children = try FileManager.default.contentsOfDirectory(atPath: files.directory.path)
        #expect(Set(children) == ["source.pdf", SavedSTIReport.fileName])
    }

    @Test(arguments: ["version", "format", "invalid_result", "too_large"])
    func unsupportedSavedFilesNeverTriggerAutomaticReplacement(_ mutation: String) async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        var object = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(SavedSTIReport(report: TestReports.negative))
        ) as? [String: Any])
        switch mutation {
        case "version": object["schemaVersion"] = 99
        case "format": object["format"] = "foreign"
        case "invalid_result":
            var report = try #require(object["report"] as? [String: Any])
            report["results"] = [["testName": "HIV", "result": "Name: Extra Person"]]
            object["report"] = report
        default: object["padding"] = String(repeating: "x", count: 256 * 1_024)
        }
        let bytes = try JSONSerialization.data(withJSONObject: object)
        try bytes.write(to: files.savedURL)
        try files.add("source.pdf", text: "RPR: Reactive", modified: 2)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: { _ in
            Issue.record("Unsupported saved data must not trigger an implicit scan.")
            return "RPR: Reactive"
        })
        await #expect(throws: ResultsError.invalidSavedReport) { try await repository.loadDefault() }
        await #expect(throws: ResultsError.invalidSavedReport) { try await repository.savedJSONForSharing() }
        #expect(try Data(contentsOf: files.savedURL) == bytes)
    }

    @Test func directoryAtSavedPathCannotBeReplacedOrExported() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try FileManager.default.createDirectory(at: files.savedURL, withIntermediateDirectories: true)
        let sentinel = files.savedURL.appendingPathComponent("keep.txt")
        let bytes = Data("Synthetic sentinel".utf8)
        try bytes.write(to: sentinel)
        try files.add("source.pdf", text: "RPR: Reactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: reader)
        // File coordination may reject a directory before our accessor runs. Either
        // route must fail while preserving its contents, regardless of NSError details.
        await #expect(throws: (any Error).self) { try await repository.scanForNewResults() }
        await #expect(throws: ResultsError.self) { try await repository.savedJSONForSharing() }
        #expect(try Data(contentsOf: sentinel) == bytes)
    }
}
