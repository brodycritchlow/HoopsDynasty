# Campus Dynasty (rebuild)

Flutter rebuild of Campus Dynasty 0.8.33 for Android and iOS, reconstructed from the AOT snapshot in
`../target` with the tooling in `../scripts`.

## Run

```sh
flutter pub get
flutter test                 # core + UI flow tests
flutter run                  # device / simulator
```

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
