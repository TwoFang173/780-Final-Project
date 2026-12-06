import Foundation

/// Prepares and checks the source folder without reading or copying report contents.
// File work is used from a background actor as well as tests. Opt out of the
// app target's default MainActor isolation; no mutable report state lives here.
nonisolated struct ResultsFolder {
    // Keep the known folder name shared by filesystem setup and the Help instructions.
    static let name = "Results"

    private let fileManager: FileManager
    private let documentsDirectory: URL?

    /// Tests supply a temporary Documents location so they never touch real reports.
    /// Production leaves it nil and asks iOS for the app's current container location.
    init(fileManager: FileManager = .default, documentsDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.documentsDirectory = documentsDirectory
    }

    /// Creates the folder on first use and safely reuses it on later launches.
    /// Errors propagate to the view so it never reports a partially configured folder as ready.
    func prepare() throws -> URL {
        // Foundation's FileManager resolves Documents inside this app's sandbox.
        // Resolving it each time avoids saving a container path that iOS may change.
        // iOS owns this container's lifecycle and removes it when the app is deleted.
        let documentsURL = try documentsDirectory ?? fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        var folderURL = documentsURL.appendingPathComponent(Self.name, isDirectory: true)

        // createDirectory is safe to repeat for an existing directory; it preserves
        // user documents and throws if a regular file occupies the intended location.
        // Complete Data Protection is requested when the directory is first created.
        try fileManager.createDirectory(
            at: folderURL,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )

        // A user-created symbolic link must not redirect the known input location.
        let location = try folderURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard location.isDirectory == true, location.isSymbolicLink == false else {
            throw CocoaError(.fileWriteInvalidFileName)
        }

        // Creation attributes do not update existing directories. Reapply the directory's
        // protection with FileManager so setup also handles a folder recreated in Files.
        // This does not change protection attributes on documents already inside it.
        try fileManager.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: folderURL.path
        )

        // Foundation's URL resource API asks iOS to exclude this folder and its contents
        // from backups. Reapply on setup because file operations can reset the flag.
        // Apple treats this as backup guidance, not a guarantee that no backup can exist.
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try folderURL.setResourceValues(resourceValues)

        // Return only the location. No report contents, index, or extracted data are saved.
        return folderURL
    }

    /// Creates the known location if needed, then checks for visible files directly inside it.
    /// No filename list, report content, or result history is stored by this operation.
    func containsFiles() throws -> Bool {
        let folderURL = try prepare()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]

        // Foundation's shallow directory API lists only immediate children. Hidden items
        // are ignored, and requesting metadata avoids opening documents to inspect them.
        let items = try fileManager.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        )

        for item in items {
            let values = try item.resourceValues(forKeys: keys)

            // Subfolders and symbolic links do not represent a report placed directly
            // here. In particular, do not follow links to files outside the known folder.
            if values.isRegularFile == true && values.isSymbolicLink == false {
                return true
            }
        }

        return false
    }
}
