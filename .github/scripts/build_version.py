"""Resolve distinct iOS versions for each workflow run and build attempt."""
import os
import re
from pathlib import Path


def resolve(base, run_number, attempt):
    match = re.fullmatch(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)\+([1-9]\d*)", base)
    if not match or run_number < 1 or not 1 <= attempt < 100:
        raise ValueError("Expected semantic version+build, positive run, and attempt 1..99")
    major, minor, patch, _ = map(int, match.groups())
    return f"{major}.{minor}.{patch + run_number - 1}", str(run_number * 100 + attempt)


def main():
    root = Path(__file__).resolve().parents[2]
    base = re.search(r"^version:\s*(\S+)", (root / "pubspec.yaml").read_text(), re.M).group(1)
    version, build = resolve(base, int(os.environ["GITHUB_RUN_NUMBER"]), int(os.environ["GITHUB_RUN_ATTEMPT"]))
    output = f"version={version}\nbuild={build}\nartifact=Readora-ios-{version}-{build}\n"
    print(output, end="")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as stream:
        stream.write(output)


if __name__ == "__main__":
    main()
