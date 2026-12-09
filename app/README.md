# Hoops Dynasty

A college basketball dynasty sim (formerly the Campus Dynasty rebuild).

Flutter rebuild of Campus Dynasty 0.8.33 for Android and iOS, reconstructed from the AOT snapshot in
`../target` with the tooling in `../scripts`.

## Run

```sh
flutter pub get
flutter test                 # core + UI flow tests
flutter run                  # device / simulator
```

To build a signed iPhone release, back up any existing Documents/saves, install
over the existing app, and launch it (macOS with Flutter and Xcode required):

```sh
python3 ../scripts/install_iphone.py
python3 ../scripts/install_iphone.py --skip-build  # reuse the existing release build
```

Connect and unlock your iPhone, and close Campus Dynasty before running the
helper. Keep the phone unlocked through launch. If several devices are connected,
pass `--device DEVICE_ID` using the ID from `flutter devices --machine`. Backups
are retained under `app/build/iphone-backups/`; a failed backup stops installation.
The helper works from any directory and retains the project's signing settings.

Screenshots of every main screen in both styles:
`flutter test test_tools/screenshot_test.dart --dart-define=OUT=/tmp/shots`

## What is ported (slice 1)

| Area | Source | Notes |
|---|---|---|
| Data tables | `files/*.dart` | `scripts/extract_data.py` -> `assets/data/*.json` (schools, high schools, names, rivals, archetypes...) |
| Game engine | `game.dart` `gameEngine` + closures | possession sim, fouls/bonus, subs, matchup rolls; constants checked against arm64 (Smi tagging) |
| Player creation | `createPlayerInit`, `getRandomName`, rating functions | full 87-field `Player` |
| League creation | `createSave`, `createCoachInit`, rankings | 15-man rosters, depth chart minutes, walk-ons |
| Schedule | `createNationalSchedule` | 14 non-conf weeks, rivalry week, 14 conference weeks, arch-rival finale |
| Season | `simWeek`, `getSchoolMomentum`, stat totals from `postgame` | |
| UI | `functions/style.dart` | Original style (tokens recovered) + Modern style, switchable in Settings |

## Known gaps / original quirks kept

- Not ported yet: saves (sqflite `DBHelper`), conference/national tournaments, offseason
  (progression/XP, recruiting, draft, coaching carousel), news, awards, live game view, avatars.
- Quirks kept on purpose: both possession clock bonuses read the offense's tactics; steal pick
  weights use `stl-30` to total but `stl-25` to pick; and-ones only fire when leading by 1-4 inside
  10 seconds; the greedy conference schedule repeats ~3% of conference opponents.
