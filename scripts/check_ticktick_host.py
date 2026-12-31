#!/usr/bin/env python3
"""Read-only inventory for Mac QA. Never starts TickTick or certifies isolation."""
import argparse
import os
from pathlib import Path
import plistlib
import pwd
import subprocess
import sys

APP = Path("/Applications/TickTick.app")
IDENTIFIER = "com.TickTick.task.mac"
TEAM = "75TY9UT8AY"
GROUP = TEAM + "." + IDENTIFIER
BUILD = "8.2.20 (922)"
# Version, access to the task app group, outbound client entitlement.
COMPONENTS = {
    IDENTIFIER: (BUILD, True, True),
    IDENTIFIER + ".TickTick-Intents-Extension": (BUILD, True, True),
    IDENTIFIER + ".MainWidget": (BUILD, True, True),
    IDENTIFIER + ".TickTick-Today-Widget": (BUILD, True, True),
    IDENTIFIER + ".TickTick-Safari-Extension": (BUILD, True, False),
    IDENTIFIER + ".TickTick-WidgetConfiguration-Extension": (BUILD, True, False),
    IDENTIFIER + "-LaunchAtLoginHelper": ("1.0.1 (922)", False, False),
    "com.ticktick.TickTickDockTilePlugIn": ("1.0 (922)", False, False),
}


def run(*args):
    return subprocess.run(args, check=True, capture_output=True, timeout=30).stdout


def describe(bundle):
    info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    build = f"{info['CFBundleShortVersionString']} ({info['CFBundleVersion']})"
    signature = subprocess.run(["/usr/bin/codesign", "-dv", "--entitlements", "-", "--xml", bundle],
                               check=True, capture_output=True, timeout=30)
    if f"TeamIdentifier={TEAM}".encode() not in signature.stderr.splitlines():
        raise ValueError(f"Unexpected signing team for {bundle.name}.")
    entitlements = plistlib.loads(signature.stdout) if signature.stdout else {}
    return (info["CFBundleIdentifier"], build,
            GROUP in entitlements.get("com.apple.security.application-groups", ()),
            bool(entitlements.get("com.apple.security.network.client")))


def check_components(rows):
    found = set()
    for name, build, shared, outbound in rows:
        if name in found:
            raise ValueError("Duplicate component. Review installed build.")
        found.add(name)
        if COMPONENTS.get(name) != (build, shared, outbound):
            raise ValueError(f"Build or capabilities changed for {name}.")
    if found != COMPONENTS.keys():
        raise ValueError("Expected app or extension missing.")


def check_login(primary, current, effective, console, admin):
    if primary <= 0 or current <= 0 or current == primary:
        raise ValueError("Use a separate disposable Mac login outside the personal profile.")
    if effective != current or console != current or admin:
        raise ValueError("Run as the standard QA user at the Mac console.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--connected", action="store_true",
                      help="inventory for an authorized current-account session with sync allowed")
    mode.add_argument("--primary-uid", type=int,
                      help="offline testing only, UID recorded before switching to the test login")
    args = parser.parse_args()
    try:
        run("/usr/bin/codesign", "--verify", "--deep", "--strict",
            f'-R=anchor apple generic and identifier "{IDENTIFIER}"', APP)
        bundles = [APP] + sorted(p for p in APP.rglob("*")
                                 if p.suffix in {".app", ".appex", ".xpc", ".docktileplugin"})
        rows = [describe(path) for path in bundles]
        for name, build, shared, outbound in rows:
            print(f"{name} {build} shared={shared} outbound={outbound}")
        check_components(rows)
        for family in ("inet", "inet6"):
            routes = run("/usr/sbin/netstat", "-rn", "-f", family).splitlines()
            if not any(line.startswith(b"Destination") for line in routes):
                raise ValueError("Unavailable routing table.")
            print(f"{family} default routes:", sum(line.split()[:1] == [b"default"] for line in routes))
        current, effective, console = os.getuid(), os.geteuid(), os.stat("/dev/console").st_uid
        if args.connected:
            if not current or current != effective or current != console:
                raise ValueError("Run as the signed-in Mac console user.")
            print("Connected inventory only. Sync is allowed. Verify the account and unique QA markers in the UI.")
            return 0
        pwd.getpwuid(args.primary_uid)
        check_login(args.primary_uid, current, effective, console, b"admin" in run("/usr/bin/id", "-Gn").split())
    except (KeyError, OSError, OverflowError, ValueError, subprocess.SubprocessError,
            plistlib.InvalidFileException) as exc:
        print(f"STOP. {exc}", file=sys.stderr)
        return 1
    print("Inventory only. Verify the disposable profile and outbound isolation before launch.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
