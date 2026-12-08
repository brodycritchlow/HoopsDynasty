# Working in this repository

Campus Dynasty is a Flutter rebuild of the original Campus Dynasty 0.8.33 college
basketball simulation. The playable app lives in `app/`; the repository root also
contains reverse-engineering tools, recovered artifacts, and parity notes.

## Before editing

- Check `git status --short` and preserve existing work. Do not reset, discard, or
  overwrite unrelated changes, and do not commit or push unless requested.
- Read the relevant implementation, tests, and documentation before changing game
  behavior. Parts of `app/README.md` describe an early slice and are out of date;
  use current source and tests to establish what is implemented.
- Prefer focused fixes that work with existing saves. Reproduce a reported issue
  with its original save when one is available, using a local copy.
- Keep generated builds, device backups, large artifacts, and signing credentials
  out of source changes. Never print signing secrets or change signing identities
  as part of an unrelated fix.

## Project map

- `app/lib/model/`: players, coaches, schools, and recruits.
- `app/lib/create/`: league, player, recruit, and schedule generation.
- `app/lib/engine/game_engine.dart`: possession simulation and game results.
- `app/lib/league/`: season progression, tournaments, coaching, recruiting,
  transfers, NIL, history, rankings, and save persistence.
- `app/lib/ui/app_state.dart`: application state, preferences, and serialized
  autosaves. `app/lib/ui/screens/` contains screens and navigation flows.
- `app/lib/news/`: game facts, templates, and optional on-device AI recaps.
- `app/lib/util/app_log.dart`: errors, progression breadcrumbs, and memory logs.
- `app/assets/data/`: bundled tables and school definitions.
- `app/test/`: normal unit and widget regression tests.
- `app/test_tools/`: explicit performance, long-dynasty, and diagnostic probes.
- `docs/parity.md`, `docs/open_issues.md`, and `docs/engine_constant_audit.md`:
  parity evidence, deliberate differences, and uncertain readings.
- `scripts/`, `recovered/`, `target/`, `out/`, and `darter24/`: reverse-engineering
  support and artifacts. Some are ignored or only available locally.

## Implementation conventions

- Follow surrounding Dart conventions; format changed Dart files with
  `dart format --line-length 120 <files>` from `app/`.
- Keep simulation rules in the engine or league layer and navigation in the UI.
  Preserve seeded simulation behavior unless the requested fix requires a change.
- The UI supports Original and Modern styles. Use the existing style helpers and
  check both styles when changing shared UI behavior.
- Treat historical quirks and calibrated constants as intentional until evidence
  establishes otherwise. Record material parity changes or newly discovered
  uncertainties in `docs/open_issues.md`.
- For reconstruction from shipped artifacts, verify lifted constants against the
  machine code: tagged Dart Smis can appear doubled. Do not silently substitute
  guesses for documented evidence.

## Saves and long-dynasty performance

- Save slots are `Documents/saves/<id>.meta.json` and `<id>.save.gz`. Metadata and
  save contents must remain consistent; retain atomic writes and queued autosaves.
- Preserve format compatibility. If a layout change needs a format-version bump,
  add migration handling and a round-trip regression test.
- Archives and history grow across decades. Avoid scanning every game inside
  school, coach, candidate, or sort-comparator loops. Use the existing indexes and
  calculate expensive ratings once per valid scope; invalidate caches when their
  inputs change.
- Avoid building multiple full copies of a large save. Keep encoding/compression
  off the UI thread and preserve chunked processing where available.
- Live replay snapshots are temporary. Release them when playback closes while
  retaining the archived event text, scores, and final box score. Archived games
  may have no play-by-play; their screens must still render safely.
- Prevent repeated Continue actions from advancing a step twice. Loading failures
  should be visible and logged, and callers that require success must check the
  loading route's result before advancing.

## Validation

Run Flutter commands from `app/`. The CI configuration currently uses Flutter
3.50.1; the SDK constraint is in `pubspec.yaml`.

```sh
flutter pub get                    # when dependencies need resolving
flutter analyze
flutter test                      # normal suite; also runs in Android release CI
```

During development, run the tests relevant to the changed behavior. Add meaningful
regressions for crashes, progression locks, persistence changes, and performance
bugs. Run `git diff --check` before handing off. Flutter tests require a localhost
socket; if a sandbox blocks it, use the supported permission escalation.

Explicit diagnostics, run when relevant:

```sh
flutter test test_tools/season_timing_test.dart --reporter expanded
flutter test test_tools/long_dynasty_test.dart --reporter expanded
flutter test test_tools/saved_dynasty_probe_test.dart --dart-define=SAVE_BACKUP=/absolute/path/to/exported/Documents --dart-define=SAVE_SLOT=2 --reporter expanded
```

The saved-dynasty probe reads an exported slot and advances it only in memory. Do
not overwrite the user's source save while reproducing a bug. Report measured
timings with their context; desktop test timings are not phone measurements.

## Builds and phone installation

- Build only the requested platform. Use `flutter build ios --release` for a
  signed iPhone build or `flutter build apk --release` for Android.
- When asked to install on a phone, discover the connected device with
  `flutter devices --machine`; do not hard-code a device identifier into source.
- Before updating an existing installation, back up its Documents directory to an
  ignored local directory, such as a unique path under `app/build/`. For iOS,
  `xcrun devicectl device copy from` supports the `appDataContainer` domain with
  the app's bundle identifier.
- Retain the existing bundle/application ID and signing identity. Install over
  the existing app; do not uninstall or clear its data to solve an install issue.
- The iOS release output is `app/build/ios/iphoneos/Runner.app`. Install with
  `xcrun devicectl device install app`, then launch with
  `xcrun devicectl device process launch`. Consult local `--help` for arguments.
- Confirm installation and launch succeeded, and verify an existing save remains
  present. Distinguish local test validation from actions actually verified on
  the phone in the final response.
- `.github/workflows/android-release.yml` publishes a release on pushes. Treat a
  push as a publishing action and follow the user's authorization.
