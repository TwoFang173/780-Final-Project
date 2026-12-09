import Foundation

/// Keeps every user-facing app-name label connected to one configurable value.
enum AppIdentity {
    // Foundation's Bundle API reads CFBundleDisplayName from Configuration/Info.plist.
    // Edit that one string to rename the intro, dashboard actions, Help, Files, and iOS
    // display name together on the next build. The fallback is for preview/test hosts
    // that might not supply the app's Info.plist, rather than a second branding value.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "App"
}
