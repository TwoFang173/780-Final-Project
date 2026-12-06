import Foundation

/// Only these clinical display fields are serialized; original document text is never saved.
nonisolated struct STITestResult: Codable, Equatable, Sendable, Identifiable {
    let testName: String
    let result: String
    // A content-derived ID keeps SwiftUI ForEach identity stable across reloads.
    // The separator distinguishes the name/value boundary without a persisted UUID.
    var id: String { testName + "\u{001F}" + result }
}

/// Optional metadata represents fields the parser could not safely identify.
/// Codable defines the export allowlist; Sendable permits actor-to-UI value transfer.
nonisolated struct STIReport: Codable, Equatable, Sendable {
    let patientName: String?
    let date: String?
    let dateLabel: String?
    let results: [STITestResult]

    // Bounds and an explicit result vocabulary also apply when reading an edited cache.
    // This checks supported structure/content, not report authenticity or medical truth.
    var isValid: Bool {
        !results.isEmpty && results.count <= 100 &&
        (patientName?.count ?? 0) <= 100 && (date?.count ?? 0) <= 40 &&
        (dateLabel?.count ?? 0) <= 40 &&
        results.allSatisfy {
            $0.testName.count <= 180 &&
            STITextParser.isTestName($0.testName) &&
            STITextParser.isResultValue($0.result)
        }
    }
}

/// The marker distinguishes generated displays from source reports, even after a rename.
nonisolated struct SavedSTIReport: Codable, Sendable {
    static let marker = "mystatus_stiresults_display"
    static let fileName = marker + ".json"
    let format: String
    // Changing the JSON contract requires a version decision; unknown versions are
    // rejected rather than being interpreted using assumptions from schema version 1.
    let schemaVersion: Int
    let report: STIReport

    init(report: STIReport) {
        self.format = Self.marker
        self.schemaVersion = 1
        self.report = report
    }

    var isValid: Bool {
        format == Self.marker && schemaVersion == 1 && report.isValid
    }

    static func recognizes(_ data: Data) -> Bool {
        // JSONSerialization checks just the format marker, including future versions.
        // Generated data must never be treated as a new laboratory source document.
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return object["format"] as? String == marker
    }
}

/// Categorize failures without embedding patient text or private file paths.
/// Views translate these/underlying errors into generic, actionable UI messages.
nonisolated enum ResultsError: Error, Equatable {
    case invalidSavedReport
    case unreadableDocument
    case documentTooLarge
    case unsafeLocation
}

/// Transient status only. Skipped documents are a warning, not evidence of negative results.
nonisolated struct ResultsScan: Sendable {
    let report: STIReport?
    let skippedUnreadableFiles: Bool
    var keptPreviousReport = false
}

/// One in-memory export snapshot keeps the consent preview and sent bytes identical.
/// It is discarded with the sharing view and is never written as another report file.
nonisolated struct SavedResultsExport: Sendable {
    let report: STIReport
    let json: Data
}
