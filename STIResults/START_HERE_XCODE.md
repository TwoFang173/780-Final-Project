# Start here: launch My Status and run its tests in Xcode

Open this guide from Xcode's **Project navigator**. It is stored beside `README.md` and `STIResults.xcodeproj`, inside the outer `STIResults` folder.

| What you want to do | Xcode action | Standard shortcut |
| --- | --- | --- |
| Find this guide, the README, or source files | View > Navigators > Project | Command-1 |
| Launch the app for manual use | Product > Run | Command-R |
| Run the configured unit and UI tests | Product > Test | Command-U |
| Inspect or run an individual test/suite | View > Navigators > Tests | Command-6 |
| Read build errors | View > Navigators > Issues | Command-5 |
| Read a previous test run and coverage | View > Navigators > Reports | Command-9 |

## 1. Open the complete project on your Mac

1. Download or pull the latest project onto your Mac. Keep the outer `STIResults` folder intact, including `Configuration`, the source/test folders, and `STIResults.xcodeproj`.
2. In Finder, open `780_Final/STIResults/STIResults.xcodeproj`. If you copied only the outer project folder, open the `STIResults.xcodeproj` inside that folder.
3. Allow Xcode to finish loading/indexing the project.
4. Press **Command-1** and expand the top-level **STIResults** project item.
5. Click **START_HERE_XCODE.md**. **README.md** and **license.md** should appear immediately below it.

Open the `.xcodeproj` itself, rather than opening an individual Swift file or opening a new empty project.

### Why the README was missing

The navigator is organized by project references and synchronized folders. The app and test folders were already included, but the README sits outside those folders. It previously had no explicit project reference.

The guide, README, and license now have explicit references in `project.pbxproj`. They are documentation entries only: they are not added to an app/test target or copied into the app bundle.

If you still cannot see them:

1. Save your work, close the project, and reopen the updated `STIResults.xcodeproj`.
2. Press **Command-1**, expand the project, and clear any text or active filters at the bottom of the navigator.
3. Confirm Finder shows this guide beside that same `.xcodeproj`; an older checkout may not have the new references.
4. You can also choose **File > Open** and open the guide directly. It is readable as ordinary Markdown text even without a rendered preview.

## 2. Choose the scheme and a compatible simulator

In Xcode's top toolbar, choose:

- **Scheme:** `STIResults`.
- **Destination:** a specific iPhone or iPad simulator, rather than a generic build-only destination such as Any iOS Device.

The project currently targets **iOS 26.5** and uses Swift 6.2 features. Your Xcode installation needs a compatible Swift compiler/iOS SDK, and the selected simulator must run iOS 26.5 or newer. A newer compatible simulator runtime is fine.

If no compatible simulator appears, open **Xcode > Settings > Components**, install the required iOS platform support/runtime, and wait for installation to finish. Xcode may also offer a **Get** button in the destination selector. Updating Xcode may be necessary if its SDK is too old.

The project and scheme are named `STIResults`; the app's displayed name is **My Status**, configured in `Configuration/Info.plist`.

## 3. Launch the app

1. Select the `STIResults` scheme and your simulator.
2. Choose **Product > Run**, press **Command-R**, or click the toolbar's Run triangle.
3. Wait for the build and installation to finish. Xcode opens the app on the simulated device.
4. Watch the intro finish or tap **Continue** to reach the dashboard.

On a fresh installation with no reports, expect **Nothing to show yet**. Open **Help** for file-placement instructions and use **Back** to return. The normal dashboard launch creates the app's `Documents/Results` folder. The app does not require an account or login.

To stop the debugging session, use Xcode's Stop button. Product > Run starts the app again; Product > Test starts the automated suites.

### Check the Home Screen icon

After **Command-R** installs the app, return to the simulator or device's Home Screen. **My Status** should have a navy tile with the same original teal emblem used in the intro. The project includes standard, dark, and tinted variants; the selected Home Screen appearance determines which is shown. In Xcode, open **STIResults > Assets > AppIcon** to inspect them, and **StatusEmblem** for the intro artwork. No artwork-generation tools are needed to build the committed assets.

