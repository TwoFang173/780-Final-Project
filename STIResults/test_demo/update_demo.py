#!/usr/bin/env python3
"""Demonstrate saved-display priority: old report -> add new PDF -> press Update.

python3 test_demo/update_demo.py old
python3 test_demo/update_demo.py new
python3 test_demo/update_demo.py verify
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import time

from demo_support import (FIXTURES, DEMO_FILENAME, DemoError, require_mac,
                          add_simulator_options, locate_app, checked_results,
                          stop_app, launch_app)
from seed_demo import build_validator, verify_pdf, replace_with_sample

SAVED_FILENAME = "mystatus_stiresults_display.json"
NEW_FILENAME = "update_new.pdf"
CASES = {
    "old": ("sample-report-std-panel.pdf", "sample-report-std-panel.expected.json"),
    "new": ("fictional_sti_report.pdf", "expected_results.json"),
}


def expected_report(stage):
    return json.loads((FIXTURES / CASES[stage][1]).read_text(encoding="utf-8"))


def saved_bytes(results):
    """Read only the real app's summary; this helper never manufactures a JSON file."""
    saved = results / SAVED_FILENAME
    if saved.is_symlink():
        raise DemoError("Refusing a redirected saved JSON file.")
    if not saved.exists():
        return None
    if not saved.is_file() or saved.stat().st_size > 256 * 1024:
        raise DemoError("The saved JSON is not a supported summary file.")
    return saved.read_bytes()


def matches_report(data, expected):
    if data is None:
        return False
    try:
        saved = json.loads(data)
        return (saved.get("format") == expected["format"] and
                saved.get("schemaVersion") == expected["schemaVersion"] and
                saved.get("report") == expected["report"])
    except (ValueError, AttributeError, UnicodeError):
        return False


def wait_for_saved_report(container, stage, timeout=30):
    """Observe the app's atomic JSON write with a bounded wait, not a fixed delay."""
    results = checked_results(container)
    expected = expected_report(stage)
    deadline = time.monotonic() + timeout
    while True:
        data = saved_bytes(results)
        if matches_report(data, expected):
            return data
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            action = "let the app finish its first scan" if stage == "old" else "tap Update My Status and wait for the new results"
            raise DemoError("The app has not saved the expected report. Please " + action + ".")
        time.sleep(min(0.2, remaining))


def add_newer_report(container):
    """Add a second PDF without clearing, replacing, or writing the saved JSON."""
    results = checked_results(container)
    if not results.is_dir():
        raise DemoError("Run the old stage first.")
    before = saved_bytes(results)
    if not matches_report(before, expected_report("old")):
        raise DemoError("Run the old stage and wait for its saved results before adding the new PDF.")
    old_source = results / DEMO_FILENAME
    if old_source.is_symlink() or not old_source.is_file() or old_source.read_bytes() != (FIXTURES / CASES["old"][0]).read_bytes():
        raise DemoError("The older demo PDF is missing or changed. Run the old stage again.")
    source = FIXTURES / CASES["new"][0]
    destination = results / NEW_FILENAME
    if destination.is_symlink():
        raise DemoError("Refusing a redirected new-demo filename.")
    if destination.exists() and (not destination.is_file() or destination.read_bytes() != source.read_bytes()):
        raise DemoError("A different file uses the new-demo filename; it was not replaced.")

    if not destination.exists():
        handle, name = tempfile.mkstemp(prefix=".update-demo-", suffix=".pdf", dir=results.parent)
        os.close(handle)
        staged = Path(name)
        try:
            shutil.copyfile(source, staged)
            # Exclusive publication prevents an unexpected existing file from being
            # overwritten. The older PDF and JSON retain their original bytes.
            os.link(staged, destination)
        finally:
            staged.unlink(missing_ok=True)

    # Clinical dates come from the PDFs. Separately, the repository orders source
    # candidates by modification time, so ensure the newer demo PDF ranks first.
    modification_times = [p.stat().st_mtime for p in results.iterdir()
                          if p.is_file() and not p.is_symlink() and p.suffix.lower() == ".pdf"]
    newest = max([time.time(), *modification_times]) + 2
    os.utime(destination, (newest, newest))
    if saved_bytes(results) != before:
        raise DemoError("The saved JSON changed while adding the PDF. Repeat the old stage.")
    return destination


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("stage", choices=["old", "new", "verify"])
    add_simulator_options(parser)
    args = parser.parse_args(argv)
    try:
        require_mac()
        if args.stage == "verify":
            _, container = locate_app(args)
            print("Waiting up to 30 seconds for the app's updated JSON...")
            wait_for_saved_report(container, "new")
            print("Verified: the app saved the newer report collected 12/02/2026.")
            return 0

        # Native extraction must pass before stopping the app or changing its files.
        source = FIXTURES / CASES[args.stage][0]
        verify_pdf(source, build_validator())
        bundle, container = locate_app(args)
        stop_app(args.simulator, bundle)
        if args.stage == "old":
            replace_with_sample(source, container)
            launch_app(args, bundle)
            if not args.no_launch:
                print("Waiting up to 30 seconds for the app to generate its older JSON...")
                wait_for_saved_report(container, "old")
                print("Older JSON verified. Date collected: 27.04.2016.")
            else:
                print("Press Command-R and wait for the older results and saved JSON.")
            print("Next run: python3 test_demo/update_demo.py new")
        else:
            destination = add_newer_report(container)
            launch_app(args, bundle)
            print("Added:", destination)
            print("Older JSON is unchanged. The app should still show 27.04.2016.")
            print("Tap Update My Status: expect John Doe, date collected 12/02/2026, and 11 results.")
            print("Optional check: python3 test_demo/update_demo.py verify")
        return 0
    except (DemoError, OSError, ValueError) as error:
        print("Update demo failed:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
