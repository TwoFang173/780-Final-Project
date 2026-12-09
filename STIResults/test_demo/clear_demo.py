#!/usr/bin/env python3
"""Remove all contents of the selected simulator app's Results folder for a fresh demo."""
import argparse
import sys
from demo_support import (DemoError, require_mac, add_simulator_options, locate_app,
                          clear_results, stop_app, launch_app)

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    add_simulator_options(parser)
    args = parser.parse_args(argv)
    try:
        require_mac()
        bundle, container = locate_app(args)
        stop_app(args.simulator, bundle)
        results, count = clear_results(container)
        print("Removed", count, "entries from:", results)
        print("No PDFs or saved JSON remain. The app will open at its empty default dashboard.")
        launch_app(args, bundle)
        return 0
    except (DemoError, OSError) as error:
        print("Demo reset failed:", error, file=sys.stderr)
        return 1

if __name__ == "__main__":
    raise SystemExit(main())
