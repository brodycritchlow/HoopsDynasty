# Feature parity checklist (original 0.8.33 → port)

Every screen (`*State.build` in main.dart) and route of the original, with the port's status.
`[x]` ported · `[~]` partly · `[ ]` missing. Details of uncertain readings live in `open_issues.md`.

## Screens

| Original | Route | Port | Status |
|---|---|---|---|
| SplashPage / LoadingSplashPage | — | `home_screen.dart` | [x] artwork, About, community link, welcome note |
| NewGame / LoadingNewGame | newGame, loadingNewGame | `choose_school_screen.dart`, `game_options_screen.dart` | [x] |
| NewCoach | newCoach | `new_coach_screen.dart` | [x] |
| NewSettings (Custom universe), EditConference, EditSchool, EditPlayer | newSettings | `game_options_screen.dart`, `edit_screens.dart` | [x] |
| LoadGame / LoadingLoadGame | loadGame | `load_game_screen.dart` | [x] |
| Dashboard (tabs) | dashboard | `shell.dart`, `dashboard_tabs.dart` | [x] |
| News | news | NewsTab, `story_screen.dart` | [x] |
| Strategy | strategy | `strategy_screen.dart` | [x] |
| Rankings (National + one tab per conference) | rankings | `rankings_screen.dart` | [x] |
| Statistics | statistics | `statistics_screen.dart` | [x] |
| Awards | awards | `awards_screen.dart` | [x] |
| History (Champions, POTY, Hall of Fame, GOAT List, Records) | history | `history_screen.dart` | [x] |
| SchoolPagev2 (8 tabs) | school | `school_page.dart` | [x] |
| PlayerPagev2 | player | `player_page.dart` | [x] |
| CoachPagev2 | coach | `coach_page.dart` | [x] |
| ConferencePage | conference | `conference_page.dart` | [x] |
| GamePreview | — | `game_preview_screen.dart` | [x] |
| BoxScore / LiveBoxScore | gameFeed | `box_score_screen.dart` | [x] |
| ConferenceTournament / Tournament | conferenceTournament, nationalTournament | `conference_tournament_screen.dart` | [x] Preview Game / Watch Game Live |
| LoadingSimWeek | loadingWeek | `loading_sim_screen.dart` | [x] |
| LoadingHistoryProgress / CoachProgress | coachProgress | `offseason_screens.dart` | [x] |
| Carousel | coachCarousel, loadingCarousel | `carousel_screen.dart` | [x] |
| Draft / LoadingDraftProgress | draft, loadingDraft | DraftResultsScreen | [x] |
| PlayerProgress / LoadingPlayerProgress | playerProgress, loadingTraining | TrainingScreen | [x] |
| Recruiting / LoadingRecruiting* | recruiting, loadingRecruitingStage/End | `recruiting_screen.dart` | [x] |
| RecruitPagev2 | recruit | `recruit_page.dart` | [x] |
| RecruitFilter | — | `recruit_filter.dart` | [x] |
| CustomSchedule / LoadingNewSeason | customSchedule | `custom_schedule_screen.dart` | [x] |
| Settings | settings | `settings_screen.dart` | [x] |
| About | about | `about_screen.dart` | [x] |

## Engine

- [x] Season sim, rankings, conference + national tournaments, news
- [x] Offseason: records, coach progress, carousel, draft, training, player progression, recruiting
- [x] Awards (getAwards), school award codes (schoolAwardsUpdate)
- [x] Legacy rating + Hall of Fame (legacyUpdate)
- [x] School records (updateSchoolsRecords) and national records
- [x] Custom schedule (week 49)
- [x] Coach retirement for the user / Retire button / new coach in the same universe
- [x] Player history, draft history, weekly ranking history (for the school page chart)
- [x] Matchup prediction (Game Preview), custom universes (schools TXT)
