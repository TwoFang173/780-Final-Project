import Foundation

/// The UI needs these three operations, not filesystem internals. An async, Sendable
/// contract lets production use the repository actor and tests use isolated fakes.
nonisolated protocol ResultsProviding: Sendable {
    func loadDefault() async throws -> ResultsScan
    func scanForNewResults() async throws -> ResultsScan
    func savedJSONForSharing() async throws -> SavedResultsExport?
}
