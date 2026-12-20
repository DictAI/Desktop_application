#!/usr/bin/env python3
"""Audit the built Sobrano .app, not just its declared permissions.

Usage: python3 tools/audit_ios_permissions.py path/to/Runner.app
Run against the archive's Products/Applications/Runner.app before exporting.
No output includes binary strings other than the explicit API markers below.
"""

import argparse
import json
from pathlib import Path
import plistlib
import subprocess
import sys


FORBIDDEN = (
    b"DKCamera", b"DKImagePickerController", b"DKPhotoGallery",
    b"CLLocationManager", b"requestWhenInUseAuthorization",
    b"PHPhotoLibrary", b"PHAssetCreationRequest", b"UIImagePickerController",
    b"PHPickerViewController", b"AVMediaTypeVideo",
)
UNUSED_KEYS = (
    "NSLocationWhenInUseUsageDescription", "NSLocationAlwaysUsageDescription",
    "NSLocationAlwaysAndWhenInUseUsageDescription", "NSCameraUsageDescription",
    "NSPhotoLibraryUsageDescription", "NSPhotoLibraryAddUsageDescription",
)
MAGICS = {
    b"\xfe\xed\xfa\xce", b"\xce\xfa\xed\xfe",
    b"\xfe\xed\xfa\xcf", b"\xcf\xfa\xed\xfe",
    b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca",
    b"\xca\xfe\xba\xbf", b"\xbf\xba\xfe\xca",
}


def audit(app):
    if not app.is_dir() or app.suffix != ".app":
        raise ValueError("Pass an existing built .app directory")
    with (app / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    errors = []
    if info.get("CFBundleIdentifier") != "com.dictai.app":
        errors.append("Unexpected bundle identifier")
    for key in UNUSED_KEYS:
        if key in info:
            errors.append("Unused privacy description: " + key)
    if not str(info.get("NSMicrophoneUsageDescription", "")).strip():
        errors.append("Missing microphone purpose")
    if "audio" not in info.get("UIBackgroundModes", []):
        errors.append("Missing background audio mode")

    binaries = []
    imports = b""
    for path in sorted(app.rglob("*")):
        if any(marker.decode() in path.name for marker in FORBIDDEN[:3]):
            errors.append("Unused media resource: " + str(path.relative_to(app)))
        if not path.is_file() or path.is_symlink():
            continue
        with path.open("rb") as stream:
            if stream.read(4) not in MAGICS:
                continue
        binaries.append(str(path.relative_to(app)))
        # Dynamic/Swift class metadata also survives stripping; scanning the
        # bytes complements undefined symbol inspection of each Mach-O image.
        data = path.read_bytes()
        for marker in FORBIDDEN:
            if marker in data:
                errors.append(str(path.relative_to(app)) + ": " + marker.decode())
        result = subprocess.run(["xcrun", "nm", "-u", str(path)], capture_output=True)
        if result.returncode:
            errors.append("Could not inspect Mach-O imports: " + str(path.relative_to(app)))
        imports += result.stdout

    if not binaries or info.get("CFBundleExecutable") not in binaries:
        errors.append("Missing app executable")
    for name in (b"UIDocumentPickerViewController", b"AVCaptureDevice"):
        if name not in imports:
            errors.append("Missing required Files/microphone API: " + name.decode())
    if not any(name in imports for name in (b"AVPlayer", b"AVAudioPlayer")):
        errors.append("Missing audio playback API")
    return {
        "bundle_id": info.get("CFBundleIdentifier"),
        "version": info.get("CFBundleShortVersionString"),
        "build": info.get("CFBundleVersion"),
        "mach_o_images": binaries,
        "microphone_background_files_playback": not errors,
        "errors": sorted(set(errors)),
        "status": "FAIL" if errors else "PASS",
        "limit": "Static audit; real iPhone smoke and Apple validation are separate.",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    args = parser.parse_args()
    try:
        report = audit(args.app)
    except (OSError, ValueError, plistlib.InvalidFileException) as error:
        print("Audit could not run: " + str(error), file=sys.stderr)
        return 2
    print(json.dumps(report, indent=2))
    return 0 if report["status"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
