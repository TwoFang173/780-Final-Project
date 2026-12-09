import Foundation
import Testing
@testable import STIResults

/// Assert the user's selection/replacement/export rules through the repository actor,
/// using isolated fixtures so failures cannot modify an installed user's Results folder.
struct ResultsRepositoryTests {
    // Synthetic .pdf files here contain text for the injected reader. Real PDF/OCR
    // integration is tested separately; these tests isolate ordering and persistence.
    private let syntheticReader: @Sendable (URL) throws -> String = {
        try String(contentsOf: $0, encoding: .utf8)
    }

    @Test func selectsNewestMatchingPDFAndSkipsNewerNonSTIDocument() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("old.pdf", text: "RPR: Reactive", modified: 1)
        try files.add("matching.pdf", text: "HIV Ag/Ab: Nonreactive", modified: 2)
        try files.add("unrelated.pdf", text: "Glucose: 90", modified: 3)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)

        let scan = try await repository.loadDefault()

        #expect(scan.report?.results.first?.testName == "HIV Ag/Ab")
        #expect(scan.report?.results.first?.result == "Nonreactive")
        #expect(FileManager.default.fileExists(atPath: files.savedURL.path))
    }

    @Test func savedDisplayWinsUntilAnExplicitScan() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("first.pdf", text: "HIV Ag/Ab: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        _ = try await repository.loadDefault()
        let original = try Data(contentsOf: files.savedURL)
        try files.add("new.pdf", text: "HIV Ag/Ab: Reactive", modified: 2)

        // Compare bytes as well as display values: an implicit reload must not rewrite
        // the saved display, while the explicitly requested scan must replace it.
        let defaults = try await repository.loadDefault()
        #expect(defaults.report?.results.first?.result == "Nonreactive")
        #expect(try Data(contentsOf: files.savedURL) == original)

        let rescanned = try await repository.scanForNewResults()
        #expect(rescanned.report?.results.first?.result == "Reactive")
        #expect(try Data(contentsOf: files.savedURL) != original)
        let jsonFiles = try FileManager.default.contentsOfDirectory(atPath: files.directory.path)
            .filter { $0.hasSuffix(".json") }
        #expect(jsonFiles == [SavedSTIReport.fileName])
    }

    @Test func savedDisplayLoadsWithoutReadingOriginalPDFs() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("first.pdf", text: "RPR: Nonreactive", modified: 1)
        let initial = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        _ = try await initial.loadDefault()
        let fresh = ResultsRepository(documentsDirectory: files.documents, readText: { _ in
            throw ResultsError.unreadableDocument
        })
        let loaded = try await fresh.loadDefault()
        #expect(loaded.report?.results.first?.testName == "RPR")
        #expect(loaded.skippedUnreadableFiles == false)
    }

    @Test func sourceNameCollectionDateAndResultsStayTogetherWhenSavedAndShared() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("source.pdf", text: """
        Patient name: Example, Alex DOB: 01/01/1990
        Collected: 2026-12-06
        Test performed on: 2026-12-07
        Reported: 2026-12-08
        HIV Ag/Ab: Nonreactive
        """, modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        let scanned = try await repository.loadDefault()
        let initial = try #require(scanned.report)
        #expect(initial.patientName == "Example, Alex")
        #expect(initial.date == "2026-12-06")
        #expect(initial.dateLabel == "Collection date")
        #expect(initial.results == [STITestResult(testName: "HIV Ag/Ab", result: "Nonreactive")])

        // Reload from the saved JSON, not another PDF read, then export the same
        // declared source fields used by the dashboard and sharing preview.
        let savedOnly = ResultsRepository(documentsDirectory: files.documents, readText: { _ in
            Issue.record("A saved default must not rescan source PDFs.")
            throw ResultsError.unreadableDocument
        })
        let loaded = try await savedOnly.loadDefault()
        let exported = try await savedOnly.savedJSONForSharing()
        let snapshot = try #require(exported)
        let decoded = try JSONDecoder().decode(SavedSTIReport.self, from: snapshot.json)
        #expect(loaded.report == initial)
        #expect(snapshot.report == initial)
        #expect(decoded.report == initial)
        #expect(decoded.report.header.collectionDate == "2026-12-06")
    }

    @Test func noMatchingReportShowsEmptyAndCreatesNoDisplay() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("not-a-panel.pdf", text: "Glucose: 90", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        let scan = try await repository.loadDefault()
        #expect(scan.report == nil)
        #expect(!FileManager.default.fileExists(atPath: files.savedURL.path))
    }

    @Test func unsuccessfulRescanKeepsPreviousDisplayBytes() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let source = try files.add("first.pdf", text: "RPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        _ = try await repository.loadDefault()
        let original = try Data(contentsOf: files.savedURL)
        try FileManager.default.removeItem(at: source)

        let scan = try await repository.scanForNewResults()

        #expect(scan.keptPreviousReport)
        #expect(scan.report?.results.first?.result == "Nonreactive")
        #expect(try Data(contentsOf: files.savedURL) == original)
    }

    @Test func reservedNamesAndNonPDFsAreExcluded() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add(SavedSTIReport.marker + "-copy.pdf", text: "RPR: Reactive", modified: 3)
        try files.add("notes.txt", text: "RPR: Reactive", modified: 2)
        try files.add("source.pdf", text: "RPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        let scan = try await repository.loadDefault()
        #expect(scan.report?.results.first?.result == "Nonreactive")
    }

    @Test func unreadableNewerPDFIsReportedWhileOlderResultIsUsed() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("locked.pdf", text: "", modified: 2)
        try files.add("source.pdf", text: "RPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: { url in
            if url.lastPathComponent == "locked.pdf" { throw ResultsError.unreadableDocument }
            return try String(contentsOf: url, encoding: .utf8)
        })
        let scan = try await repository.loadDefault()
        #expect(scan.skippedUnreadableFiles)
        #expect(scan.report?.results.first?.result == "Nonreactive")
    }

    @Test func damagedSavedDisplayIsNotSilentlyReplaced() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let damaged = Data("not a saved report".utf8)
        try damaged.write(to: files.savedURL)
        try files.add("source.pdf", text: "RPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)

        await #expect(throws: ResultsError.self) { try await repository.loadDefault() }
        #expect(try Data(contentsOf: files.savedURL) == damaged)
        let recovered = try await repository.scanForNewResults()
        #expect(recovered.report?.results.first?.result == "Nonreactive")
    }

    @Test func timestampTiesUseStableFilenameOrder() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("z.pdf", text: "RPR: Reactive", modified: 1)
        try files.add("a.pdf", text: "RPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        let scan = try await repository.loadDefault()
        #expect(scan.report?.results.first?.result == "Nonreactive")
    }

    @Test func PDFExtensionsAndReservedNamesAreCaseInsensitive() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add(SavedSTIReport.marker.uppercased() + "-COPY.PDF", text: "HPV16: Positive", modified: 2)
        try files.add("REPORT.PDF", text: "mGeN: nOt DeTeCtEd", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        let scan = try await repository.loadDefault()
        #expect(scan.report?.results.first?.testName == "mGeN")
        #expect(scan.report?.results.first?.result == "nOt DeTeCtEd")
    }

    @Test func missingSavedExportDoesNotScanPDFsOrCreateJSON() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("source.pdf", text: "RPR: Reactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: { _ in
            // An observable failure inside the injected reader proves an export cannot
            // quietly fall back to PDF scanning when the JSON does not exist.
            Issue.record("Export must not read source PDFs.")
            return "RPR: Reactive"
        })
        let export = try await repository.savedJSONForSharing()
        #expect(export == nil)
        #expect(!FileManager.default.fileExists(atPath: files.savedURL.path))
    }

    @Test func exportStripsUnknownFieldsAndDoesNotModifySavedFile() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add("source.pdf", text: "Patient Name: Synthetic Person\nRPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        _ = try await repository.loadDefault()
        // Simulate a Files edit that adds undeclared personal fields at both levels.
        // Export must re-encode the declared schema without modifying the edited file.
        var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: files.savedURL)) as? [String: Any])
        object["sourcePath"] = "Do not forward"
        var report = try #require(object["report"] as? [String: Any])
        report["dob"] = "Do not forward"
        object["report"] = report
        let edited = try JSONSerialization.data(withJSONObject: object)
        try edited.write(to: files.savedURL)

        let exported = try await repository.savedJSONForSharing()
        let snapshot = try #require(exported)
        let decoded = try JSONDecoder().decode(SavedSTIReport.self, from: snapshot.json)
        #expect(decoded.isValid)
        #expect(snapshot.report == decoded.report)
        let text = try #require(String(data: snapshot.json, encoding: .utf8))
        #expect(!text.contains("dob"))
        #expect(!text.contains("sourcePath"))
        #expect(!text.contains("Do not forward"))
        #expect(try Data(contentsOf: files.savedURL) == edited)
    }

    @Test func damagedOrLinkedSavedExportIsRejected() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        let damaged = Data("Not valid JSON".utf8)
        try damaged.write(to: files.savedURL)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        await #expect(throws: ResultsError.self) { try await repository.savedJSONForSharing() }
        #expect(try Data(contentsOf: files.savedURL) == damaged)
        try FileManager.default.removeItem(at: files.savedURL)
        let outside = files.documents.appendingPathComponent("outside.json")
        try damaged.write(to: outside)
        try FileManager.default.createSymbolicLink(at: files.savedURL, withDestinationURL: outside)
        await #expect(throws: ResultsError.self) { try await repository.savedJSONForSharing() }
    }

    @Test func hiddenNestedAndLinkedPDFsAreNotSources() async throws {
        let files = try ScanTestDirectory()
        defer { files.cleanup() }
        try files.add(".hidden.pdf", text: "RPR: Reactive", modified: 3)
        let nested = files.directory.appendingPathComponent("nested.pdf", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("RPR: Reactive".utf8).write(to: nested.appendingPathComponent("report.pdf"))
        let outside = files.documents.appendingPathComponent("outside.pdf")
        try Data("RPR: Reactive".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(
            at: files.directory.appendingPathComponent("linked.pdf"), withDestinationURL: outside
        )
        try files.add("source.pdf", text: "RPR: Nonreactive", modified: 1)
        let repository = ResultsRepository(documentsDirectory: files.documents, readText: syntheticReader)
        let scan = try await repository.loadDefault()
        #expect(scan.report?.results.first?.result == "Nonreactive")
    }
}

/// Every source and generated file is synthetic and confined to a unique test directory.
nonisolated struct ScanTestDirectory {
    let documents: URL
    let directory: URL
    var savedURL: URL { directory.appendingPathComponent(SavedSTIReport.fileName) }

    init() throws {
        documents = FileManager.default.temporaryDirectory
            .appendingPathComponent("STIResultsScanTests-\(UUID().uuidString)", isDirectory: true)
        directory = try ResultsFolder(documentsDirectory: documents).prepare()
    }

    @discardableResult
    func add(_ name: String, text: String, modified: TimeInterval) throws -> URL {
        // Set modification times explicitly instead of sleeping between writes, making
        // newest-file/tie-break scenarios deterministic on fast and slow test machines.
        let url = directory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: modified)], ofItemAtPath: url.path)
        return url
    }

    func cleanup() {
        // Remove only this fixture's UUID directory, never the real Documents folder.
        // A cleanup failure remains a test issue so leaked synthetic files are visible.
        do { try FileManager.default.removeItem(at: documents) }
        catch { Issue.record("Could not remove a synthetic scan-test directory.") }
    }
}
