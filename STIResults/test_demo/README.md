# Simulator demo commands

Use a Mac with Python 3.9+ and the project's compatible Xcode. Select the **STIResults** scheme and an iOS Simulator, press **Command-R once** to install the app, and keep that simulator booted. Run these commands from the outer `STIResults` folder containing the Xcode project.

## Load one random sample

```sh
python3 test_demo/seed_demo.py
```

This selects one regular PDF at random from `../Sample PDF` (PDF extensions are case-insensitive). It compiles the actual Swift reader/parser/model and validates the chosen file **before changing app data**. Known samples must exactly match their reviewed expected results; another PDF must yield a valid supported report.

After validation, it stops the selected simulator app, **deletes every entry in that app's Documents/Results folder, including existing PDFs and saved JSON**, copies just the selected PDF, and opens the app. The app scans it automatically because no saved JSON remains. The source Sample PDF folder is never changed. Staging the complete copy before clearing avoids deleting the existing display when source validation/copying fails.

## Return to the empty default dashboard

```sh
python3 test_demo/clear_demo.py
```

This stops the app, removes **all Results contents** (including hidden files and subfolders), and relaunches it with no PDF or JSON. Expect **Nothing to show yet** and **Find My Status**. The Results directory itself and the rest of the app container remain.

Both commands resolve the app identifier and simulator container through Xcode/simctl each run. Their path checks constrain deletion to that exact app's Documents/Results. Symlinks inside the folder are unlinked without traversing their targets.

## Options

```sh
# Leave launch to Xcode's Command-R:
python3 test_demo/seed_demo.py --no-launch
python3 test_demo/clear_demo.py --no-launch

# Select a particular booted simulator (supported by either command):
xcrun simctl list devices booted
python3 test_demo/seed_demo.py --simulator <SIMULATOR-UDID>
python3 test_demo/clear_demo.py --simulator <SIMULATOR-UDID>

# Validate every PDF without deleting, copying, or opening the app:
python3 test_demo/seed_demo.py --verify-all

# Load a particular sample instead of choosing randomly:
python3 test_demo/seed_demo.py --source "../Sample PDF/S236.pdf"

# Use another folder, or the bundled corpus if only STIResults was transferred:
python3 test_demo/seed_demo.py --samples-dir test_demo/fixtures
```

`--verify-only` validates the selected/random PDF without touching a simulator. An existing PDF in an unfamiliar layout may be rejected or only partially recognized; adding it to the reviewed fixture catalog is needed for an exact regression check. These commands target **iOS Simulator**; on a physical iPhone/iPad, manage the Results files using Files as described in Help. Select the same simulator when returning to **Command-R**.

## Reviewed sample corpus

| Sample | Recognized result rows | Date collected |
| --- | ---: | --- |
| 4U Health Complete-11 | 11, with specimen sections retained | 12/02/2026 |
| S236 | 1 numeric result, 44.00 RATIO; no threshold interpretation | 4/6/2021 |
| sample-report-std-panel | 6 recognized STI assays | 27.04.2016 |
| STD-Test-Panel-Results | 8, including RPR on the second page | Not found in report |

Only the explicitly labeled **collection/sampling date** is extracted and displayed. Received, completed, reported, performed, and birth dates are ignored. Date spelling is retained; ambiguous slash dates are not reformatted. Old JSON labeled with another date kind does not display that date as collection evidence; use **Update My Status** to rescan its original PDF.

The FML sample's Gardnerella vaginalis, Mycoplasma hominis, and Ureaplasma labels remain outside this app's recognized groups; they are omitted rather than treated as negative. Specimen labels keep the Complete-11 urine/throat/rectal results separate. Numeric values retain their stated units and are not converted to positive/negative from the reference range.

`fixtures/samples.json` records each original filename, byte hash, test fixture, and manually reviewed expected JSON. The PDF copies retain their original lab notices/logos and sample markings. No open-source license for them was supplied. All eight PDF/expected-JSON resources are **unit-test-only**; none are bundled into the production app. Expected JSON is never copied into the app as a substitute for parsing.

## Tests and verification

**Command-U** includes parameterized `DemoReportTests` for all four PDFs, exact expected fields, saving/reloading, and excluded personal fields. `PDFTextLayoutTests` and parser/header tests cover continuation pages, units, empty result columns, detached collection labels, aliases, and collection-only dates. Native tests use temporary directories, not a user's real Results folder.

```sh
python3 -m unittest discover -s test_demo -p 'test_*.py' -v
```

The helper tests cover random selection, replacement, clearing JSON/PDFs/hidden entries/subfolders, preservation outside Results, validation failure, and redirected paths. On this Windows host, 13 tests passed and 2 symlink tests were skipped because link creation is unavailable. Independent PDFium geometry checks matched all four expected reports. Swift grammar and Xcode-resource structure were checked; native Mac/iOS compilation and Apple-framework tests still require the Mac. Run `--verify-all` there before the demo.

Apple's [Simulator session](https://developer.apple.com/videos/play/wwdc2019/418/) documents container access. Full sources and resource terms are in the [project README](../README.md#sources) and [license inventory](../license.md).
