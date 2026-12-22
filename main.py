"""Run this file to start the Personal Finance Tracker."""
import argparse
import sys
from pathlib import Path

DEFAULT_DATA = Path(__file__).resolve().parent / "PFT Transactions.json"


def main():
    parser = argparse.ArgumentParser(description="Personal Finance Tracker")
    parser.add_argument("--data", type=Path, default=DEFAULT_DATA,
                        help="transactions file to use (default: %(default)s)")
    args = parser.parse_args()

    try:
        import tkinter
    except ImportError:
        sys.exit("This Python was installed without Tkinter. See the README for help.")
    if tkinter.TkVersion < 8.6:
        sys.exit(f"This app needs Tk 8.6 or newer, but {sys.executable} has "
                 f"{tkinter.TkVersion}.\nInstall Python from python.org and use that instead.")

    from finance_tracker.app import run
    run(args.data)


if __name__ == "__main__":
    main()
