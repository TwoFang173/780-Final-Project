//
//  STIResultsApp.swift
//  STIResults
//
//  Created by patron on 12/5/26.
//

import SwiftUI

/// SwiftUI's entry point creates the scene and gives ContentView ownership of
/// launch, dashboard, and sharing navigation without a separate login/session layer.
@main
struct STIResultsApp: App {
    var body: some Scene {
        // WindowGroup lets iOS manage the scene lifecycle. Each window gets its own
        // transient view state; ResultsRepository.shared serializes their file work.
        WindowGroup {
            ContentView()
        }
    }
}
