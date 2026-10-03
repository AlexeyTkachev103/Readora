"""Package a real unsigned iOS .app and verify its embedded version."""
import argparse
import hashlib
import json
import os
import plistlib
import stat
import zipfile
from pathlib import Path


def package(app, output, version, build, commit):
    app = Path(app)
    with (app / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    if (info.get("CFBundleShortVersionString"), info.get("CFBundleVersion")) != (version, build):
        raise ValueError("Built app version does not match the requested release")
    executable = app / info["CFBundleExecutable"]
    if not executable.is_file() or executable.stat().st_size == 0:
        raise ValueError("The built iOS executable is missing or empty")
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    archive_path = output / f"Readora-{version}+{build}-unsigned.ipa"
    with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for item in sorted(app.rglob("*")):
            relative = "Payload/Runner.app/" + item.relative_to(app).as_posix()
            if item.is_symlink():
                entry = zipfile.ZipInfo(relative)
                entry.create_system = 3
                entry.external_attr = (stat.S_IFLNK | 0o777) << 16
                archive.writestr(entry, os.readlink(item))
            elif item.is_file():
                archive.write(item, relative)
    with zipfile.ZipFile(archive_path) as archive:
        if archive.testzip() is not None:
            raise ValueError("IPA archive failed integrity verification")
        if f"Payload/Runner.app/{executable.name}" not in archive.namelist():
            raise ValueError("IPA does not contain the application executable")
    digest = hashlib.sha256(archive_path.read_bytes()).hexdigest()
    archive_path.with_suffix(".ipa.sha256").write_text(f"{digest}  {archive_path.name}\n")
    (output / "build-info.json").write_text(json.dumps({
        "app": "Readora", "version": version, "build": build,
        "bundle_id": info.get("CFBundleIdentifier"),
        "signed": False, "commit": commit, "file": archive_path.name,
        "bytes": archive_path.stat().st_size, "sha256": digest,
    }, indent=2) + "\n")
    print(f"{archive_path} ({archive_path.stat().st_size} bytes)\nSHA256: {digest}")
    return archive_path


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", default="build/ios/iphoneos/Runner.app")
    parser.add_argument("--output", default="action")
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--commit", required=True)
    args = parser.parse_args()
    package(args.app, args.output, args.version, args.build, args.commit)
