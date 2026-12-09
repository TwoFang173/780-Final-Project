# Load the fictional report for a demo

On a Mac with Python 3.9+ and compatible Xcode, select the **STIResults** scheme and an iOS Simulator. Press **Command-R once** to install the app and keep that simulator booted. From Terminal, change to the outer `STIResults` folder containing the Xcode project and run:

```sh
python3 test_demo/seed_demo.py
```

The helper compiles the actual Swift reader, layout helper, parser, and report model for macOS and checks all 11 expected results. If verification succeeds, it resolves the installed app's current container through Xcode/`simctl`, stops the app, copies the fictional PDF into **Documents/Results**, and launches the app. The source PDF, other files, and saved JSON are preserved. Only an identical demo copy is reused; a different file with the demo filename is never overwritten.

- With no saved JSON, the app scans when it opens.
- With saved results, tap **Update My Status** to display the demo.
- For debugging, select the same simulator and press **Command-R**. **Command-U** runs tests.
- Use a simulator with only fictional reports. The demo copy's modification time is refreshed, but another PDF with a future modification time can still rank ahead of it.

## Options

```sh
# Copy, then launch yourself with Command-R:
python3 test_demo/seed_demo.py --no-launch

# Select a particular booted simulator:
xcrun simctl list devices booted
python3 test_demo/seed_demo.py --simulator <SIMULATOR-UDID>

# Validate without touching a simulator:
python3 test_demo/seed_demo.py --verify-only

# Read the original copy of the same fictional sample:
python3 test_demo/seed_demo.py --source "../Sample PDF/4U-Health-At-Home-STD-Test-Complete-11-Blood-Swab-Urine-STD-Sample-Result.pdf"
```

This helper targets **iOS Simulator**. On a physical iPhone/iPad, use Files as described in Help.

## Expected display

The sample has **John Doe**, a **collection date of 12/02/2026**, and **11 results** across DBS, urine, throat swab, and rectal swab sections. Rectal Chlamydia is **Positive** while urine/throat Chlamydia is **Negative**; reference values must stay separate. Specimen names are appended to assay labels. No explicit performed date is supplied: **Date tests were done** must say **Not found in report**, with collection date separately labeled. DOB, provider, accession number, laboratory details, and interpretation paragraphs are excluded from the saved display.

`fixtures/fictional_sti_report.pdf` is a byte-for-byte copy of the user-provided fictional sample, retaining its printed US BioTek copyright and fictional marker. No open-source license for it was supplied. It is a **test-only Xcode resource**, excluded from production app resources. `fixtures/expected_results.json` is manually reviewed expected output; it is never copied into the app.

## Tests and verification

**Command-U** includes `DemoReportTests` and `PDFTextLayoutTests`: actual PDFKit/Vision extraction, expected fields, exclusion of extra personal fields, specimen separation, blank result cells, and repository saving/reloading in isolated temporary folders. They do not seed a real user's folder. Automated tests may use simulator clones and bring their own bundled fixture; the terminal helper seeds the selected run simulator.

The helper's filesystem and command-routing tests also run on Windows:

```sh
python3 -m unittest discover -s test_demo -p 'test_*.py' -v
```

Checks here included PDF rendering/text inspection, a PDFium geometry check against all expected rows, 8 passing Python tests (Windows skipped the symlink case), and Swift syntax checks. Native Mac/iOS compilation and Apple-framework tests have not run in this Windows workspace. The Mac helper performs native verification before seeding.

Apple's [Simulator session](https://developer.apple.com/videos/play/wwdc2019/418/) documents container access. Full sources and terms are in the [project README](../README.md#sources) and [license inventory](../license.md).
