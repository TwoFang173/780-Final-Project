import Foundation
import XCTest

/// XCTest drives the installed app through its accessibility elements. Stable IDs
/// keep navigation checks independent of branding changes and animated coordinates.
final class STIResultsUITests: XCTestCase {

    override func setUpWithError() throws {
        // Stop after the first failed navigation check so later taps do not operate
        // on an unexpected screen and obscure the original failure.
        continueAfterFailure = false

    }

    override func tearDownWithError() throws {
        // Do not delete app documents as teardown: this installation may already have
        // reports. Unit-test fixture helpers own and remove their temporary files.
    }

    @MainActor
    func testIntroAutomaticallyOpensDashboard() throws {
        let app = XCUIApplication()
        app.launch()

        // The scroll view identifies the dashboard independently of branding: its
        // app-name toolbar item has been removed. Wait for the real screen instead
        // of using a fixed sleep or relying on the simulator's animation frame rate.
        XCTAssertTrue(app.scrollViews["dashboard.content"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["intro.continue"].waitForNonExistence(timeout: 2))
        // Navigation should work whether this installation's Results folder is empty
        // or already contains user files; UI tests never delete those files as a fixture.
        XCTAssertTrue(app.buttons["dashboard.help"].exists)
    }

    @MainActor
    func testReturningToAppKeepsDashboardVisible() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.scrollViews["dashboard.content"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["intro.continue"].waitForNonExistence(timeout: 2))

        // The intro belongs to this launch's in-memory state; briefly leaving the app
        // should recheck the Results folder without restarting the welcome animation.
        XCUIDevice.shared.press(.home)
        app.activate()

        XCTAssertTrue(app.scrollViews["dashboard.content"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["intro.continue"].exists)
    }

    @MainActor
    func testHelpOpensAndBackReturnsToDashboard() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.scrollViews["dashboard.content"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["intro.continue"].waitForNonExistence(timeout: 2))

        app.buttons["dashboard.help"].tap()
        XCTAssertTrue(app.staticTexts["help.title"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["help.folderPath"].exists)

        // The labeled Back button should pop Help and preserve the dashboard rather
        // than replaying the launch intro or presenting a second dashboard instance.
        app.buttons["help.back"].tap()
        XCTAssertTrue(app.scrollViews["dashboard.content"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["help.title"].waitForNonExistence(timeout: 2))
        XCTAssertTrue(app.buttons["dashboard.help"].exists)
        XCTAssertFalse(app.buttons["intro.continue"].exists)
    }

    @MainActor
    func testMalformedAPIRequestShowsErrorWithoutOpeningConsent() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(
            app.scrollViews["dashboard.content"].waitForExistence(timeout: 8),
            "The dashboard did not appear before sending the malformed request."
        )
        // XCUIApplication.open exercises the real URL registration/SwiftUI handler,
        // unlike a unit test that calls the parser directly. Missing fields are invalid.
        let url = try XCTUnwrap(URL(string: "mystatus://api/v1/saved-results"))
        app.open(url)
        let alert = app.alerts["Could not open request"]
        XCTAssertTrue(
            alert.waitForExistence(timeout: 5),
            "A malformed API request must display the rejection alert."
        )
        let consent = app.descendants(matching: .any)["sharing.title"]
        XCTAssertFalse(consent.exists, "A rejected request must not open a consent sheet.")
        alert.buttons["OK"].tap()

        // Tapping OK starts an asynchronous presentation change. URL-driven launch
        // may also recreate the scene/intro; wait for the actual dashboard instead of
        // querying its toolbar during alert dismissal or scene restoration.
        XCTAssertTrue(
            alert.waitForNonExistence(timeout: 5),
            "The rejection alert did not close after tapping OK."
        )
        XCTAssertTrue(
            app.scrollViews["dashboard.content"].waitForExistence(timeout: 8),
            "The dashboard did not return after the rejection alert closed."
        )
        XCTAssertTrue(
            app.buttons["dashboard.help"].waitForExistence(timeout: 5),
            "The dashboard Help button did not return after rejecting the request."
        )
        // Check the sheet itself as well as its action: an empty/error preview can
        // have no Share button, which alone would not prove consent stayed closed.
        XCTAssertFalse(consent.exists, "A malformed request left a consent sheet open.")
        XCTAssertFalse(app.buttons["sharing.approve"].exists)
    }

    @MainActor
    func testColdAPIRequestSkipsIntroAndCloseReturnsToDashboard() throws {
        let app = XCUIApplication()
        app.terminate()
        var components = URLComponents()
        components.scheme = "mystatus"
        components.host = "api"
        components.path = "/v1/saved-results"
        components.queryItems = [
            URLQueryItem(name: "request_id", value: UUID().uuidString),
            URLQueryItem(name: "issued_at", value: String(Int64(Date().timeIntervalSince1970))),
            URLQueryItem(name: "callback", value: "com.example.uitests://mystatus-results/v1/saved-results"),
            // Public, synthetic X25519 fixture key. Close does not invoke a callback,
            // so the UI test needs neither a recipient app nor a real private key.
            URLQueryItem(name: "public_key", value: "j0DFrbaPJWJK5bIU6nZ6bslNgp09e14a0bpvPiE4KF8")
        ]
        app.open(try XCTUnwrap(components.url))
        let consent = app.descendants(matching: .any)["sharing.title"]
        XCTAssertTrue(consent.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["intro.continue"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(consent.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.scrollViews["dashboard.content"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLaunchPerformance() throws {
        // XCTApplicationLaunchMetric records launch timing; extraction correctness and
        // dashboard navigation are checked separately rather than inferred from speed.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
