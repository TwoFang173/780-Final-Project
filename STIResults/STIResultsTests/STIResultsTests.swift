//
//  STIResultsTests.swift
//  STIResultsTests
//
//  Created by patron on 12/5/26.
//

import Foundation
import Testing
@testable import STIResults

// Match the app target's MainActor isolation. Each test uses its own temporary
// Documents directory, keeping parallel tests and real user reports separate.
// Swift Testing's @Test discovers each scenario; #expect reports contract failures.
// These tests check filesystem/configuration behavior without real health documents.
@MainActor
struct STIResultsTests {

    @Test func createsResultsInsideDocuments() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let folderURL = try folder.prepare()

        // Check the directory's actual type and location, not just whether a URL exists.
        #expect(folderURL == documentsURL.appendingPathComponent("Results", isDirectory: true))
        let values = try folderURL.resourceValues(forKeys: [.isDirectoryKey])
        #expect(values.isDirectory == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folderURL.path).isEmpty)
    }

    @Test func repeatedSetupPreservesUserDocuments() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let firstURL = try folder.prepare()
        let reportURL = firstURL.appendingPathComponent("sample.txt")
        let originalContents = Data("Synthetic test document".utf8)
        try originalContents.write(to: reportURL)

        let secondURL = try folder.prepare()

        // Relaunching must neither empty the input folder nor create extra report copies.
        #expect(secondURL == firstURL)
        #expect(try Data(contentsOf: reportURL) == originalContents)
        #expect(try FileManager.default.contentsOfDirectory(atPath: secondURL.path) == ["sample.txt"])
    }

    @Test func requestsBackupExclusionAndCompleteDirectoryProtection() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folderURL = try ResultsFolder(documentsDirectory: documentsURL).prepare()

        // These checks verify requested filesystem metadata. Actual device lock behavior
        // and iOS backup decisions still require the device checks in the README.
        let values = try folderURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)

        // The simulator does not reproduce device Data Protection. Check its metadata
        // only on a real iOS device, where the protection class has its intended meaning.
        #if !targetEnvironment(simulator)
        let attributes = try FileManager.default.attributesOfItem(atPath: folderURL.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .complete)
        #endif
    }

    @Test func reappliesBackupExclusionOnExistingFolder() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        var folderURL = try folder.prepare()

        // Simulate another file operation resetting the backup flag between launches.
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        try folderURL.setResourceValues(values)
        #expect(try folderURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == false)

        let preparedURL = try folder.prepare()
        #expect(try preparedURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func appConfigurationExposesDocumentsInFiles() {
        // These must be booleans in the built host app's Info.plist. This catches a
        // configuration regression that would hide an otherwise valid Results folder.
        // Bundle.main inspects the built host app, not a hardcoded copy of the plist.
        #expect(Bundle.main.object(forInfoDictionaryKey: "UIFileSharingEnabled") as? Bool == true)
        #expect(Bundle.main.object(forInfoDictionaryKey: "LSSupportsOpeningDocumentsInPlace") as? Bool == true)
        // The built bundle must register the provider scheme for onOpenURL delivery.
        let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        #expect(schemes.contains(LocalResultsAPI.scheme))
    }

    @Test func recreatesFolderRemovedInFiles() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let originalURL = try folder.prepare()
        try FileManager.default.removeItem(at: originalURL)

        let recreatedURL = try folder.prepare()

        #expect(recreatedURL == originalURL)
        #expect(try recreatedURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true)
    }

    @Test func reportsConflictingFileWithoutOverwritingIt() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let conflictingURL = documentsURL.appendingPathComponent("Results")
        let originalContents = Data("Keep this synthetic document".utf8)
        try originalContents.write(to: conflictingURL)
        let folder = ResultsFolder(documentsDirectory: documentsURL)

        // A file named Results must produce a setup error instead of being replaced.
        #expect(throws: (any Error).self) {
            try folder.prepare()
        }
        #expect(try Data(contentsOf: conflictingURL) == originalContents)
    }

    @Test func firstFileCheckCreatesAnEmptyKnownFolder() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)

        // First-use status must create the location before reporting that it is empty.
        #expect(try folder.containsFiles() == false)
        let folderURL = documentsURL.appendingPathComponent(ResultsFolder.name, isDirectory: true)
        #expect(try folderURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true)
    }

    @Test func fileCheckDetectsAReportWithoutChangingItsContents() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let folderURL = try folder.prepare()
        let reportURL = folderURL.appendingPathComponent("synthetic-report.txt")
        let contents = Data("Synthetic document; no real health information".utf8)
        try contents.write(to: reportURL)

        #expect(try folder.containsFiles() == true)
        #expect(try Data(contentsOf: reportURL) == contents)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folderURL.path) == ["synthetic-report.txt"])
    }

    @Test func fileCheckReflectsDocumentRemoval() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let reportURL = try folder.prepare().appendingPathComponent("synthetic-report.txt")
        try Data("Synthetic document".utf8).write(to: reportURL)
        #expect(try folder.containsFiles() == true)

        // Removing a source file must not leave a cached files-present state behind.
        try FileManager.default.removeItem(at: reportURL)
        #expect(try folder.containsFiles() == false)
    }

    @Test func fileCheckIgnoresHiddenFilesAndSubfolders() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let folderURL = try folder.prepare()
        let subfolderURL = folderURL.appendingPathComponent("Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: subfolderURL, withIntermediateDirectories: true)
        try Data("Synthetic hidden document".utf8).write(to: folderURL.appendingPathComponent(".hidden.txt"))
        try Data("Synthetic nested document".utf8).write(to: subfolderURL.appendingPathComponent("nested.txt"))

        // Instructions require files directly inside Results. Neither hidden metadata
        // nor a nested document should make the default dashboard claim files are ready.
        #expect(try folder.containsFiles() == false)
    }

    @Test func fileCheckDoesNotFollowSymbolicLinks() throws {
        let documentsURL = try makeTemporaryDocumentsDirectory()
        defer { removeTemporaryDirectory(documentsURL) }

        let folder = ResultsFolder(documentsDirectory: documentsURL)
        let folderURL = try folder.prepare()
        let outsideURL = documentsURL.appendingPathComponent("outside-results.txt")
        let contents = Data("Synthetic document outside Results".utf8)
        try contents.write(to: outsideURL)
        try FileManager.default.createSymbolicLink(
            at: folderURL.appendingPathComponent("linked-report.txt"),
            withDestinationURL: outsideURL
        )

        #expect(try folder.containsFiles() == false)
        #expect(try Data(contentsOf: outsideURL) == contents)
    }

    // Foundation's temporaryDirectory plus a UUID gives every test an isolated location.
    private func makeTemporaryDocumentsDirectory() throws -> URL {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("STIResultsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        return directoryURL
    }

    // Cleanup is limited to the temporary location this test created.
    // Record cleanup failure with Swift Testing so leftover fixtures are visible rather
    // than silently hiding a failed filesystem operation behind try?.
    private func removeTemporaryDirectory(_ directoryURL: URL) {
        do {
            try FileManager.default.removeItem(at: directoryURL)
        } catch {
            Issue.record("Could not remove a synthetic test directory.")
        }
    }
}
