"""Shared, simulator-only file operations for the demo commands (Python 3.9+)."""
import json
from pathlib import Path
import shutil
import subprocess
import sys

PROJECT = Path(__file__).resolve().parent.parent
FIXTURES = PROJECT / "test_demo" / "fixtures"
DEFAULT_SAMPLES = PROJECT.parent / "Sample PDF"
DEMO_FILENAME = "demo_sample.pdf"

class DemoError(RuntimeError):
    pass

def run_tool(arguments, allow_failure=False):
    """Argument arrays avoid shell expansion of filenames and simulator identifiers."""
    try:
        result = subprocess.run(arguments, check=not allow_failure, text=True,
                                capture_output=True, timeout=180)
        return result.stdout.strip()
    except (OSError, subprocess.SubprocessError) as error:
        raise DemoError((getattr(error, "stderr", "") or str(error)).strip()) from error

def require_mac():
    if sys.platform != "darwin":
        raise DemoError("Run on your Mac with Xcode. These commands target iOS Simulator only.")

def add_simulator_options(parser):
    parser.add_argument("--simulator", default="booted", help="Booted simulator UDID; default: booted")
    parser.add_argument("--bundle-id", help="Override the My Status app identifier if changed locally")
    parser.add_argument("--no-launch", action="store_true", help="Leave launching to Command-R")

def app_bundle_id():
    output = run_tool(["xcodebuild", "-project", str(PROJECT / "STIResults.xcodeproj"),
                       "-scheme", "STIResults", "-configuration", "Debug", "-sdk", "iphonesimulator",
                       "-showBuildSettings", "-json"])
    try:
        return next(target["buildSettings"]["PRODUCT_BUNDLE_IDENTIFIER"]
                    for target in json.loads(output) if target["target"] == "STIResults")
    except (ValueError, KeyError, StopIteration, TypeError) as error:
        raise DemoError("Could not resolve the app identifier from Xcode.") from error

def locate_app(args):
    bundle = args.bundle_id or app_bundle_id()
    try:
        location = run_tool(["xcrun", "simctl", "get_app_container", args.simulator, bundle, "data"])
        if not location or not Path(location).is_absolute():
            raise DemoError("simctl did not return an absolute data-container path.")
        container = Path(location)
        checked_results(container)
        return bundle, container
    except DemoError as error:
        raise DemoError("Install once with Command-R on this simulator, then retry. Use --simulator <UDID> if needed.\n" + str(error)) from error

def checked_results(container, create=False):
    """Resolve and bound the exact Documents/Results target before any deletion."""
    if not container.is_absolute():
        raise DemoError("The app data container must be an absolute path.")
    root = container.resolve(strict=True)
    if not root.is_dir() or root == Path(root.anchor):
        raise DemoError("Invalid app data container.")
    results = root / "Documents" / "Results"
    for path in (root / "Documents", results):
        if path.is_symlink() or not path.resolve().is_relative_to(root):
            raise DemoError("Refusing a redirected Documents/Results folder.")
        if path.exists() and not path.is_dir():
            raise DemoError("A file occupies the Results directory path.")
    if create:
        results.mkdir(parents=True, exist_ok=True)
    return results

def clear_results(container):
    """Delete only this verified Results folder's contents, including PDFs and JSON."""
    results = checked_results(container, create=True)
    boundary = results.resolve(strict=True)
    entries = list(results.iterdir())
    # Validate the entire deletion set before starting. Unlink symlinks themselves;
    # never traverse them. Every recursive target must resolve inside Results.
    for entry in entries:
        if not entry.is_symlink() and not entry.resolve(strict=True).is_relative_to(boundary):
            raise DemoError("Refusing an entry redirected outside Results.")
    for entry in entries:
        if entry.is_symlink():
            entry.unlink()
        elif entry.is_dir():
            resolved = entry.resolve(strict=True)
            if not resolved.is_relative_to(boundary) or resolved == boundary:
                raise DemoError("Unsafe recursive deletion target.")
            shutil.rmtree(entry)
        else:
            entry.unlink()
    return results, len(entries)

def stop_app(simulator, bundle):
    # Stopping prevents a concurrent scan from recreating JSON during reset.
    run_tool(["xcrun", "simctl", "terminate", simulator, bundle], allow_failure=True)

def launch_app(args, bundle):
    if not args.no_launch:
        run_tool(["xcrun", "simctl", "launch", args.simulator, bundle])
