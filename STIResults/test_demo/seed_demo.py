#!/usr/bin/env python3
"""Clear the simulator Results folder and load one random PDF from Sample PDF."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import random
import shutil
import sys
import tempfile
from demo_support import (PROJECT, FIXTURES, DEFAULT_SAMPLES, DEMO_FILENAME, DemoError,
                          run_tool, require_mac, add_simulator_options, locate_app,
                          checked_results, clear_results, stop_app, launch_app)

def sample_pdfs(directory):
    """Discover every regular PDF, case-insensitively, without following file links."""
    if not directory.is_dir():
        raise DemoError("Sample PDF folder not found. Use --samples-dir <path>.")
    files = sorted((p for p in directory.iterdir() if p.is_file() and not p.is_symlink() and not p.name.startswith(".")
                    and p.suffix.lower() == ".pdf"), key=lambda p: p.name.casefold())
    if not files:
        raise DemoError("No PDFs were found in the sample folder.")
    return files

def build_validator():
    """Compile production code so validation always uses the current implementation."""
    build = PROJECT / ".build" / "test_demo"
    build.mkdir(parents=True, exist_ok=True)
    executable = build / "VerifyDemo"
    sources = ["STIResults/Models/STIReport.swift", "STIResults/Models/STITextParser.swift",
               "STIResults/Models/PDFTextLayout.swift", "STIResults/Models/PDFReportReader.swift",
               "test_demo/VerifyDemo.swift"]
    run_tool(["xcrun", "--sdk", "macosx", "swiftc", "-target", platform.machine() + "-apple-macosx13.0",
              "-swift-version", "5", "-parse-as-library", *[str(PROJECT / p) for p in sources],
              "-o", str(executable)])
    return executable

def verify_pdf(source, executable):
    """Known samples require exact expected results; other PDFs must yield a valid report."""
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    catalog = json.loads((FIXTURES / "samples.json").read_text(encoding="utf-8"))["samples"]
    known = next((sample for sample in catalog if sample["sha256"] == digest), None)
    arguments = [str(executable), str(source)]
    if known:
        arguments.append(str(FIXTURES / known["expected"]))
    print(run_tool(arguments))

def replace_with_sample(source, container):
    """Stage the complete source before clearing, then leave exactly one demo PDF."""
    source = source.resolve(strict=True)
    results = checked_results(container, create=True)
    if source.is_relative_to(results.resolve(strict=True)):
        raise DemoError("Choose a source outside the app Results folder.")
    # Keep staging outside Results so reset cannot delete it. The source is copied,
    # not moved, and staging is removed even when setup fails.
    handle, name = tempfile.mkstemp(prefix=".mystatus-demo-", suffix=".pdf", dir=results.parent)
    os.close(handle)
    staged = Path(name)
    try:
        shutil.copyfile(source, staged)
        results, count = clear_results(container)
        destination = results / DEMO_FILENAME
        os.replace(staged, destination)
        return destination, count
    finally:
        staged.unlink(missing_ok=True)

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    add_simulator_options(parser)
    parser.add_argument("--samples-dir", type=Path, default=DEFAULT_SAMPLES)
    parser.add_argument("--source", type=Path, help="Use a particular PDF instead of random selection")
    parser.add_argument("--verify-only", action="store_true", help="Validate selection without clearing or copying")
    parser.add_argument("--verify-all", action="store_true", help="Validate all sample PDFs without touching a simulator")
    args = parser.parse_args(argv)
    try:
        require_mac()
        candidates = [args.source.expanduser().resolve(strict=True)] if args.source else sample_pdfs(args.samples_dir.expanduser())
        executable = build_validator()
        if args.verify_all:
            for source in candidates:
                verify_pdf(source, executable)
            return 0
        source = random.choice(candidates)
        print("Selected:", source.name)
        verify_pdf(source, executable)  # A failure must never delete the existing display.
        if args.verify_only:
            return 0
        bundle, container = locate_app(args)
        stop_app(args.simulator, bundle)
        destination, count = replace_with_sample(source, container)
        print("Cleared", count, "Results entries (including saved JSON); copied:", destination)
        launch_app(args, bundle)
        print("The app will scan this PDF on launch. Use the same simulator for Command-R.")
        return 0
    except (DemoError, OSError, ValueError) as error:
        print("Demo setup failed:", error, file=sys.stderr)
        return 1

if __name__ == "__main__":
    raise SystemExit(main())
