import CryptoKit
import SwiftUI

/// Add this view and LocalResultsAPI.swift to a separate cooperating iOS app.
/// Register com.example.mystatusclient in that app's CFBundleURLTypes first.
/// This is a caller example, outside the provider's synchronized Xcode source folder.
/// It does not integrate with or claim endorsement from any existing third-party app.
struct ResultsAPIClientExample: View {
    @Environment(\.openURL) private var openURL
    @State private var pending: Pending?
    @State private var jsonText: String?
    @State private var status = "Request a saved display from the installed results app."

    // Pair the key with exactly the request that created it. All state here is
    // transient example UI state; the provider never receives this private key.
    private struct Pending {
        let request: LocalResultsAPI.Request
        let privateKey: Curve25519.KeyAgreement.PrivateKey
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button("Request saved results", action: requestResults)
                .disabled(pending != nil)
            Text(status)
            if let jsonText {
                // Replace this raw JSON preview with the caller's own decoded result
                // cards. Do not log/persist/upload health data as a debugging shortcut.
                ScrollView {
                    Text(jsonText).font(.callout.monospaced()).textSelection(.enabled)
                }
            }
        }
        .padding()
        // Install this handler at the caller's root view for cold and warm callbacks.
        .onOpenURL(perform: receiveResults)
        // A task keyed by UUID cancels obsolete timeouts. Check the ID again after
        // sleeping so an old task cannot clear a newer request's decryption key.
        .task(id: pending?.request.id) {
            guard let request = pending?.request else { return }
            let remaining = max(0, request.expiresAt.timeIntervalSinceNow)
            do {
                try await Task.sleep(for: .seconds(remaining))
                guard pending?.request.id == request.id else { return }
                pending = nil
                status = "Request expired or was closed without sharing. Try again."
            } catch {
                // A completed/replaced request cancels its obsolete timeout.
            }
        }
    }

    private func requestResults() {
        do {
            guard let callback = URL(
                string: "com.example.mystatusclient://mystatus-results/v1/saved-results"
            ) else { return }
            // CryptoKit makes a new ephemeral key pair for each call. The private key
            // stays in this view's memory; it is never included in the request URL.
            let key = Curve25519.KeyAgreement.PrivateKey()
            let request = try LocalResultsAPI.makeRequest(callback: callback, publicKey: key.publicKey)
            pending = Pending(request: request, privateKey: key)
            jsonText = nil
            status = "Review and approve sharing in the results app."
            // This is the API call. iOS launches the installed provider for approval.
            // No canOpenURL probe or LSApplicationQueriesSchemes entry is required.
            openURL(request.url) { accepted in
                guard !accepted, pending?.request.id == request.id else { return }
                pending = nil
                status = "The results app could not be opened. Confirm it is installed."
            }
        } catch {
            status = "The request could not be created."
        }
    }

    private func receiveResults(_ url: URL) {
        guard let pending else { return } // Ignore unsolicited or repeated callbacks.
        do {
            let response = try LocalResultsAPI.decodeCallback(
                url, for: pending.request, privateKey: pending.privateKey
            )
            // Consume once. This releases our reference to the private key; Swift does
            // not promise immediate erasure of all temporary memory copies.
            self.pending = nil
            switch response {
            case .savedJSON(let json):
                // Production callers should Codable-decode and validate schemaVersion,
                // field limits, and result values before presenting their own UI.
                // Ciphertext integrity does not establish provider/laboratory identity.
                jsonText = String(data: json, encoding: .utf8)
                status = "Saved display received. Verify values against the source report."
            case .failure(let failure):
                status = "No results shared (\(failure.rawValue))."
            }
        } catch {
            // Keep the pending key until timeout so an invalid/unrelated URL cannot
            // consume the legitimate response. Do not include sensitive URL/error text.
            status = "Ignored an invalid or expired response."
        }
    }
}