If an older tile remains after rebuilding, try **Product > Clean Build Folder**, then **Command-R** again. Keep the installed app's documents if they contain reports: deleting the app also removes its local Results folder.

## 4. Run all automated tests

With the same scheme and simulator selected, choose **Product > Test** or press **Command-U**. No lab report needs to be added first.

The shared scheme already enables both targets:

| Target | What it exercises |
| --- | --- |
| `STIResultsTests` | Parsing, saved JSON/schema, folder/repository behavior, cancellation, dashboard/sharing models, header metadata, local-API encryption/validation, and real synthetic PDF/OCR fixtures. |
| `STIResultsUITests` | Intro/navigation, Help/Back, foreground return, URL entry points, and launch diagnostics. |

Unit cases create synthetic fixtures in isolated temporary locations. UI cases launch and interact with the installed app. Use a simulator containing only synthetic reports; UI diagnostics can include screenshots. Allow UI automation to finish without tapping or changing its screens.

The first run includes compilation and simulator startup. A build error means tests have not started, even if you chose Product > Test.

## 5. Run one suite or one test

Press **Command-6**, expand `STIResultsTests` or `STIResultsUITests`, and click the play/diamond control beside the suite or test you want. You can also use the control beside a test declaration in its Swift source.

Useful starting points:

| Suite/file | Start here when checking |
| --- | --- |
| `STITextParserTests` / `STITextParserBoundaryTests` | Assay/result recognition, references versus results, patient names, and date selection. |
| `ReportHeaderPresentationTests` | Name, collection-only date, missing metadata, and exclusion of legacy non-collection dates. |
| `ResultsRepositoryTests` / `ResultsRepositoryBoundaryTests` | Saved-display priority, explicit rescans, file safety, cancellation, and export. |
| `DashboardModelTests` | Loading, empty/error/recovery states, and obsolete responses. |
| `ResultsSharingModelTests` | Approval, preview consistency, expiry, declines, routing retries, and duplicate-send prevention. |
| `PDFReportReaderTests` / `PDFReportReaderBoundaryTests` | Selectable/scanned PDFs, OCR column separation, locked files, and processing limits. |
| `LocalResultsAPITests` / `LocalResultsAPIValidationTests` | Encrypted callbacks, malformed links, tampering, and protocol limits. |

Parameterized tests expand into multiple input cases. The number of cases Xcode displays can therefore exceed the number of test functions.

## 6. Read results and coverage

Use the **Test navigator** to find failures and click one to inspect its assertion and captured values. Green indicates passing tests, red indicates failures, and skipped tests have their own status.

For the complete run, open **View > Navigators > Reports**, select the Test report, and inspect **Tests**, **Build/Log**, or **Coverage**. Coverage is enabled in the shared scheme; its percentage comes from an actual completed run.

These instructions and the code were prepared from a Windows workspace. No native Xcode run was recorded there. Use your Mac's build/test results to establish whether the native suites pass.

## 7. Try a synthetic report manually

