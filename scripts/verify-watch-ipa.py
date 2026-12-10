#!/usr/bin/env python3
"""Validate that an iOS IPA contains the expected, device-platform watchOS app.

This checks package structure and bundle metadata only. It does not prove that
the IPA is signed, accepted by a particular sideloading tool, or installable on
a paired physical Apple Watch.
"""
from __future__ import annotations

import argparse
import json
import plistlib
import sys
import zipfile
from pathlib import PurePosixPath


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


def read_plist(archive: zipfile.ZipFile, path: str) -> dict:
    try:
        return plistlib.loads(archive.read(path))
    except KeyError:
        fail(f"Missing Info.plist: {path}")
    except Exception as exc:
        fail(f"Invalid Info.plist at {path}: {exc}")


def app_roots(names: set[str]) -> list[str]:
    return sorted(
        path[:-len("Info.plist")]
        for path in names
        if path.startswith("Payload/")
        and path.count("/") == 2
        and path.endswith(".app/Info.plist")
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipa", required=True, help="Path to the generated IPA")
    parser.add_argument("--ios-bundle-id", required=True)
    parser.add_argument("--watch-bundle-id", required=True)
    parser.add_argument("--builder-config", default="builder.json")
    parser.add_argument(
        "--require-signing",
        action="store_true",
        help="Require provisioning profiles and code-signature resources in both apps",
    )
    args = parser.parse_args()

    try:
        archive = zipfile.ZipFile(args.ipa)
    except (OSError, zipfile.BadZipFile) as exc:
        fail(f"Cannot open IPA '{args.ipa}': {exc}")

    with archive:
        names = set(archive.namelist())
        roots = app_roots(names)
        if len(roots) != 1:
            fail(f"Expected one top-level iOS app in Payload; found {len(roots)}")

        ios_root = roots[0]
        ios_info_path = ios_root + "Info.plist"
        ios_info = read_plist(archive, ios_info_path)
        if ios_info.get("CFBundleIdentifier") != args.ios_bundle_id:
            fail("The top-level app Bundle ID does not match the expected iOS Bundle ID")
        if "iPhoneOS" not in ios_info.get("CFBundleSupportedPlatforms", []):
            fail("The top-level app is not built for the iPhoneOS device platform")

        watch_prefix = ios_root + "Watch/"
        watch_infos = sorted(
            path for path in names
            if path.startswith(watch_prefix) and path.endswith(".app/Info.plist")
        )
        matching_watch = []
        for info_path in watch_infos:
            info = read_plist(archive, info_path)
            if info.get("CFBundleIdentifier") == args.watch_bundle_id:
                matching_watch.append((info_path, info))

        if len(matching_watch) != 1:
            fail(
                "Expected exactly one embedded Watch app with Bundle ID "
                f"'{args.watch_bundle_id}'; found {len(matching_watch)}"
            )

        watch_info_path, watch_info = matching_watch[0]
        watch_root = watch_info_path[:-len("Info.plist")]
        if "WatchOS" not in watch_info.get("CFBundleSupportedPlatforms", []):
            fail("The embedded Watch app is not built for the WatchOS device platform")
        if watch_info.get("WKApplication") is not True:
            fail("The embedded target is not marked as a Watch application")
        if watch_info.get("WKCompanionAppBundleIdentifier") != args.ios_bundle_id:
            fail("The Watch app's companion Bundle ID does not match the iOS app")
        executable = watch_info.get("CFBundleExecutable")
        if not executable or watch_root + executable not in names:
            fail("The embedded Watch app executable is missing from the IPA")

        try:
            with open(args.builder_config, "r", encoding="utf-8") as config_file:
                builder_config = json.load(config_file)
        except (OSError, json.JSONDecodeError) as exc:
            fail(f"Cannot read builder config '{args.builder_config}': {exc}")

        configured_extensions = builder_config.get("ios", {}).get("extensions", [])
        if args.watch_bundle_id not in configured_extensions:
            fail("builder.json ios.extensions does not declare the Watch Bundle ID")

        signed_apps = []
        for root in (ios_root, watch_root):
            has_profile = root + "embedded.mobileprovision" in names
            has_signature = root + "_CodeSignature/CodeResources" in names
            signed_apps.append(has_profile and has_signature)

        if args.require_signing and not all(signed_apps):
            fail("Signing was requested, but one or both app bundles lack a profile/signature")

        print("PASS: iOS app Bundle ID and iPhoneOS platform are valid.")
        print("PASS: embedded Watch app Bundle ID, WatchOS platform and companion ID are valid.")
        print("PASS: Watch app executable exists and builder.json declares the extension.")
        if all(signed_apps):
            print("PASS: both app bundles contain provisioning profiles and code-signature resources.")
        else:
            print("NOTICE: IPA is unsigned or incompletely signed; this is a package check, not an installability guarantee.")
        print("Watch app package validation completed.")


if __name__ == "__main__":
    main()
