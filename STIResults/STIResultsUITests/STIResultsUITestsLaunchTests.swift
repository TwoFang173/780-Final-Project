//
//  STIResultsUITestsLaunchTests.swift
//  STIResultsUITests
//
//  Created by patron on 12/5/26.
//

import XCTest

/// Capture launch appearance for Xcode's configured UI variants without changing
/// reports or inventing a login workflow. Use synthetic reports in this test install.
final class STIResultsUITestsLaunchTests: XCTestCase {

    override class var runsForEachTargetApplicationUIConfiguration: Bool {
        // XCTest repeats the launch capture for each enabled target UI configuration.
        true
    }

    override func setUpWithError() throws {
        // A failed launch should end the scenario instead of attaching misleading UI.
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        // XCTAttachment keeps the current UI in Xcode's test result bundle for visual
        // diagnosis, separate from the app's own storage. Screenshots include whatever
        // is visible, which is why this test install should contain synthetic data only.
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Launch Screen"
        // Preserve the diagnostic image for successful runs as well as failures.
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