To exercise the Update button with an older saved display, follow the [two-step demo](test_demo/README.md#test-the-update-my-status-button): run `python3 test_demo/update_demo.py old`, wait for its verified app-generated JSON, then run `python3 test_demo/update_demo.py new`. The older display remains until you tap **Update My Status**; `python3 test_demo/update_demo.py verify` checks the new JSON afterward.

For any of the supplied PDFs, see [test_demo](test_demo/README.md). After one Command-R installation on a booted simulator, run `python3 test_demo/seed_demo.py`. It validates a random PDF from the Sample PDF folder, deletes all existing Results contents including JSON, copies the chosen PDF, and launches the app. `python3 test_demo/clear_demo.py` clears Results and opens the empty dashboard. Add `--no-launch` to either command to launch with Command-R yourself. Command-U includes all four PDF fixtures in isolated temporary folders.

After launching the app normally, place a synthetic PDF directly in:

`Files > Browse > On My iPhone / On My iPad > My Status > Results`

For example, print the following text to a PDF from a Mac text editor:

```text
Patient name: Example, Alex
Collected: 2026-12-05
Test date: 2026-12-06
Reported: 2026-12-07
HIV Ag/Ab: Nonreactive
Chlamydia trachomatis: Negative
```

Use the simulator's Files app to place the PDF if available. Alternatively, after installing the app, locate its simulator data container from Mac Terminal:

```sh
xcrun simctl list devices available
xcrun simctl get_app_container <SIMULATOR-UDID> <APP-BUNDLE-IDENTIFIER> data
```

Replace the placeholders with the selected simulator's UUID and the app target's Bundle Identifier from Xcode's Signing & Capabilities settings. The second command prints a directory. In Finder, choose **Go > Go to Folder**, paste that directory followed by `/Documents/Results`, and copy the PDF there.

Back in the app, choose **Find My Status** (or **Update My Status** if saved results are already displayed). Expect the source name first, Date collected showing December 5, then the result cards. The other dates are deliberately different and must not be displayed.

The app creates `mystatus_stiresults_display.json`. After a successful scan or automatic load of this summary, the button reads **Update My Status**. That saved summary remains the default even after another PDF is added. Choose **Update My Status** to replace it. If the collection date is unavailable, the display marks it as not found; received, completed, reported, and performed dates are not substitutes.

## 8. Optional: run on your own iPhone or iPad

Connect and pair the device with your Mac, select it as the destination, and configure **Signing & Capabilities** on the `STIResults` app target. Select your development Team and a valid, unique Bundle Identifier if Xcode requests them. Follow Xcode/device prompts for Developer Mode or trust, then choose **Product > Run**.

Device setup/signing is an Apple development requirement. The app itself continues to use its local, account-free workflow. A compatible physical device is needed to check actual Data Protection/locked-device behavior; simulator checks alone do not establish that behavior.

## 9. Common problems

| What you see | What to check |
| --- | --- |
| Guide/README absent | Reopen the latest `.xcodeproj`, show the Project navigator, expand its root, and clear filters. These files should be top-level entries, not inside the app source folder. |
| Files listed in red | Confirm the documentation, source folders, and Configuration folder were copied with the project. Restore missing files from the same checkout rather than creating empty replacements. |
| No eligible destination / required iOS version unavailable | Install a compatible iOS runtime/platform support in Components settings and select a specific simulator. |
| SDK or Swift feature unavailable | Check Xcode > About Xcode and install a version supporting the project's SDK and Swift requirements. Changing only the deployment target does not add compiler features. |
| Scheme or tests missing | Choose `STIResults`. Under Product > Scheme > Edit Scheme > Test, check that both test targets are enabled. Confirm the shared `STIResults.xcscheme` was included in your copy. |
| Signing/provisioning failure | Confirm whether you selected a simulator or a physical device. For a physical device, finish Team, Bundle Identifier, pairing, and Developer Mode setup as requested by Xcode. |
| Build fails before tests start | Open the Issue navigator with Command-5 and inspect the first compiler error; later errors may be consequences of it. |
| A test fails | Open its failure in the Test navigator. Record the first assertion/error, test name, Xcode version, and destination OS when asking for help. |
| App still shows older results | The saved JSON wins by design. Use Update My Status after changing PDFs or updating extraction rules. |

## 10. Optional: run tests from Mac Terminal

From the outer `STIResults` folder, which contains this guide:

```sh
xcrun simctl list devices available
sh Scripts/test.sh 'platform=iOS Simulator,id=<SIMULATOR-UDID>'
```

To run only the unit/integration target:

```sh
sh Scripts/test.sh 'platform=iOS Simulator,id=<SIMULATOR-UDID>' -only-testing:STIResultsTests
```

The script uses the same shared scheme and creates a unique `TestResults/*.xcresult` bundle, with build output under `.build/DerivedData`. Open a result bundle in Xcode for diagnostics. Those generated directories are ignored by Git. Terminal commands are optional for launching/testing from Xcode's menus.

## Apple references

- [Running your app on simulated or physical devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
- [Downloading and installing additional Xcode components](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components)
- [Managing files and folders in your Xcode project](https://developer.apple.com/documentation/xcode/managing-files-and-folders-in-your-xcode-project)
- [Running tests and interpreting results](https://developer.apple.com/documentation/xcode/running-tests-and-interpreting-results)
- [Configuring your app icon using an asset catalog](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)

For the app's full workflow and source bibliography, open [README.md](README.md). Component terms are in [license.md](license.md).
