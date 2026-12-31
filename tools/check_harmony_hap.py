"""Check a locally built HAP before drafting a Harmony release."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
import zipfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("hap", type=Path)
    parser.add_argument("--tag", required=True, help="Release tag, e.g. v0.8.1-beta.1")
    parser.add_argument("--previous-code", type=int, required=True)
    parser.add_argument("--sha256", help="Published digest for a downloaded copy")
    args = parser.parse_args()
    try:
        with zipfile.ZipFile(args.hap) as archive:
            meta = json.loads(archive.read("module.json"))
        app = meta["app"]
        name, code = app["versionName"], app["versionCode"]
        perms = {item["name"] for item in meta["module"].get("requestPermissions", [])}
        digest = hashlib.sha256()
        with args.hap.open("rb") as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(chunk)
        actual = digest.hexdigest()
        print(f"{name} ({code}) | {app.get('buildMode', 'unknown')} | SHA-256 {actual}")
        errors = []
        if args.tag != "v" + name:
            errors.append("versionName must match the release tag without v")
        if type(code) is not int or code <= args.previous_code:
            errors.append("versionCode must increase from the previous public build")
        for permission in ("ohos.permission.INTERNET", "ohos.permission.GET_NETWORK_INFO"):
            if permission not in perms:
                errors.append("Missing " + permission)
        if args.sha256 and args.sha256.lower() != actual:
            errors.append("SHA-256 mismatch")
    except (OSError, ValueError, KeyError, AttributeError, TypeError, zipfile.BadZipFile) as exc:
        print(f"Cannot inspect HAP: {exc}", file=sys.stderr)
        return 2
    for error in errors:
        print(error, file=sys.stderr)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
