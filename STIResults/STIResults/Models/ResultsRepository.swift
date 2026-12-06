import Foundation

/// Serializes file access and keeps PDF/OCR work off the UI's MainActor.
/// The actor holds configuration only, never a cached original document or report.
actor ResultsRepository: ResultsProviding {
    // One app-wide worker also serializes scans if SwiftUI rebuilds a view or an
    // iPad opens another window. Tests construct separate actors with temporary folders.
    static let shared = ResultsRepository()

    private let folder: ResultsFolder
    private let fileManager = FileManager.default
    private let readText: @Sendable (URL) throws -> String

    // Tests inject a reader for synthetic PDFs to isolate selection/persistence rules.
    init(
        documentsDirectory: URL? = nil,
        readText: @escaping @Sendable (URL) throws -> String = { try PDFReportReader().readText(from: $0) }
    ) {
        folder = ResultsFolder(documentsDirectory: documentsDirectory)
        self.readText = readText
    }

    /// An existing saved display always wins. Merely adding a new PDF never replaces it.
    func loadDefault() throws -> ResultsScan {
        try Task.checkCancellation()
        let directory = try folder.prepare()
        let savedURL = directory.appendingPathComponent(SavedSTIReport.fileName)
        if (try? savedURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            throw ResultsError.invalidSavedReport
        }
        if fileManager.fileExists(atPath: savedURL.path) {
            return ResultsScan(report: try loadSaved(at: savedURL), skippedUnreadableFiles: false)
        }
        return try scanForNewResults()
    }

    /// Called automatically only without a saved display, or explicitly by the user.
    func scanForNewResults() throws -> ResultsScan {
        try Task.checkCancellation()
        let directory = try folder.prepare()
        let savedURL = directory.appendingPathComponent(SavedSTIReport.fileName)
        var skipped = false
        if (try? savedURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            throw ResultsError.unsafeLocation
        }

        for url in try sourcePDFs(in: directory, skipped: &skipped) {
            try Task.checkCancellation()
            let report: STIReport
            do {
                let text = try readText(url)
                guard let parsed = STITextParser().parse(text) else { continue }
                report = parsed
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // An unreadable/locked/oversized PDF does not block trying older PDFs.
                // Retain only a warning flag, not private filenames or error messages.
                skipped = true
                continue
            }
            // Recheck after synchronous PDF/OCR work and before the write to stop
            // requests already cancelled during extraction from saving their report.
            try Task.checkCancellation()
            try save(report, to: savedURL)
            return ResultsScan(report: report, skippedUnreadableFiles: skipped)
        }

        // A failed search must not erase or overwrite an existing valid display.
        try Task.checkCancellation()
        let previous: STIReport?
        if fileManager.fileExists(atPath: savedURL.path) {
            previous = try loadSaved(at: savedURL)
        } else {
            previous = nil
        }
        return ResultsScan(report: previous, skippedUnreadableFiles: skipped, keptPreviousReport: previous != nil)
    }

    /// Export only the existing saved display. An API request never scans PDFs,
    /// rebuilds a missing summary, or changes which report is displayed by default.
    func savedJSONForSharing() throws -> SavedResultsExport? {
        try Task.checkCancellation()
        let directory = try folder.prepare()
        let url = directory.appendingPathComponent(SavedSTIReport.fileName)
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            throw ResultsError.unsafeLocation
        }
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let report = try loadSaved(at: url)
        // Decode/validate, then re-encode the allowlisted schema. Forwarding raw file
        // bytes could leak extra personal fields someone manually added in Files.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = try encoder.encode(SavedSTIReport(report: report))
        return SavedResultsExport(report: report, json: json)
    }

    /// Inspect immediate children by metadata before opening any contents. The warning
    /// flag lets the UI disclose unreadable candidates without retaining their names.
    private func sourcePDFs(in directory: URL, skipped: inout Bool) throws -> [URL] {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .creationDateKey
        ]
        let items = try fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]
        )
        var sources: [(url: URL, date: Date)] = []
        for item in items {
            // Reserve the generated display's entire name family, regardless of suffix.
            guard !item.lastPathComponent.lowercased().hasPrefix(SavedSTIReport.marker),
                  item.pathExtension.lowercased() == "pdf" else { continue }
            let values: URLResourceValues
            do {
                values = try item.resourceValues(forKeys: keys)
            } catch {
                skipped = true
                continue
            }
            guard values.isRegularFile == true, values.isSymbolicLink == false else { continue }
            sources.append((item, values.contentModificationDate ?? values.creationDate ?? .distantPast))
        }
        // "Most recent" is filesystem modification time, not a guessed clinical date.
        // A filename tie-break makes identical timestamps deterministic and testable.
        return sources.sorted {
            $0.date == $1.date ? $0.url.lastPathComponent < $1.url.lastPathComponent : $0.date > $1.date
        }.map(\.url)
    }

    /// Treat a Files-editable JSON as untrusted input: bound the read, decode the
    /// declared schema, and validate it before any value reaches the UI or local API.
    private func loadSaved(at url: URL) throws -> STIReport {
        do {
            let data = try PDFReportReader.readData(at: url, maximumBytes: 256 * 1_024)
            let saved = try JSONDecoder().decode(SavedSTIReport.self, from: data)
            guard saved.isValid else { throw ResultsError.invalidSavedReport }
            return saved.report
        } catch {
            // Do not silently replace a corrupt/user-edited saved display on startup.
            throw ResultsError.invalidSavedReport
        }
    }

    private func save(_ report: STIReport, to url: URL) throws {
        guard report.isValid else { throw ResultsError.invalidSavedReport }
        let encoder = JSONEncoder()
        // A readable, stable key order makes the single file inspectable in Files.
        // Sharing uses its own compact encoding of the same allowlisted fields.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(SavedSTIReport(report: report))
        var outcome: Result<Void, Error>?
        var coordinationError: NSError?
        let manager = fileManager

        // Foundation coordinates with Files. Atomic replacement preserves the old
        // complete JSON on a write failure; completeFileProtection protects new bytes.
        // The owning Results directory already requests exclusion from backups.
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { coordinatedURL in
            outcome = Result {
                // Recheck inside the coordinated accessor, not only during discovery:
                // a replaced path must not redirect our write through a symbolic link.
                if (try? coordinatedURL.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                    throw ResultsError.unsafeLocation
                }
                if manager.fileExists(atPath: coordinatedURL.path) {
                    let values = try coordinatedURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard values.isRegularFile == true, values.isSymbolicLink == false else {
                        throw ResultsError.unsafeLocation
                    }
                }
                try data.write(to: coordinatedURL, options: [.atomic, .completeFileProtection])
            }
        }
        // Coordination errors and accessor/write errors are separate API channels.
        // Surface either failure so the UI never reports a save that did not complete.
        if let coordinationError { throw coordinationError }
        guard let outcome else { throw ResultsError.unreadableDocument }
        try outcome.get()
    }
}
