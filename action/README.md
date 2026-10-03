# Readora IPA output

GitHub Actions packages each successful iOS build into this folder:

- `Readora-<version>+<build>-unsigned.ipa`
- `Readora-<version>+<build>-unsigned.ipa.sha256`
- `build-info.json` with the source commit, embedded version, size, and SHA256.

Download a workflow artifact here with:

```sh
gh run download <run-id> --repo vestitsky/Readora --dir action
```

The generated files are local build outputs and are ignored by Git. The workflow
uploads them as a private GitHub Actions artifact, retained for 90 days.

These IPAs are unsigned. They must be signed by a sideloading tool before they can
be installed on an ordinary iPhone. This workflow does not claim TestFlight or
App Store signing.

## Version rules

The version in `pubspec.yaml` is the base release version. CI derives the displayed
version by adding `run_number - 1` to its patch component. The iOS build number is
`run_number * 100 + run_attempt`, making retries distinct too.

For a `0.1.0+1` base:

| Workflow | Embedded version | Embedded build |
| --- | --- | --- |
| First run | 0.1.0 | 101 |
| Second run | 0.1.1 | 201 |
| Retry of second run | 0.1.1 | 202 |

Keep the workflow file and its run sequence; do not reset numbering. Deliver new
versions from new runs on the latest main branch. Rerunning an older run rebuilds
older source and is not a newer release. The stable bundle identifier is
`app.vestitsky.readora`; keep the same signing identity when upgrading an installed
copy. Versions appear in the app's About dialog and in each IPA filename.

The packaging script checks the version inside `Runner.app/Info.plist` and refuses
to publish an IPA whose embedded identifiers do not match the requested build.
