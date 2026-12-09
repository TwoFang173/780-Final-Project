# My Status

For step-by-step Mac launch and test instructions, open [START_HERE_XCODE.md](START_HERE_XCODE.md). The guide, this README, and `license.md` are now explicit top-level entries in Xcode's Project navigator (Command-1).

For repeatable demos, see [test_demo](test_demo/README.md). After one Command-R installation on a simulator, `python3 test_demo/seed_demo.py` validates one random PDF from `../Sample PDF`, clears all existing app Results contents including JSON, copies the sample, and opens the app. `python3 test_demo/clear_demo.py` clears that same folder and opens the empty default dashboard. Source samples are preserved.

My Status is a SwiftUI iOS app for displaying selected details from local STD/STI lab-report PDFs. It has no account, login, backend, remote processing, or analytics. Integration with other apps is under development; the project includes an experimental local sharing protocol and caller example.

For a two-step Update-button demo, run `python3 test_demo/update_demo.py old`, let the app generate its older JSON, then run `python3 test_demo/update_demo.py new`. The second step preserves that JSON and adds a newer PDF. Tap **Update My Status**, then optionally run `python3 test_demo/update_demo.py verify` to check the app-generated replacement. See the [demo guide](test_demo/README.md#test-the-update-my-status-button).

## App flow

1. A short animated intro introduces the configured app name and transitions to the dashboard. Continue skips it; Reduce Motion uses fades without particles. 
2. The app creates its known local folder at **Files > Browse > On My iPhone / On My iPad > My Status > Results**. The folder is created on first launch post download and uses this folder to read and save files.
3. If `mystatus_stiresults_display.json` exists, it is loaded by default. Adding a new PDF, returning to the app, or pulling down does not replace an existing saved display.
4. Without a saved display, the app tries source PDFs from newest file-modification timestamp to oldest, falling back to creation time if needed. Equal timestamps use filename order. 
5. It skips PDFs without clear STI results and continues until it finds a usable report. If none is found, the dashboard shows **Nothing to show yet**. Hidden files, subdirectories, symbolic links, non-PDFs, and the reserved generated-display filename family are excluded. A generated JSON summary renamed as a PDF is also recognized by its format marker and skipped. The user is responsible for placing the file in the newly created folder.
6. A matching report is displayed as vertically stacked, scrollable test/result cards and saved to the fixed JSON filename. The display includes the patient's name when explicitly labeled, only the explicitly labeled collection/sampling date when found, and recognized test names/result values. Missing names/dates are marked as not found.
7. The dashboard button reads **Find My Status** when no results are loaded and **Update My Status** when a saved report is displayed, including after an automatic JSON load or successful scan. Both actions search the PDFs and overwrite the same saved display after finding a usable report. There is no display history. If that search finds nothing usable, an existing valid display is kept and a message says so. Original PDFs are never overwritten.
8. Integration with other apps is under development. Help presents this as a future feature; the experimental local API and caller example are documented below for development.

### Note
An unreadable, locked, oversized, or damaged PDF is skipped so older PDFs can be tried; a warning explains that the displayed report may not be the newest file. Folder, saved-file, and write errors are shown without exposing private paths. A damaged saved display is not silently replaced on startup: use the dashboard's Find/Update action to rebuild it or remove it in Files.

## Extraction scope and limitations

* This section was AI generated

This version supports **English PDFs, including scanned PDFs**, up to **25 MB and 40 pages per document**. It does not support photos, Word documents, or arbitrary JSON as laboratory sources.

- PDFKit reads embedded text and word-selection rectangles, rebuilding visual rows when stream order differs from the page layout. If no usable positioned/raw text is found, the app renders the page and uses Vision's accurate on-device text recognition. Both paths share row/column reconstruction. Low-confidence OCR text is omitted.
- `STITextParser` accepts header-labeled name/result columns, explicit `Test: Result` pairs, and immediately wrapped `Result:` values. With a table header, it selects the Result column, including when Reference Range comes first. Unlabeled columns and wrapped bare values are skipped because they may be reference ranges.
- Explicit `Tests - DBS`, `Tests - Urine`, `Tests - Throat Swab`, and `Tests - Rectal Swab` headers qualify assay names by specimen. Different specimens stay separate, including differing results for the same assay; conflicts within one specimen still reject the report. Unknown specimen sections are skipped. Positioned form headers can pair a bare `Patient:` label with an adjacent multiword name; unpositioned text retains the explicit `Patient name:` requirement.
- Recognized groups include HIV, chlamydia, gonorrhea, RPR/syphilis/treponemal assays, hepatitis B/C, HSV/genital herpes, HPV, Mycoplasma genitalium (Mgen), and trichomonas/trichomoniasis. Full recognized assay labels are retained, including subtype/method text.
- Sampling/collection aliases, dotted day-month-year dates, explicit abbreviated organism names, Analysis headers, numeric RATIO units, wrapped assay qualifiers, and generic table continuation pages cover the four supplied layouts. Recognition scope still excludes unsupported organisms; see the demo corpus table.
- Explicit qualitative values and limited numeric values/units are preserved. Numeric values are never converted to positive or negative using reference thresholds. Narrative interpretations and reference ranges are not saved as results.
- Only explicitly labeled patient names are extracted. DOB, IDs, addresses, phone numbers, and other personal fields are excluded. Only an explicitly labeled collection/sampling date is retained. Received, completed, reported, performed, and birth dates are ignored. Missing collection dates say Not found in report. Conflicting patient names, collection dates, or results for the same assay cause the document to be skipped. Legacy JSON with another date kind never displays that date as collection evidence; rescan to extract collection from the source.
- This is a conservative, rule-based prototype, not a universal laboratory parser or a report-authentication system. Unfamiliar layouts may be skipped or only partially recognized, and OCR can misread text. The dashboard tells users to compare extracted values with the original report. Real laboratory layouts need validation with de-identified examples before relying on extraction accuracy.

## Recognized groups and public-health sources

* This section was formatted by AI, sources were found by Author

Coverage reviewed **December 6, 2026**. The [WHO STI fact sheet](https://www.who.int/news-room/fact-sheets/detail/sexually-transmitted-infections-%28stis%29) identifies eight pathogens associated with the greatest STI incidence. Comparing that list with the existing parser revealed missing HPV recognition. [CDC identifies Mycoplasma genitalium as a common STI](https://www.cdc.gov/mgen/about/index.html), which was also missing. Both groups have been added; existing coverage, including hepatitis C, is retained.

| Addition or expanded alias coverage | Recognized report-label examples | Source |
| --- | --- | --- |
| HPV / human papillomavirus | HPV, human papillomavirus, high-risk HPV DNA/RNA, HR HPV, HPV16, HPV 16/18/45 | [CDC: About HPV](https://www.cdc.gov/hpv/about/index.html); [CDC: HPV test terminology and genotyping](https://www.cdc.gov/std/treatment-guidelines/hpv-cancer.htm) |
| Mycoplasma genitalium | Mycoplasma genitalium NAAT, M. genitalium, Mgen | [CDC: About Mgen](https://www.cdc.gov/mgen/about/index.html); [CDC: M. genitalium diagnostic considerations](https://www.cdc.gov/std/treatment-guidelines/mycoplasmagenitalium.htm) |
| Additional hepatitis B alias | HBV DNA, alongside existing Hepatitis B and HBsAg labels | [CDC: Hepatitis B / HBV](https://www.cdc.gov/hepatitis-b/about/index.html) |
| Additional syphilis assay aliases | VDRL, Venereal Disease Research Laboratory, TP-PA / TPPA, FTA-ABS | [CDC: Syphilis diagnostic considerations](https://www.cdc.gov/std/treatment-guidelines/syphilis.htm) |
| Common condition-name variants | Genital herpes, trichomoniasis, alongside existing HSV and Trichomonas labels | [CDC: STI types](https://www.cdc.gov/sti/about/index.html); [WHO: STI overview](https://www.who.int/news-room/fact-sheets/detail/sexually-transmitted-infections-%28stis%29) |

These sources inform label coverage, not diagnosis, result interpretation, or a recommendation to order a particular panel. Only explicit results in the supplied report are displayed. Pap/cytology findings do not imply an HPV result. Generic Mycoplasma species, Mycoplasma hominis, Ureaplasma, and the ambiguous abbreviation MG are not automatically classified as Mgen.

Matching is **case-insensitive** for assay labels, result tokens, table headings, patient/date labels, repeated field values, PDF extensions, and generated-name filtering. Original source capitalization is preserved in the display. Case-only duplicates are combined; genuinely different values still cause the report to be rejected as ambiguous. HPV's high-/low-risk assay qualifiers are allowed without permitting risk-assessment prose or vaccine records.

After updating the app, choose **Update My Status** (or **Find My Status** if nothing is displayed) to apply the expanded recognition to PDFs already in the folder. The saved-display priority rule still applies, so an existing JSON is not silently regenerated.

## Saved file and privacy

The app contains the selected name, date/date label, and test/result pairs. It does not contain the source filename/path, DOB, IDs, addresses, full extracted text, extra PDF copies, or a display history. The intent is to prevent the display of PII. The source PDFs and the saved summary remain until the user removes them or deletes the app. A saved display remains available even after the source PDF is removed. To discard these results, remove both the summary and source PDFs; deleting only the summary allows it to be rebuilt from remaining PDFs.

`SavedSTIReport` defines the fixed filename and versioned structure. `Codable` encodes only the declared display fields; the saved file is validated before loading. The filename stays stable if the app's display name changes. Names and health results remain identifying/sensitive information, and both source PDFs and the JSON summary are accessible through Files and local device file sharing.

The Results directory requests complete Data Protection and backup exclusion on setup. The app's generated JSON uses protected atomic writes, coordinated with Files. Atomic replacement avoids leaving a half-written JSON file in the default location; an unsuccessful search never changes the previous file. Existing source files' protection classes are not changed by scanning. 

**Delete App** removes the app's local container, including its source PDFs and saved display. **Offload App** preserves documents and data; removing the Home Screen icon does not uninstall it. Copies elsewhere and device backups are outside the app's control.

## Dashboard and Help

The dashboard has no app-name toolbar item; **Help** stays in the top trailing corner. Its background shares the intro's navy-to-blue/teal gradient and glow, with a stationary frame of the same particles. The background starts no timer or animation schedule. Dark system styling keeps text and controls readable against the blue in either device appearance. The dashboard shows scan progress, the empty state, saved result cards, or a recoverable error. The bottom button reads **Find My Status** without a loaded report and **Update My Status** with one, and stays visible while results scroll. Both labels use the configured app name. Default refreshes load the existing saved display; only this explicit action requests replacement.

Help uses the same static background and has three numbered sections: **1. Add your reports**, **2. View your results**, and **3. Future app integrations**. It gives the Files location and supported PDF limits, explains scanning for the most recent readable report and saving the displayed results as a separate file on the device, and notes that results not found are not displayed and missing collection dates are marked. Future API integration is described only as under development. The privacy and removal sections cover on-device processing and managing local files without API instructions. Its labeled Back button returns to the existing dashboard without replaying the intro. Protocol details remain in this developer README.

## Local API for cooperating iOS apps

* This section was generated by AI.

The provider registers `mystatus` in `Configuration/Info.plist`. This is a local URL-scheme request/callback API, using SwiftUI's `onOpenURL` and `openURL`. It is not an HTTP endpoint or a silent/background read of another app's sandbox. An app such as Tinder would have to implement this protocol itself; nothing here changes or connects an existing third-party app.

Request route (build it with `LocalResultsAPI.makeRequest` rather than interpolating values):

```text
mystatus://api/v1/saved-results?request_id=<UUID>&issued_at=<Unix-seconds>&callback=<URL-encoded-callback>&public_key=<base64url-public-key>
```

| Request field | Contract |
| --- | --- |
| `request_id` | Fresh UUID, matched against one pending request by the caller. |
| `issued_at` | Integer Unix seconds; requests and successful responses expire after 120 seconds. At most 5 seconds of future clock tolerance. |
| `callback` | A registered custom reverse-DNS scheme with fixed host/path, e.g. `com.example.mystatusclient://mystatus-results/v1/saved-results`. No query, fragment, credentials, or port. Network, built-in, and `com.apple.*` schemes are rejected. |
| `public_key` | The caller's ephemeral X25519 public key: 32 bytes, unpadded base64url. The caller keeps its private key in memory. |

All four fields are required. Unknown/duplicate/empty parameters, invalid destinations, unsupported routes, and requests over 4,096 URL bytes are rejected without a callback. A second request cannot replace the destination already being reviewed. Invalid/expired links show a generic error without logging their contents.

On approval, `ResultsRepository.savedJSONForSharing()` reads only the existing valid saved display. It does not scan, rebuild, or overwrite a report. Decoding and re-encoding the fixed `SavedSTIReport` schema removes unknown fields manually added to the JSON. The preview and export use one in-memory snapshot, so a concurrent file change cannot substitute an unseen report. Only declared name/date/test/result fields and schema metadata are exported; source PDFs, filenames, full text, and other extracted personal fields are excluded. A missing, damaged, locked, or oversized summary is not exported.

The callback uses the original callback route with `request_id` and `status`. Successful responses add `sender_key` (ephemeral provider X25519 public key) and `payload` (encrypted JSON). Failure statuses are `declined`, `no_saved_results`, `unavailable`, `payload_too_large`, or `expired`; they carry only the request ID and status. Closing/swiping away produces no callback and the caller should time out.

`LocalResultsAPI.swift` implements both sides of the wire format:

- X25519 agreement, then HKDF-SHA256 with the lowercase UUID's UTF-8 bytes as salt and a 32-byte output key.
- HKDF shared info and AES-GCM authenticated data are the same UTF-8 string: `mystatus-api-v1\n<lowercase UUID>\n<issued_at>\n<canonical callback URL>`, without a trailing newline.
- AES-GCM generates a fresh nonce. `payload` is its combined 12-byte nonce, ciphertext, and 16-byte tag, encoded as unpadded base64url. Public keys use the same encoding.
- Compact JSON is limited to 16 KiB and the callback URL to 32 KiB. Over-limit exports fail explicitly without truncation. These are protocol caps, not a guarantee that every system/app accepts every URL length; verify delivery on actual devices.

Names and results are never plaintext URL parameters, clipboard contents, or temporary export files. The receiving app must keep one pending key/request, check the callback and ID, decrypt/validate, then consume the request once. The example clears its key reference after a response or timeout; this does not promise immediate erasure of all Swift memory copies. Cold callbacks after the caller has lost its pending key cannot be decrypted; start a new request.

**Identity and retention:** custom schemes have no verified ownership. The consent view labels the destination scheme as unverified and requires a request the user just started. Encryption protects the response for the request key and detects tampering; it does not authenticate the provider, recipient brand, laboratory, or accuracy of results. No clinical verification claim is made. The receiver controls its copy and can retain/upload it; deleting My Status does not remove copies in other apps. Domain-verified links and authenticated partner identity would require additional infrastructure.

### Caller integration example

Add [LocalResultsAPI.swift](STIResults/Integration/LocalResultsAPI.swift) and [ResultsAPIClientExample.swift](IntegrationExamples/ResultsAPIClientExample.swift) to the cooperating app's target. The example lives outside the provider's synchronized source folder and is not compiled into My Status. Register the caller's own scheme in its Info.plist, replacing the example scheme in both configuration and Swift:

```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLSchemes</key>
        <array><string>com.example.mystatusclient</string></array>
    </dict>
</array>
```

The core call is:

```swift
let key = Curve25519.KeyAgreement.PrivateKey() // Keep in memory until response/timeout.
let request = try LocalResultsAPI.makeRequest(callback: callbackURL, publicKey: key.publicKey)
openURL(request.url) // My Status opens its per-request consent screen.
// In the caller's root .onOpenURL:
let response = try LocalResultsAPI.decodeCallback(url, for: request, privateKey: key)
```

Use the full example for pending state, routing failures, single-use response handling, and timeout. Call `openURL` directly; this implementation does not probe installation with `canOpenURL` and needs no `LSApplicationQueriesSchemes` entry. The receiver should `Codable`-decode and validate the versioned JSON before building its own display and provide its own clear data-retention controls.

### Future per-call billing comments

`ResultsSharingModel` marks two future integration boundaries: partner entitlement/rate authorization after explicit user approval, and idempotent usage accounting after an authenticated delivery acknowledgement. Scheme ownership and URL-routing success cannot establish partner identity or successful result consumption. Billing secrets would belong in a future trusted service. **No payment SDK, fee calculation, usage counter, network billing call, or charge is implemented.**

The [Sources](#sources) section lists the Apple URL-routing and CryptoKit documentation behind this implementation.

## Configuration and implementation

* This section was generated by AI.

Change **`CFBundleDisplayName` in `Configuration/Info.plist`** to rename the app in one place. `AppIdentity.name` reads that value for the intro, dashboard action labels, Help, sharing preview, and Files instructions. Rebuild and run; the project/scheme/module need no rename. `ResultsFolder.name` defines the known input-folder name.

The supplied Info.plist contains explicit boolean `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` values and is merged with generated metadata in Debug and Release. It is not copied as an ordinary bundle resource. No iCloud container or File Provider extension is used.

The intro and Home Screen tile share an original teal, faceted emblem inside an open orbit, with a navy circular treatment. `STIResults/Assets.xcassets/StatusEmblem.imageset` supplies the intro's scalable artwork; `AppIcon.appiconset` supplies opaque 1024 × 1024 PNGs for standard, dark, and tinted Home Screen appearances. The target already selects `AppIcon` in Debug and Release. The artwork replaces the intro's former SF Symbol because Apple's terms prohibit SF Symbols in app icons or logos; standard interface controls still use system symbols.

Build and run with **Command-R** to install the icon, then return to the device's Home Screen to view **My Status**. To regenerate the committed artwork, run `python3 Scripts/generate_app_icon.py` from this folder with Python and Pillow 13.0.0 installed. The script uses one geometry definition for the intro and all icon variants; these developer tools are not required to build or run the app in Xcode.

- `ResultsFolder`: known location, directory protection/backup settings, and metadata checks.
- `PDFReportReader`: coordinated bounded reads, PDF text, page rendering, and OCR. Original content exists temporarily in memory and is not logged or saved.
- `PDFTextLayout`: shared word-position reconstruction for PDFKit and OCR, including blank result columns and spatially paired form fields. The optional Mac demo validator uses AppKit for thumbnails; the iOS build keeps UIKit.
- `STITextParser`: deterministic field extraction, result association, ambiguity rejection, and PII filtering.
- `STIReport` / `SavedSTIReport`: allowed display fields and saved schema.
- `ResultsRepository`: background actor serializing PDF selection, default loads, and protected atomic replacement. UI work stays on MainActor. Data-only helpers opt out of the target's default MainActor isolation using Swift 6.2's `nonisolated` type annotation.
- `ResultsProviding`: the async, Sendable repository contract; production uses the actor and tests substitute isolated fakes without accessing user documents.
- `DashboardModel` / `ResultsSharingModel`: MainActor presentation state using Observation's `@Observable`. Repository, sharing clock, and callback routing can be supplied by tests. Older responses cannot replace newer dashboard work; sharing requires approval of one preview, blocks duplicate sends, and ignores obsolete routing completions.
- `DashboardView` / `ReportResultsView`: observed loading states and neutral result cards, without interpreting health status.
- `IntroView` / `IntroParticleField`: cancellable SwiftUI animation and a pausable 30 Hz particle canvas.
- `AppBackground` / `ParticleField`: shared intro colors and particle drawing. Dashboard and Help use a fixed elapsed time without a `TimelineView`; only the intro advances the particle clock.
- `LocalResultsAPI` / `ResultsShareConsentView`: strict local protocol, encrypted response, and per-request preview/approval. The dashboard starts after the intro for normal launches and is paused while a sharing sheet is active.

Comments beside significant routines and decision points explain both their purpose and their behavior: scene/state ownership, folder protection, coordinated reads and writes, OCR row/column reconstruction, conservative parsing, saved-display priority, cancellation, and consent/encryption boundaries. They identify the relevant Apple/Swift APIs and explain limits such as heuristic extraction, unverified scheme ownership, and the distinction between URL routing and confirmed delivery.

Test comments explain synthetic fixtures, deterministic clocks/file timestamps, privacy assertions, and the separation between filesystem metadata checks and device validation. Launch screenshots are Xcode test artifacts and should be captured using a test installation containing synthetic reports. Comments should stay aligned with behavior when a routine or protocol changes; obvious styling/declarations do not need line-by-line narration. API/resource terms and optional development-only verification-tool licenses are listed in [license.md](license.md); these tools are separate from the app's dependencies.

Medical, implementation, course-material, testing, and licensing references are consolidated under [Sources](#sources).

## Validation

* This section was generated by AI.

Open `STIResults.xcodeproj` on a Mac with an Xcode/iOS SDK supporting this project's iOS 26.5 deployment target and a compatible installed simulator runtime. Select the shared **STIResults** scheme and simulator, then run **Product > Test** (Command-U). The shared scheme includes both the unit and UI targets with coverage enabled.

From this folder in a Mac terminal:

```sh
xcrun simctl list devices available
# Select an available simulator UUID from that output:
sh Scripts/test.sh 'platform=iOS Simulator,id=<SIMULATOR-UDID>'
# Optional: run only the unit target while working on model/parser behavior:
sh Scripts/test.sh 'platform=iOS Simulator,id=<SIMULATOR-UDID>' -only-testing:STIResultsTests
```

The script invokes `xcodebuild test`, enables code coverage and test timeouts, and writes a unique `TestResults/*.xcresult` bundle plus `.build/DerivedData`. Open the result bundle in Xcode to inspect failures and measured coverage. Generated artifacts are ignored by Git. There is no claimed coverage percentage until a native run produces one; a failed compiler/build step is not a passing test run. The script refuses unsupported hosts before running tests.

| Area | Behavior covered |
| --- | --- |
| Folder and configuration | Creation/reuse/recovery, source preservation, backup/protection metadata, Files integration, and URL registration in the built app. |
| Report/schema | Codable round trips, missing metadata, allowed JSON keys, count/field limits, invalid edited rows, future/foreign formats, and stable result identity across reloads. |
| Parser | Case-insensitive labels/values, Unicode names and PDF spacing, result/reference association including blank cells, collection-date formats and exclusion of other dates, invalid dates, privacy filtering, conflicts, supported values, and oversized panels. |
| Repository | Newest usable PDF, default saved priority, explicit replacement, fallbacks/warnings, protected source exclusion, damaged/oversized/unsupported saved JSON, concurrent loads, cancellation before saving, export allowlisting, and preservation on failures. |
| PDF/OCR integration | Actual selectable/rasterized PDFs, positive result versus negative reference, blank result rejection, renamed generated JSON, corrupt/locked documents, exact byte/page bounds, safe reads, and cancellation. |
| Dashboard model | Default versus explicit scans, empty/error/recovery states, retaining visible results on scan failure, notices, cancellation, and out-of-order completions/cleanup. |
| Sharing model | Read-only preview, one immutable snapshot, no approval before readiness, status-only declines/errors, clock expiry before/after awaits and before approval, cancelled reads, routing failure/retry, stale completions, and duplicate-send prevention. |
| Local API | Encryption round trips/interoperability, tampering and wrong keys/IDs/routes, transcript binding, strict field/base64url validation, time/size limits, and data-free errors. |
| UI automation | Intro, foreground return, Help/Back, malformed deep-link errors, and a cold API request that skips the intro and closes back to the dashboard. |

Unit scenarios use Swift Testing and fresh fixtures for each test. `TestGate` continuations control ordering instead of arbitrary sleeps; fixed clocks and file timestamps make boundary cases repeatable. Stub actors and URL spies isolate state transitions from OCR/system-app behavior. Tests use `#require` for fixture prerequisites and `#expect` for contract assertions, with bounded time limits around asynchronous coordination scenarios. The UIKit/PDFKit/Vision integration cases and XCTest UI cases deliberately exercise real Apple implementations instead of claiming mocks verify them.

UI tests synchronize with visible state changes. After dismissing the malformed-link alert, the test waits for the alert to disappear and the dashboard/Help control to return before checking the final state. It checks the consent sheet itself as well as the Share action, so an empty/error preview cannot be mistaken for no consent screen.

Unit tests use only synthetic documents. They cover folder setup/privacy metadata, visible-file checks, parser values and reference columns, missing fields, rejected ambiguity, PII/schema filtering, newest-match selection, saved-display priority, explicit overwrite, empty search, preservation on an unsuccessful rescan, excluded outputs, unreadable-PDF fallback, corrupt-cache recovery, and PDF text/OCR integration. Parameterized tests exercise new and existing assay labels in upper/lower/original case, mixed-case headers and values, case-only duplicate rows/metadata, true conflicts, and exclusions such as risk assessments, vaccine records, Pap cytology, and unrelated organisms. Repository tests inject a text reader for selection fixtures and check uppercase PDF extensions/reserved names; PDF reader tests separately generate selectable-text and rasterized PDFs using UIKit. UI tests cover intro completion, foreground navigation, and Help/Back without deleting user files as a fixture.

Local API unit tests include an independent Node-crypto interoperability fixture alongside native CryptoKit cases. Export tests verify no PDF scanning or saved-file writes, removal of extra JSON fields, and rejection of damaged/linked summaries. The bundle configuration test checks scheme registration. The independent fixture can be checked on Windows; running its Swift counterpart still requires Xcode.

On a simulator/device with synthetic reports:

1. Confirm the known folder and empty dashboard on first use; open Help and go Back.
2. Add multiple PDFs with different modification dates. Make the newest unrelated and the next newest a panel. Confirm the panel is displayed and exactly one generated JSON appears.
3. Check every extracted value against the original, including a positive result with a negative reference range, numeric values/units, missing names/dates, and a rasterized PDF. Check larger Dynamic Type and long assay names while scrolling.
4. Add a newer panel and relaunch/pull down. Confirm the saved display stays the same and the button reads Update My Status. Choose Update My Status and confirm the same JSON filename is replaced with the new values. With no loaded report, confirm the button reads Find My Status instead.
5. Remove all source PDFs and rescan. Confirm the previous saved display is kept with an explicit message. Remove the saved JSON too and confirm the empty state returns.
6. Exercise a locked/damaged PDF and corrupt saved JSON. Confirm older readable PDFs can be selected with a warning and a corrupt saved display needs an explicit rebuild.
7. Verify protected writes, locked-device behavior, and Delete App versus Offload App on a passcode-protected device. Simulator metadata alone cannot prove physical-device lock or backup behavior.
8. Build a separate caller using IntegrationExamples. Request from both a cold and warm provider; approve and compare decrypted JSON to the preview. Try Don't share, Close/swipe, missing/corrupt JSON, expiry while previewing, an absent caller, and an over-limit summary. Verify that no request exports before approval, retries do not send twice after success, and no PDF or additional private fields are received. Check that a cold API request with PDFs but no saved JSON does not create a summary until the normal dashboard is opened.

**Current verification status:** a native test run was attempted from this Windows workspace; the runner stopped at its macOS/Xcode prerequisite, so **no native unit/UI tests have executed here**. Swift syntax parsing, scheme/plist/source consistency checks, shell syntax validation, and an independent encrypted-fixture check can run here, but they do not type-check Apple SDK usage or establish app behavior, OCR/clinical extraction accuracy, device lock behavior, or backup behavior. Native compilation and the full unit/UI run remain required on a Mac. Visual animation quality, Dynamic Type/VoiceOver usability, actual app-to-app routing, deletion/offloading, and physical-device Data Protection still need the device checks above.

## Sources

The [Xcode start guide's Apple references](START_HERE_XCODE.md#apple-references) cover running the app, installing simulator support, project-file visibility, and test execution.

* This section was created with assistance from AI.

Collected and reviewed **December 6, 2026**. This bibliography consolidates the references recorded in the implementation, project documentation, supplied course materials, and license review. Additional official API pages were checked while preparing this section to document the APIs already in use. Each entry identifies its role rather than implying that an entire linked guideline is implemented.

### Medical information and assay terminology

The December 7, 2026 demo update also checked [CDC's herpes overview](https://www.cdc.gov/herpes/about/index.html) for type 1/type 2 terminology used in explicit Herpes 1/2 assay labels; no result interpretation is added.

These sources informed supported condition names and assay aliases. The app does not implement treatment guidance, screening schedules, clinical thresholds, report authentication, or a determination that someone is free of infection. The parser's result associations, collection-date selection, processing limits, and conservative rejection rules are project design choices.

| Organization and source | Information used in this project |
| --- | --- |
| World Health Organization. [Sexually transmitted infections (STIs)](https://www.who.int/news-room/fact-sheets/detail/sexually-transmitted-infections-%28stis%29). | Common STI/pathogen coverage used to compare the recognized groups and identify missing HPV recognition. |
| Centers for Disease Control and Prevention (CDC). [About Sexually Transmitted Infections (STIs)](https://www.cdc.gov/sti/about/index.html). | STI/STD terminology and condition-name coverage, including genital herpes and trichomoniasis. |
| CDC. [About HPV](https://www.cdc.gov/hpv/about/index.html). | Human papillomavirus/HPV terminology and its inclusion in recognized groups. |
| CDC. [HPV-Associated Cancers and Precancers, STI Treatment Guidelines](https://www.cdc.gov/std/treatment-guidelines/hpv-cancer.htm). | HPV DNA/RNA, high-risk assay, and genotype terminology; distinction between HPV tests and cytology/Pap findings. |
| CDC. [About Mycoplasma genitalium](https://www.cdc.gov/mgen/about/index.html). | Identification of M. genitalium/Mgen as an STI and inclusion of that specific organism. |
| CDC. [Mycoplasma genitalium, STI Treatment Guidelines](https://www.cdc.gov/std/treatment-guidelines/mycoplasmagenitalium.htm). | Species-specific naming and NAAT terminology for report-label recognition. |
| CDC. [Hepatitis B Basics](https://www.cdc.gov/hepatitis-b/about/index.html). | Hepatitis B/hepatitis B virus/HBV name equivalence. |
| CDC. [Syphilis, STI Treatment Guidelines](https://www.cdc.gov/std/treatment-guidelines/syphilis.htm). | Treponema pallidum and assay names including RPR, VDRL, TP-PA, and FTA-ABS. |

### Supplied course materials

These local resources were reviewed for project scope, Swift fundamentals, and the coding practices requested for the app. Links resolve to the existing `References` folder from this README. They are learning references, not runtime dependencies.

| Course-supplied resource | Role |
| --- | --- |
| [CSC680-780 Final Project guidelines](../../References/CSC680-780_FinalProject.pdf). | Assignment scope and API/project expectations; the user directed this project to focus on the finished product rather than the milestone format. |
| [SwiftUI tip calculator project](<../../References/F26W03/Tip calculator_SwiftUI>), especially [the app entry point](<../../References/F26W03/Tip calculator_SwiftUI/Tip calculator_SwiftUI/Tip_calculator_SwiftUIApp.swift>) and [ContentView](<../../References/F26W03/Tip calculator_SwiftUI/Tip calculator_SwiftUI/ContentView.swift>). | SwiftUI `App`/`WindowGroup` structure, composed views, `@State`, button actions, and previews. |
| [CityWeatherApp](../../References/class/CityWeatherApp), especially [ContentView](../../References/class/CityWeatherApp/CityWeatherApp/ContentView.swift) and [WeatherResult](../../References/class/CityWeatherApp/CityWeatherApp/Models/WeatherResult.swift). | Optional model-backed UI and typed JSON decoding. Its weather endpoint is an example-project detail; My Status uses local files and the documented local callback protocol. |
| [UIKit MVC tip calculator](<../../References/Tip calculator_UIKit_MVC>), [UIKit tip calculator](<../../References/Tip calculator_UIKit>), and [week 2 UIKit example](<../../References/W02/Tip calculator_UIKit>). | Separation of calculation/model logic from presentation and comparison with the requested SwiftUI approach. |
| [Structs and classes playground](../../References/F26W03/StructsClasses.playground/Contents.swift), [enums playground](../../References/W02/Enums.playground/Contents.swift), and [optionals playground](../../References/W02/optionals.playground/Contents.swift). | Value/reference types, enum state/error cases, and explicit handling of absent values. |
| [Closures 1](../../References/class/Closures_1.playground/Contents.swift), [Closures 2](../../References/class/Closures_2.playground/Contents.swift), and [singleton example](../../References/class/Singleton.playground/Contents.swift). | Callback/closure syntax and shared-instance context for the repository worker. |

### SwiftUI, Swift, parsing, and presentation

| Official source | Application use |
| --- | --- |
| Apple. [State](https://developer.apple.com/documentation/swiftui/state), [NavigationStack](https://developer.apple.com/documentation/swiftui/navigationstack), and [dismiss](https://developer.apple.com/documentation/swiftui/environmentvalues/dismiss). | Transient view ownership, dashboard-to-Help navigation, and closing Help/consent presentations. |
| Apple. [Canvas](https://developer.apple.com/documentation/swiftui/canvas), [TimelineView](https://developer.apple.com/documentation/swiftui/timelineview), and [accessibilityReduceMotion](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducemotion). | Shared locally drawn particles, a schedule for the intro only, static dashboard/Help decoration, and the Reduce Motion alternative. |
| Apple. [preferredColorScheme(_:)](https://developer.apple.com/documentation/swiftui/view/preferredcolorscheme(_:)), [scrollContentBackground(_:)](https://developer.apple.com/documentation/swiftui/view/scrollcontentbackground(_:)), and [toolbarBackgroundVisibility(_:for:)](https://developer.apple.com/documentation/swiftui/view/toolbarbackgroundvisibility(_:for:)). | Readable dark controls on the navy background, removal of Help's default List fill, and extending the shared blue behind navigation controls. |
| Apple. [App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons), [Configuring your app icon using an asset catalog](https://developer.apple.com/documentation/xcode/configuring-your-app-icon), and [SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols). | Home Screen icon sizing, system-applied corner masks, standard/dark/tinted assets, and the restriction that requires original branding artwork instead of SF Symbols. |
| Pillow project. [Image](https://pillow.readthedocs.io/en/stable/reference/Image.html) and [ImageDraw](https://pillow.readthedocs.io/en/stable/reference/ImageDraw.html). | Development-only rasterization of original geometric artwork, antialiasing, grayscale conversion, and PNG output in `Scripts/generate_app_icon.py`. |
| Apple. [Observable macro](https://developer.apple.com/documentation/observation/observable()). | Observable dashboard/sharing models whose decisions can be tested independently of SwiftUI rendering. |
| Swift project. [SE-0466: Control default actor isolation inference](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0466-control-default-actor-isolation.md). | MainActor defaults, explicit `nonisolated` helpers, and actor boundaries between UI and file work. |
| Apple. [NSRegularExpression](https://developer.apple.com/documentation/foundation/nsregularexpression) and [DateFormatter](https://developer.apple.com/documentation/foundation/dateformatter). | Case-insensitive Unicode field matching, capture ranges, and fixed-format date validation. These API references do not validate the app's laboratory-layout heuristics. |
| Apple. [JSONEncoder](https://developer.apple.com/documentation/foundation/jsonencoder) and [JSONDecoder](https://developer.apple.com/documentation/foundation/jsondecoder). | Codable serialization of the declared saved-display schema and re-encoding approved export fields. |

### PDF/OCR, file access, and retention

Additional demo references: Apple's [PDFPage](https://developer.apple.com/documentation/pdfkit/pdfpage), [PDFSelection.bounds(for:)](https://developer.apple.com/documentation/pdfkit/pdfselection/bounds(for:)), and [NSImage.cgImage(forProposedRect:context:hints:)](https://developer.apple.com/documentation/appkit/nsimage/cgimage(forproposedrect:context:hints:)) for word-selection geometry and the Mac-only thumbnail bridge.

| Official source | Application use |
| --- | --- |
| Apple. [PDFDocument.string](https://developer.apple.com/documentation/pdfkit/pdfdocument/string) and [PDFPage.thumbnail(of:for:)](https://developer.apple.com/documentation/pdfkit/pdfpage/thumbnail(of:for:)). | Embedded PDF text and page-image rendering before local OCR. |
| Apple. [VNRecognizeTextRequest](https://developer.apple.com/documentation/vision/vnrecognizetextrequest) and [Recognizing text in images](https://developer.apple.com/documentation/vision/recognizing-text-in-images). | On-device text recognition and observations used in OCR layout reconstruction. Row/column gap thresholds are project heuristics. |
| Apple. [NSFileCoordinator coordinated reads](https://developer.apple.com/documentation/foundation/nsfilecoordinator/coordinate(readingitemat:options:error:byaccessor:)). | Coordinating access with Files and taking in-memory document snapshots. |
| Apple. [Encrypting your app's files](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files). | Data Protection classes and protected file writes. |
| Apple. [Optimizing your app's data for iCloud backup](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup). | Backup-exclusion requests and their documented limitations. |
| Apple. [File Provider: Share files locally](https://developer.apple.com/documentation/fileprovider#Share-files-locally). | Local Documents/Files integration through the app's Info.plist keys. |
| Apple Support. [How to check the storage on your iPhone and iPad](https://support.apple.com/en-us/108429). | The distinction between deleting an app and offloading it while retaining documents/data. |

### Local API and cryptography

| Official source | Application use |
| --- | --- |
| Apple. [Defining a custom URL scheme for your app](https://developer.apple.com/documentation/xcode/defining-a-custom-url-scheme-for-your-app). | Scheme registration, incoming-parameter validation, and the lack of verified scheme ownership. |
| Apple. [onOpenURL(perform:)](https://developer.apple.com/documentation/swiftui/view/onopenurl(perform:)) and [OpenURLAction completion](https://developer.apple.com/documentation/swiftui/openurlaction/callasfunction(_:completion:)). | Receiving requests and routing callbacks; routing acceptance is distinct from recipient acknowledgement. |
| Apple. [URLComponents](https://developer.apple.com/documentation/foundation/urlcomponents). | Structured URL construction and parsing instead of interpolating untrusted query strings. |
| Apple. [Curve25519.KeyAgreement](https://developer.apple.com/documentation/cryptokit/curve25519/keyagreement). | Ephemeral X25519 public/private keys and shared-secret agreement. |
| Apple. [SharedSecret.hkdfDerivedSymmetricKey(using:salt:sharedInfo:outputByteCount:)](https://developer.apple.com/documentation/cryptokit/sharedsecret/hkdfderivedsymmetrickey(using:salt:sharedinfo:outputbytecount:)). | HKDF-SHA256 key derivation bound to the request's protocol context. |
| Apple. [AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm). | Authenticated encryption and decryption of the approved JSON snapshot. |

The `mystatus://` routes, JSON format marker/schema, callback fields, expiry/size limits, preview/approval policy, and future-billing comment locations are this project's design. They are not an external partner's published API or a medical standard. No third-party app integration or report authenticity is implied by these sources.

### Unit tests, integration tests, and UI automation

The demo helper uses Apple's [Getting the Most out of Simulator, WWDC 2019](https://developer.apple.com/videos/play/wwdc2019/418/) for `simctl` container access; installed `xcrun simctl help` describes the selected version. Python's [subprocess](https://docs.python.org/3/library/subprocess.html), [pathlib](https://docs.python.org/3/library/pathlib.html), and [os](https://docs.python.org/3/library/os.html) references cover shell-free invocation, bounded paths, and exclusive atomic copying.

| Official source | Application use |
| --- | --- |
| Apple. [Migrating a test from XCTest](https://developer.apple.com/documentation/testing/migratingfromxctest). | Swift Testing suite organization, assertions, parameterized cases, and asynchronous test patterns; XCTest remains the UI-automation framework. |
| Apple. [TimeLimitTrait](https://developer.apple.com/documentation/testing/timelimittrait). | Bounded asynchronous model-test scenarios. |
| Apple. [Running tests and interpreting results](https://developer.apple.com/documentation/xcode/running-tests-and-interpreting-results). | Shared-scheme/`xcodebuild test` workflow and native result interpretation. |
| Apple. [XCUIApplication.open(_:)](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/open(_:)). | UI tests that enter through actual app URL handling. |
| Apple. [waitForExistence(timeout:)](https://developer.apple.com/documentation/xcuiautomation/xcuielement/waitforexistence(timeout:)) and [waitForNonExistence(timeout:)](https://developer.apple.com/documentation/xcuiautomation/xcuielement/waitfornonexistence(timeout:)). | Condition-based synchronization with alert dismissal and dashboard restoration. |
| Apple. [PDFDocument.dataRepresentation(options:)](https://developer.apple.com/documentation/pdfkit/pdfdocument/datarepresentation(options:)), [userPasswordOption](https://developer.apple.com/documentation/pdfkit/pdfdocumentwriteoption/userpasswordoption), and [ownerPasswordOption](https://developer.apple.com/documentation/pdfkit/pdfdocumentwriteoption/ownerpasswordoption). | Generation of a synthetic locked-PDF fixture for rejection tests. |

Generated test names, patient details, dates, report text, and cryptographic keys are synthetic. The [sample corpus](test_demo/README.md#reviewed-sample-corpus) contains four user-supplied test-only PDFs, with original notices/sample markings retained. Their [catalog and expected outputs](test_demo/fixtures/samples.json) were checked against the displayed tables; their medical explanation text is not clinical guidance used by the app. No real patient dataset or external laboratory-result API is used. Independent PDF geometry/encryption checks and syntax parsing do not replace native iOS tests or establish medical extraction accuracy.

### Licenses and development-tool provenance

The component-by-component license inventory is [license.md](license.md). Its primary sources, also used in the project's licensing review, are:

The December 7 demo review also used the [pypdf 7.3.0 license](https://github.com/py-pdf/pypdf/blob/7.3.0/LICENSE) and [pypdfium2/PDFium licensing overview](https://github.com/pypdfium2-team/pypdfium2#licensing) for the optional, non-shipping PDF-review tools. The Mac demo helper itself uses Python's standard library and the installed Apple frameworks.

| Official source | Information used |
| --- | --- |
| Swift project. [Swift license and Runtime Library Exception](https://www.swift.org/legal/license.html). | Swift language/standard-library licensing. |
| Swift project. [Swift Testing license](https://github.com/swiftlang/swift-testing/blob/main/LICENSE.txt). | Unit-test library licensing and its Runtime Library Exception. |
| Apple. [Xcode and Apple SDKs Agreement](https://www.apple.com/legal/sla/docs/xcode.pdf) and [SF Symbols guidelines](https://developer.apple.com/design/human-interface-guidelines/sf-symbols). | SDK/framework terms, system-image restrictions, and component-specific notices. |
| Node.js project. [Node.js 24.14.0 license and bundled notices](https://github.com/nodejs/node/blob/v24.14.0/LICENSE). | Provenance/licensing of the development-only runtime used for an independent encryption fixture. |
| Tree-sitter project. [Python bindings/runtime 0.27.0 license](https://github.com/tree-sitter/py-tree-sitter/blob/v0.27.0/LICENSE). | Development-only syntax-checker licensing. |
| Tree-sitter Swift project. [Swift grammar 0.7.4 license](https://github.com/alex-pinkus/tree-sitter-swift/blob/0.7.4/LICENSE). | Development-only Swift grammar licensing. |
| Pillow project. [Pillow 13.0.0 license](https://github.com/python-pillow/Pillow/blob/13.0.0/LICENSE). | MIT-CMU terms for the optional developer tool used to generate the original intro and app-icon artwork. |
| Python Software Foundation. [CPython 3.14.3 license](https://github.com/python/cpython/blob/v3.14.3/LICENSE) and [Python component notices](https://docs.python.org/3.14/license.html). | Development-only source/configuration-check tooling licenses. |

* Implementation, tests, and documentation were developed with OpenAI Codex assistance in this project's development conversation, using the user's requirements and the references above. That conversation supplied product decisions; it is not a medical authority. The application itself has no OpenAI service integration.
