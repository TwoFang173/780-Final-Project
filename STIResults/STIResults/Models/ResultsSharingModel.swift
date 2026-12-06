import Foundation
import Observation

/// Owns one request's transient preview/approval state. Repository, clock, and URL
/// routing are injected so tests can prove no export occurs just by opening a link.
@MainActor @Observable
final class ResultsSharingModel {
    typealias OpenURL = @MainActor (URL, @escaping @MainActor (Bool) -> Void) -> Void

    let request: LocalResultsAPI.Request
    private(set) var snapshot: SavedResultsExport?
    private(set) var isLoading = true
    private(set) var isReturning = false
    private(set) var didReturn = false
    private(set) var failure: LocalResultsAPI.FailureStatus?
    private(set) var message: String?
    private let repository: any ResultsProviding
    private let now: @MainActor () -> Date
    @ObservationIgnored private var activeReturn: UUID?
    @ObservationIgnored private var hasStartedLoading = false

    init(
        request: LocalResultsAPI.Request,
        repository: any ResultsProviding = ResultsRepository.shared,
        now: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.request = request
        self.repository = repository
        self.now = now
    }

    /// Loading is read-only and never initiates a callback. Validate freshness again
    /// after the await because coordination or a locked file can delay the snapshot.
    func load() async {
        guard !hasStartedLoading, !Task.isCancelled else { return }
        hasStartedLoading = true
        defer { isLoading = false }
        do {
            try LocalResultsAPI.requireFresh(request, now: now())
            let saved = try await repository.savedJSONForSharing()
            try Task.checkCancellation()
            try LocalResultsAPI.requireFresh(request, now: now())
            if let saved {
                guard saved.json.count <= LocalResultsAPI.maximumJSONBytes else {
                    throw LocalResultsAPI.ProtocolError.payloadTooLarge
                }
                snapshot = saved
            } else {
                failure = .noSavedResults
                message = "There is no saved display to share. Open the dashboard to scan your PDFs first."
            }
        } catch is CancellationError {
            // Cancellation never grants consent or starts a response.
        } catch LocalResultsAPI.ProtocolError.expired {
            fail(.expired, message: "This request expired. Start a new request in the other app.")
        } catch LocalResultsAPI.ProtocolError.payloadTooLarge {
            fail(.payloadTooLarge, message: "This saved display exceeds the local sharing size limit.")
        } catch {
            fail(.unavailable, message: "The saved display could not be read. Check it in the dashboard first.")
        }
    }

    /// Only the explicit Share action calls this method. The exact preview bytes are
    /// encrypted; approval does not reread a file another process could have replaced.
    func approve(openURL: OpenURL) {
        guard let snapshot, !isLoading, failure == nil, !isReturning, !didReturn else { return }
        do {
            try LocalResultsAPI.requireFresh(request, now: now())
            // FUTURE BILLING AUTHORIZATION: after explicit user approval and before
            // export, a trusted service could verify authenticated partner entitlement/
            // rate. Scheme names do not establish identity. Keep billing secrets off
            // device. No billing service, fee calculation, or charge is implemented.
            let url = try LocalResultsAPI.successCallback(json: snapshot.json, for: request, now: now())
            returnToCaller(url, openURL: openURL)
        } catch LocalResultsAPI.ProtocolError.expired {
            fail(.expired, message: "This request expired. Start a new request in the other app.")
        } catch LocalResultsAPI.ProtocolError.payloadTooLarge {
            fail(.payloadTooLarge, message: "This saved display exceeds the local sharing size limit.")
        } catch {
            fail(.unavailable, message: "The encrypted response could not be prepared.")
        }
    }

    /// Decline/error actions return status only. Closing the view calls neither
    /// method, so the caller simply expires its pending request without receiving data.
    func returnFailure(_ status: LocalResultsAPI.FailureStatus, openURL: OpenURL) {
        guard !isLoading, !isReturning, !didReturn else { return }
        do {
            returnToCaller(try LocalResultsAPI.failureCallback(status, for: request), openURL: openURL)
        } catch {
            message = "The return link could not be prepared. Close to return to the dashboard."
        }
    }

    private func fail(_ status: LocalResultsAPI.FailureStatus, message: String) {
        failure = status
        self.message = message
    }

    private func returnToCaller(_ url: URL, openURL: OpenURL) {
        let attempt = UUID()
        activeReturn = attempt
        isReturning = true
        openURL(url) { [weak self] accepted in
            guard let self, self.activeReturn == attempt, !self.didReturn else { return }
            self.activeReturn = nil
            if accepted {
                // FUTURE BILLING USAGE: only an authenticated recipient acknowledgement,
                // deduplicated by request.id, could establish a billable delivery.
                // URL-routing acceptance is not proof of JSON consumption. Declines,
                // errors, retries, and timeouts must not cause duplicate charges.
                // No acknowledgement service, usage recording, or charging exists here.
                self.snapshot = nil
                self.didReturn = true
                // Remain disabled through dismissal so a second tap cannot send again.
            } else {
                self.isReturning = false
                self.message = "The receiving app could not be opened. Try again or choose Close."
            }
        }
    }
}
