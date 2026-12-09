import Foundation
import Observation

/// Observable presentation state keeps file-selection policy in the repository and
/// lets unit tests check transitions without rendering SwiftUI or waiting for animation.
@MainActor @Observable
final class DashboardModel {
    private(set) var report: STIReport?
    private(set) var isWorking = true
    private(set) var errorMessage: String?
    private(set) var notice: String?
    private let repository: any ResultsProviding
    @ObservationIgnored private var currentRequest = UUID()

    init(repository: any ResultsProviding = ResultsRepository.shared) {
        self.repository = repository
    }

    /// Derive the label from the validated report already loaded into the dashboard.
    /// Loading or saving a summary switches to Update without another filesystem
    /// check or stored flag; an empty dashboard keeps Find. Branding stays centralized.
    var scanActionTitle: String {
        report == nil ? "Find \(AppIdentity.name)" : "Update \(AppIdentity.name)"
    }

    /// Each invocation supersedes older work. Cancellation and identity checks keep
    /// an obsolete response (including errors/cleanup) from replacing newer UI state.
    func load(scanNew: Bool = false) async {
        guard !Task.isCancelled else { return }
        let request = UUID()
        currentRequest = request
        isWorking = true
        notice = nil
        errorMessage = nil
        defer { if request == currentRequest { isWorking = false } }
        do {
            let outcome: ResultsScan
            if scanNew {
                outcome = try await repository.scanForNewResults()
            } else {
                outcome = try await repository.loadDefault()
            }
            try Task.checkCancellation()
            guard request == currentRequest else { return }
            report = outcome.report
            var messages: [String] = []
            if outcome.keptPreviousReport {
                messages.append("No new STI results were found. Showing your previous saved display.")
            }
            if outcome.skippedUnreadableFiles {
                messages.append("Some PDFs could not be read. The displayed report may not be the newest file; check your originals.")
            }
            notice = messages.isEmpty ? nil : messages.joined(separator: " ")
        } catch is CancellationError {
            // A cancelled load may end its progress state, but cannot change results.
        } catch {
            guard request == currentRequest, !Task.isCancelled else { return }
            // Keep an already visible report on failure and never expose underlying
            // error text, which might contain patient information or private paths.
            errorMessage = "Unlock your device and check the Results folder. If the saved display is damaged, choose \(scanActionTitle) to rebuild it from a PDF."
        }
    }
}
