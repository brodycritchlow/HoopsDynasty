# Open issues and unclear readings

Everything that is uncertain, simplified, missing or knowingly different from the original 0.8.33,
so it can be revisited. Newest sections at the bottom. Each item: what, where, and what would settle it.

Legend: **[Unclear]** a reading of the machine code that may be wrong · **[Simplified]** ported in a
simpler form · **[Missing]** not ported yet · **[Differs]** deliberately not like the original ·
**[Check]** needs a look at the real game (screenshot / recording).

## Game engine and season

- **[Differs] Shooting fouls are calibrated** (`GameEngine.shootingFoulScale = 1.75` on the inside /
  mid-range shooting-foul rolls, `shotMakeScale = 0.94` on field-goal makes so scoring stays at the
  original's recorded 136 a game): the decoded rates gave ~12 FTA and 13 fouls a team (college ~19 / 17;
  the recorded ARI starters alone had 26 FTA); now ~19 FTA, 16 fouls, 71 points, FG% 43. Team scores
  under 50 are ~20% rarer; the rest of the low tail is cold shooting, as in the original. A missed
  and-one free throw was also counted as three attempts in the box score (lift bug, fixed).
- **[Check] Starters' rebounds / free throws may run low** (see the calibration above). The recorded ARI–UTU game (70–65) had ARI's
  starters at 38 rebounds and 26 FTA, each inside only ~1% of simulated games
  (`app/test/calibration_test.dart` prints a warning). More Team Stats screenshots from the original
  would show whether it's a real difference. Data file: `app/test/calibration/original_games.json`.
- **[Differs] Conference titles and Final Fours are counted once.** The original incremented in memory
  and then wrote `count + 1` to the database, so after a reload each counted twice.
- **[Differs] Random stream after loading a save** is re-seeded from (league seed, season, week), so a
  reloaded game plays on reproducibly but not as it would have without saving.

- **[Differs] National tournament field is 68 with a First Four** (`app/lib/league/selection.dart`):
  every conference champion plus the best-ranked rest; the four lowest at-large teams and the four
  lowest automatic bids play the First Four at selection (filed in week 35) for the last four bracket
  slots. The original took the top 64 and swapped champions in (fine with 16 conferences, but ~31 left
  the at-large cut in the 40s). Projected seeds use the same rules with today's conference leaders and
  show "11 (First Four)", "First Four Out" or "Out" (the original projected anyone in the top 64).
  A user in the First Four has that game simulated (it is played at selection, not live).

## News (Enhanced News / AI stories)

- **[Unclear] Small factual slips can pass the checker**, e.g. two upsets described as both in the
  opening round when one was in round 2. The code-written stats under the story are always exact.
- **[Simplified] Checker heuristics** (near-miss names, title-game tone, sentence limits) can reject a
  correct story now and then; it falls back to the template.

## Offseason (`app/lib/league/offseason.dart`)

- **[Unclear] Conference bonus = 2 upgrade points** (`coachUpgradeRatingBreakdown`): read from a
  bool shifted into a Smi; could be 1.
- **[Unclear] coachUpdate compares the offense-rating rank with the defense-rating rank** for the
  "off" change (and points scored with points allowed for "def"). Confirmed from the sort closure order,
  so it is what the game did, but it looks like an original bug. Kept as is.
- **[Simplified] Draft pool sizes** limit/2, /4, /6, /12 are rounded with Dart `round()`; the original's
  inlined min/round sequence was not fully traced.
- **[Unclear] Draft roll**: ported as `rand(100) < probability` with at most 60 picks; the lifted
  control flow was garbled.
- **[Simplified] NBA draft order** uses `shuffleListSemi` in place of `shuffleNBA` (a light shuffle of
  teams by ranking).
- **[Simplified] Training (Player Progress)**: ported (points = progressFactors, +1 per point, leftovers
  auto-assigned by upgradeDistribution). The original's tutorial text wasn't recovered; ours is new.
  In-season XP (`Player.xp`, earned in postgame) is still not ported — it isn't needed for training,
  which uses progressFactors, but other screens may show it.
- **[Simplified] Former players** (graduated / drafted, still in archived box scores) are kept in the
  save indefinitely; saves grow by roughly a class of seniors per season.

## Recruiting (`app/lib/league/recruiting.dart`, `app/lib/create/recruit_create.dart`)

- **[Differs] Recruiting points are calibrated** (`Recruiting.pointsScale = 0.35` divides the points
  denominator): the decoded formula below gave a median 2% share for a full budget, against the
  original's 72% for 2/3 of a budget (screenshot) and the user's experience of 99%+. 0.35 reproduces the
  screenshot (median 74%); a whole budget on one recruit lands him ~5 times in 6. If the real cause is
  found (an input that is too small), remove the scale.
- **[Check] Recruiting is interest-driven in the decoded code, but the user remembers it as spend-heavy.**
  Verified against the disassembly (2026-12-04): recruitTargetRating
  `((total/(phase·225+60))^6·rank^5·100000 + interest^6·rank^2·10000)·userBoost`, squared, over the
  deflators (constants 225, 60, 100000.0, 10000.0, 80.0, exponents 5 / 2 / 3, recruitWeight 8 never
  reassigned); interest = (RI + 1.5·SI)/30 with recruitInterestInSchool (weights 2 / 4 / 3 / 1 / 0.5 /
  0.5 / 4 / 2, ×2/3) and schoolInterestInRecruit (3 + 3 / 5 / 2 / 2, ×2/3) matching; the commit is a
  weighted draw over those ratings; points are added once a week (LoadingRecruitingAdvance). The user's
  budget is schoolRecruitingBudget × (1 + ((95 − prestige)/80)³), capped at 225 — this boost was missing
  and is now ported. With budgets of ~50-100 (the original's own screenshot: 51 at prestige 37) the points
  term stays far below the interest term (~0.5), so a full-budget recruit who likes another school more
  usually goes there. Points only dominate near 225/week. Unresolved: either a misread not yet found, or
  the memory is of low-prestige seasons (bigger boost) / recruits who already liked the user.
- **[Differs] NIL (not in the original, `app/lib/league/nil.dart`)**: every school has a dollar fund
  refilled at the start of recruiting: a collective ($100K + $6M × (prestige/100)³, ±20%/+40% with
  wins, +5% a tournament round), home gates ($10K + $120K × (prestige/100)² a home game), buy-game
  guarantees, and a quarter of what was left. Offers are paid only on commit; one at market value
  (~$1.2M for #1, ~$500K at #50) multiplies the school's decision weight by 2.2 (up to 3.4 at 2× value)
  before it is squared. Computer schools offer by target score (1.5× their fund in total, 1.5× value
  each). The low-prestige user's two catch-up boosts are halved (`underdogBoost = 0.5`).
- **[Differs] Retention and transfers (not in the original, `app/lib/league/transfers.dart`)**: after
  the draft the funds are refilled and every returning scholarship player gets a transfer risk: 48 + 22
  behind the top two at his position (+10 behind the top three) + 12 with no NIL deal + up to 12 for
  how far his deal is below his value, − loyalty (±10), − wins (±8), − 8 for a senior-to-be; paid his
  ask, the NIL terms go and the rest is ×0.6 (2-90%). Calibrated to Division I (~2,000 entrants a year,
  5-6 a team): ~5.4 a team the first year, ~4 later as deals accumulate; ~75% sign elsewhere, mostly at a
  bigger program. The user sees everyone at 25%+ (or asking for NIL) on the Retention screen; computer
  schools pay asks with up to 40% of their fund. Leavers join the recruiting class as transfers (TR),
  ranked in by composite and recruited like anyone (never by the school they left); a commit moves the
  player himself; on signing day an unsigned one goes home, or leaves the game if home is full.
  The user is told about every leaver: a summary dialog when Recruiting opens (`transferSummaryPending`,
  saved, so an app closed before it showed still shows it once) and a Notification for each one entering
  the portal and again for where he lands (another school, back home, or out of the game).
- **[Differs] Buy games (not in the original)**: a non-conference home game of a prestige 60+ program
  against a school 20+ prestige lower; the host pays $30K + $1.5K per prestige point of difference, settled in the next NIL
  fund. Programs of prestige 60+ seek one a third of their non-conference weeks; Custom Schedule lets
  the user pick each week's venue (the original alternated it).
 (Done → coachRecruitingUpdate → signWalkOns), not in
  the last recruiting week as in the original, so they never show during recruiting or the review.
- **[Differs] Final-week fallback** (an unrecruited prospect goes to a school short at his position) now
  skips schools with no scholarship left; before, 1-19 schools a season ended at 14 scholarships.
  Walk-ons no longer count toward the 13.

- **[Simplified] Recruiting class rating** (`schoolRecruitingClassRating`) is approximated as the sum
  of the commits' composites. The original: two folds (one on `(max(0, 300 − rank) / 2000)³`, one on
  composites), then `round(sqrt(bind(sqrt(sqrt((a × 20 + b) × 200)) × 40, 0, 100) / 100) × 100, 3)`;
  the fold bodies weren't fully decoded. Affects the Schools tab and coachRecruitingUpdate.
- **[Unclear] Recruit → player nudge** per attribute: `rand(2) + rand(2) − 1` used; the constant may
  be a real −2 (then the nudge is −2..0).
- **[Fixed] Recruit interest in a non-pipeline, out-of-state school** is 0.0 (`eor v0` in
  recruitInterestInSchool; schoolInterestInRecruit does use 0.5). The backup's minutes in
  recruitInterestInSchool are 20 − starter (40 − starter in schoolInterestInRecruit).
- **[Verified] Weekly decision chance** is 1 in 3: the `4` is untagged (`asr #1`) to 2 before
  `rand(3) ≥ 2`.
- **[Unclear] Rank term in recruit interest** doubled once (`× 2`); the lifted code doubled it twice.
- **[Unclear] Which trait gets `quant(25, 25)`** (the others get `quant(50, 50)`): durability assumed.
- **[Unclear] High-school stat scaling**: `round(x × 10) / 10` assumed for ppg / rpg / apg / spg / bpg.
- **[Unclear] Named-argument mapping in schoolInterestInRecruit** (need adds, recruits-at-position
  divides) inferred from stack slots; the call sites in buildSchoolTargetsv2 pass maps that were
  garbled in the lift.
- **[Unclear] schoolPositionNeed oddities**: an empty position returns 0 need, and with one player the
  backup term is `target − (2 × overall − 10)`. Both read from the machine code; they look like
  original quirks.
- **[Unclear] Missing-starter default in target scoring**: 65 used (the lifted 130 is probably a Smi).
- **[Unclear] coachRecruitingUpdate top-5 bonus**: +3 used (lifted +6, likely a Smi).
- **[Simplified] Final-week fallback** (recruit with no suitors) weighs schools with
  `recruitPureInterest` instead of `mutualInterest(..., true)`.
- **[Simplified] recruitJersey** keeps the number, then the last digit, then n − 10 … like the
  original, but without the original's free-number table (`getRecruitJerseyNumbers`).
- **[Simplified] State distances** are great-circle distances from `stateLocations`; the original had
  a precomputed `stateDistances` table (not extracted).
- **[Done] Recruits on the News tab**: commit stories link to the new player (as the original's
  `link: nextID, linktype: Player`).
- **[Unclear] Recruit filter "Affordable"**: read as min prestige ≤ the user's prestige (closure not
  decoded). The original's filter dialog shows no "Interested" box, so it was removed.
- **[Unclear] Recruit page target button** (crosshair beside the slider): ported as "spend the whole
  budget on him / stop"; its real behaviour wasn't traced.
- **[Unclear] Schools tab on the Recruiting screen**: shown only in the review week (the original's
  tab bar showed four tabs during recruiting).
- **[Unclear] Schools tab %** on the recruit page: each school's share of the recruit's target ratings.

## Coaching carousel (`app/lib/league/carousel.dart`, `app/lib/ui/screens/carousel_screen.dart`)

- **[Unclear] NBA rating threshold 240**: `cmp #0xf0` against a rounded value; could be a Smi (120).
  At 240, about one coach a season leaves for the NBA in simulations.
- **[Unclear] coachFireRating's prestige term**: `(prestige − initialPrestige) × 20` used; the lifted
  code multiplied by initialPrestige (garbled).
- **[Unclear] coachHireRating constants**: the 200 in the win% term, the program × 0.2 × (fired ? 1 : 2)
  factor and the age / momentum weights are read from the lift; several could be Smis.
- **[Unclear] coachStagnation**: "every season of the tenure had fewer wins than bind(years at the
  school, 0, 20)". That is what the closure compares, but it looks odd (maybe meant 20 wins).
- **[Simplified] Who takes an open job**: the advance loop's gate (program step-up ≥ 10 for coaches
  with 3+ years, fired coaches always) is followed, but the original also rolled a random check
  (`rand(20)`, against win %) that wasn't decoded; the port takes the top candidate by
  `biasHireRating` every time.
- **[Simplified] The user's job chances** (`_applyProbability`): the shape follows the original
  (rank among candidates → (10 − rank)⁴ / 100, prestige adjustments, home-state bonus, normalised so
  the best job reads 100), but individual steps were partly garbled; the home-state bonus is left out.
- **[Differs] A fired user who is turned down everywhere** is handed the lowest open job. The
  original appears to leave the coach unemployed (and then offers a new coach in the same universe);
  that path isn't ported.
- **[Unclear] "Former star returning as head coach"**: a random Hall of Famer of that school (the
  original's query, `getSchoolHallOfFame`, wasn't read); age = seasons since his first + 18.
- **[Simplified] New coaches** use `createCoachInit` (the original's `createCoach` for carousel hires
  wasn't read separately).
- **[Done] Carousel Sort By** (Program Rating / Prestige / Interest).

## Awards (`app/lib/league/awards.dart`, `app/lib/ui/screens/awards_screen.dart`)

- **[Unclear] National vs conference divisor in awardRating / coachAwardRating**: read as 14 / 4 and
  20 / 6 (from `(!conference & 10) + 4` and `& 14) + 6`); the constants could be Smis (7 / 2, 10 / 3)
  or the branches swapped.
- **[Unclear] Offensive / Defensive rating multipliers**: the lift computes the program factor
  `1 + (program − 55) × 0.01 / 100` (almost 1) and calls winPercentage without visibly using it; the
  port multiplies by `(win% / k + 0.9)` like the overall rating. Overall rating uses the ranking term
  `(256 − national rank) / 256 / k + 0.9` and the result of the program factor; the lift showed only one
  of them being returned.
- **[Unclear] Games divisor**: `ssng < 1 → 2` in the lift (a tagged 1?); the port uses max(games, 1).
- **[Simplified] biasAward** (`overall-like field / 140` bonus when the global `biasAward` is on) is
  left out: the field (f11) and the flag's default weren't identified.
- **[Unclear] New Coach of the Year**: first-year coaches, else second, else third (the closures test
  schoolExperience 3 and 2; the order and the first test weren't certain). Only the user's "You were
  named National New Coach of the Year." note is produced (no league story was found for it).
- **[Unclear] All-Freshman team**: top five freshmen by the overall rating (`sublist(0, 5)`), not by
  position.
- **[Done] `watch` in getAwards** is not a watch list: it is the user's notification queue ("You were
  named…", "… was named to the All-… team"), ported as the user's award news. Player award labels show
  on the player page's Overview.

## Legacy, Hall of Fame, records (`app/lib/league/legacy.dart`, `history_screen.dart`)

- **[Unclear] legacyRating's season multiplier** `ssn × f11`: f11 read as gradeid (seasons played);
  the field index wasn't confirmed.
- **[Unclear] Career wins** (`getPlayersCareerRecord`): counted from archived games the player played
  minutes in; the original's SQL wasn't read.
- **[Unclear] Hall of Fame entry**: every player with games is rated each offseason and enters (or
  is updated) once national ≥ 11000 or school ≥ 100, as the lift reads; about 10 a season in
  simulations, mostly through the school legacy.
- **[Simplified] Records tab layout**: Game / Season / Career player records, Program Records (wins,
  losses, win %) and Program Achievements. The original also showed per-row school records
  ('syw', 'swp', 'sta' … columns) whose exact meaning wasn't decoded.

## Screens added for parity (Statistics, pages, preview, schedule, editors)

- **[Unclear] matchupPrediction** (`app/lib/league/prediction.dart`): the shape (blend of scoring and
  offense rating by games played, coaches' off − def, seed gap / 10, 4 or 2, momentum, 1000 noisy games)
  follows the lift; the noise per game (rand(10) − rand(10) per side), the +3 home-court in the regular
  season and the divisors after week 37 are guesses. Uses its own RNG so the season stream is untouched.
- **[Simplified] Coach / school prestige charts** are small line charts (no axes) instead of the
  original's Sparkline / LineChart; the weekly ranking chart needs `weeklyRanks`, tracked from now on.
- **[Differs] Custom Schedule** covers the 14 non-conference weeks; the original also let a school
  without a national rival pick week 15 (rivalry week). Its tutorial text is new: the original reused
  Coach Progress' text.
- **[Simplified] Custom universes**: rivals come from `ic_rival:` / `ooc_rival:` fields, otherwise
  schools are paired in order within the conference and have no national rival. The original's
  template link (uploadedit.com) is replaced by a description. The bundled schools TXT and the
  hard-coded schoolsList differ in two rows in the original itself (Brooklyn Blackbirds / Sharks,
  Fort Wayne / Brookside).
- **EditPlayer** is the original's dialog (name fields, suffix dropdown, Position dropdown, avatar,
  Skin / Hair Color / Hair Style / Beard / Jersey Number sliders, Cancel / Save); the jersey slider runs
  over 0-55 less teammates' numbers (Cache.getJerseyNumbers).
- **[Differs] Auto-Sort Lineup.** In the original a position change kept the player's old lineup slot
  until the offseason resetLineup. The Roster tab (user's school) now shows "Lineup out of order" with an
  Auto-Sort button (resetLineup now) whenever a player is out of his position's slot or a position's
  depth is out of overall order (`lineupNeedsSort`). Depth 4+ (a position group grown by position
  changes) lists with the Bench Warmers.
- **[Unclear] User retirement**: the new coach starts unemployed in the carousel with the
  unemployed chance formula; he may apply to his old school. What the original did between NewCoach
  and the carousel (routes.coachProgress(false)) wasn't fully traced.
- **[Simplified] Splash**: the community link opens r/CampusDynasty in the browser (url_launcher).

## Matched to the original from screenshots (2026-12-04)

Home (plain blue, no artwork or community link), Game Options (Help / Custom / Download buttons),
Upgrade Coach (title, centred cards; the Season Review section was dropped), Available Jobs (sort bar,
chance rings, descending order), Recruiting (Scholarships / Prestige / Budget band, rows with stars and
"POS / height / weight", "rank (position rank)", filter icon, quick-view sheet), the filter dialog and the
Recruit page header, Overview and Schools cards. Offseason FABs use the navy secondary colour.

## Platform and app

- **[Check] Android**: the debug APK builds (`app/build/app/outputs/flutter-apk/app-debug.apk`) but hasn't
  been run on a device or emulator. With the Nix Flutter SDK the build only works without the
  `integration_test` dev dependency (the Nix SDK has no `packages/integration_test/android`), and it
  needs a JDK (none is installed; JDK 17 was used from `nix shell nixpkgs#jdk17`). Enhanced News is
  iOS-only (Apple Foundation Models); on Android the template stories are used.

- **[Differs] Rivalry pressure (not in the original)**: a coach's record against his school's
  conference arch rival and national rival over his tenure moves his fire rating 25 a net game (±250),
  and 3+ years in, winning 25% or less of 6+ rivalry games puts him on the hot seat unless the season
  had 25+ wins (the user gets a news line). Firing itself still needs the original's bad season.

- **[Differs] Season archive (not in the original, which kept one SQLite database)**: when a season ends
  (newSeason) its games, its news and the players who left after it go to their own file,
  `saves/<id>.archive/season-<n>.json.gz`, written once by the next save, plus `results-<n>.bin` (every
  game's schools, week and score, 12 bytes a game) that stays loaded for head-to-head, rivalry and
  previous-meeting records. Award winners who left keep a small card (name, look, school) for the award
  lists; their full player and history are read back when opened, as is any archived box score. The main
  save then holds one season of games, so save, load and memory stay flat however long the dynasty runs
  (a 27-season save: 29 MB -> 4 MB, save 3.3 s -> 0.5 s, load 2.5 s -> 0.4 s). Format 1 saves are
  converted on load; the first save keeps the old file as `<id>.v1-backup.save.gz`. Archived box scores of
  other schools' games keep the score and team totals only (as format 1 did), now without rosters. The
  players' career win-loss tally is saved as counted (format 1 rebuilt it on every load from box scores
  that no longer had other schools' old player lines).
- **[Differs] Player ids are never reused**: the next id was the highest on a roster + 1, so a signed
  recruit or walk-on could take the id of a player who had just left (two duplicates on rosters in the
  first season), mixing their history, career record and box scores. The league now keeps the last id
  handed out. Collisions already in an older save stay.
- **[Differs] National ranking = preseason poll, then NET (not in the original)**: the original ranked
  all season by schoolRating, which counted the head coach's offense/defense ratings at full weight every
  week (a 20-10 team with a 93/92 coach sat #5; a 29-1 team with a 61/43 coach #28, and a 30-3 Big 12
  team missed the tournament at #50). Now weeks 1-5 use schoolRating without the coach (roster, program
  and early results), and from week 6 the ranking is the NET (league/net.dart), results only: half
  adjusted net efficiency (points per 100 possessions, corrected for opponent and home court, iterated),
  half a team value index (a win is worth the opponent's strength, raised away and lowered at home; a
  loss costs the rest). It keeps updating through both tournaments (the original froze it and gave
  tournament teams a final-week bonus). Selection, seeding, the quadrants, prestige, job security,
  recruiting and awards all read it.
- **[Differs] First Four as its own round**: selection no longer plays it. At the start of week 35 the
  four play-in games are a round of their own (Play / Sim for the user's, Sim First Four otherwise, a
  First Four tab that opens first in the bracket, "A / B" in the waiting First Round slots); then the
  First Round. Both schools of a pair carry the slot's seed ("16 (First Four)" until played). Season
  history says "First Four" for a play-in loss, and a First Four win counts in the tournament record.

## Conference realignment (`app/lib/league/realignment.dart`)

- **[Differs] Conference realignment (not in the original).** At the end of a season (week 41) a
  program with 2+ tournament bids and a top-15% average national rank over the last 3 seasons can move
  up to the strongest conference at least 5 prestige above its own whose prestige it matches; that
  conference's weakest member (bottom quarter of the standings, no bid in 3 seasons, never the user's
  school) takes its place, so conference sizes and the 16-school schedule are unchanged. At most one
  wave every 5 seasons, none before season 4, a 50% chance when candidates exist, at most 2 swaps
  (each conference in one). Moves are announced (news + Notifications) and take effect after one
  lame-duck season; the two schools trade conference arch rivals (each school's old arch rival becomes
  its national rival, so the regional rivalry is still played in rivalry week), and a swap that would put national
  rivals in one conference is skipped. Conference prestige and bounds stay with the conference.
  When a wave picks the user's school it is not moved: a Conference Invitation page (after Updating
  Records, before the Season Review) lists every conference that would take it (5+ prestige up, at its
  level, not in this wave's other swaps), strongest first, each with its members, the school that would
  swap out and the new arch rival. The user joins one (announced like any move) or stays; staying counts
  as the wave for the 5-season cooldown, and an unanswered invitation lapses at the next season's end.
  `scripts/realignment_report.py` prints a save's moves, next wave and the user's standing. A 30-season probe
  (`test_tools/realignment_probe_test.dart`) had waves in years 5, 13, 20 and 26, 8 schools moved.
  History stays attributed: `conferenceIn(school, season)` undoes later moves (conference page History).

- **[Differs] Postseason rivalry games weigh more on the coach** (`rivalryWeight` in carousel.dart):
  regular season 1, conference tournament 3, National Tournament (First Four included) 4, in the
  rivalry pressure on the fire rating (25 a weighted net game, now capped at ±300) and in the
  "losing the rivalry" hot-seat rule. The shown rivalry record stays unweighted. Job Security names a
  postseason elimination by a rival, and the hot-seat news cites it first.

## National rivals (`app/lib/create/rivals.dart`)

- **[Differs] Custom universes get national rivals.** The original left a custom school without one
  unless the file named `ooc_rival:`. Now, after the named ones, nearby schools in different
  conferences are paired (cost: 1 per 100 miles + 1 per 4 prestige apart, max 450 miles) until ~40%
  of schools have one, as in the built-in universe (104 of 256; 65% same-state pairs, ours ~76%).
  Custom saves made before this, with no national rivals at all, get them at the next new season.
- **[Differs] Edit School has a National Rival picker** (other conferences, nearest first; the old
  partners are left without one). It shows in rivalry week from the next season's schedule.

## Rivalry heat (`app/lib/league/rivalry_heat.dart`)

- **[Differs] National rivals change in play.** Out-of-conference pairs build heat from National
  Tournament meetings (3 + 0.5 a round, +0.75 if close), close (5 or fewer) or upset (15+ prestige)
  non-conference games, the national rivals' rivalry-week game (+1), coaches leaving one school for
  another (+3, the user too), arch rivals split by realignment (+6) and 4-5 star recruits won over an
  out-of-conference runner-up (+0.5); x1.5 same state, x1.25 within 300 miles, x0.75 over 700; heat
  cools x0.75 a season; current national rivals keep at least 4.5. At week 41 the hottest pair with
  5.5+ becomes national rivals (one a season) if it beats each school's current rivalry by 1.5x + 1;
  the old partners are left without one. Conference arch rivals never change this way.
  30-season probes: 4-6 new national rivalries, classic in-state pairs held.
- The user gets a Notification when a rivalry of his school passes 3 (brewing), 5 (heating up) or
  8 (red hot), right after the game / move / signing that did it, once per level until it cools 2
  below; his current national rival only at red hot.
- Older saves rebuild heat once from all past results (archive included) and each coach's last move,
  cooled by age; it matches live play (test/rivalry_heat_test.dart).
- **[Differs] Rivalries page** (drawer, after History; `ui/screens/rivalries_screen.dart`). The
  user's tab: arch rival (fixed) and national rival with its heat, then every out-of-conference school
  with 1+ heat (level, series, distance, who it is already paired with) and a bar towards the heat
  it needs to form (`formsAt`: 5.5, or 1.5x + 1 of either school's current rivalry). Nation tab: the
  25 hottest unpaired pairs, the latest formed rivalries (from news), every national rivalry by heat.
  A ? dialog lists what builds heat.
- **[Differs] Logging for bug reports** (`util/app_log.dart`, `league/sanity.dart`). Besides errors,
  memory steps and unclean-exit detection, the log has GAME lines for what happened to the user (retention
  results, each transfer and where he went), the screens opened and closed (`AppLogNavigatorObserver`),
  and consistency checks run after every league change (user week, coach/school, duplicate or misfiled
  players, 13+ scholarships, transfer recruits without a portal player, notification indices) logged as
  WARN once per new issue. Settings > Logs copies a bug report: version, device, the open game, counts,
  then the last 400 entries; "Problems only" shows errors and warnings.

## Non-conference schedule, mid-season tournaments, transfer stars (2026-12-08)

- **[Differs] Program types set the non-conference schedule** (`app/lib/create/program_type.dart`,
  `schedule_create.dart`). The original balanced home and away for everyone. Now the six strongest
  conferences are power conferences (top 2% of programs nationally = blue bloods, prestige 75+ elite),
  other conferences of prestige 45+ are mid-major (prestige 62+ elite), the rest low-major, and a 14-game
  non-conference schedule aims at: blue blood 8 home / 1 away / 5 neutral, elite power 8/2/4, power 9/2/3,
  elite mid-major 6/4/4, mid-major 5/6/3, low-major 4/8/2 (measured: within ~1 game,
  `test/schedule_hosting_test.dart`). Hosts are picked by each school's home share; conference venues
  balance on conference games only; rivalry-week games trade home and away. Neutral "showcase" games
  (weeks 8-14) top up the neutral count beyond the tournament's three (at most two).
- **[Differs] Mid-season tournaments** (`app/lib/league/midseason.dart`, `ui/screens/midseason_screen.dart`):
  ~80% of schools play an 8-team bracket on neutral courts in weeks 5-7 (winners play winners, losers
  play losers: three games each, places 1-8), named events (invented; the best event keeps the first
  name every year), tiered Elite / Major / Mid-Major / Showcase by prestige, no conference mates in a
  field. Rounds 2-3 join the schedule as results come in (Schedule tab: "Opponent TBD"). Neutral games
  get no home court in the engine and the prediction, count as neutral for NET and the quads, and are
  never buy games. Champions of elite and major events and the user's finish are news (the user's a
  Notification). Drawer: Mid-Season Tournaments (all events by tier, tap for the bracket).
- **Custom Schedule picks the tournament**: next season's events are planned when the screen opens; the
  user's school can take one of up to four invitations (its own, plus events a tier either side whose
  field it fits: it trades places with the member closest in prestige, no conference mates). Each week's
  venue is Home / Away / Neutral, defaulting to the program type's line above.
- **[Differs] Transfers have their own star scale** (`RecruitFactory.rateTransfers`): within each year's
  portal, top 0.5% 5★, top 6% 4★, top 40% 3★, the rest 2★ (on the high-school scale college players read
  0-5★ almost at random: 261 0★ and 46 5★ of ~1,400). Saved per recruit; older saves are rated on load.
- The Roster tab's Auto-Sort Lineup sits in the Starters header (always available), the warning banner
  only when the lineup is out of order.

## Upgrade points and sim options (2026-12-08)

- **[Differs] Program investments** (`app/lib/league/investments.dart`, Upgrade Coach screen > Program):
  upgrade points also buy Facilities (4 pts: +1 prestige now, up to the conference's upper bound, max 2),
  Booster Drive (1 pt: +$100K in the NIL fund granted at retention, max 10; shown in the NIL breakdown),
  Development Camp (2 pts: +1 training point per returning player, max 3) and Recruiting Staff (2 pts:
  +5% recruiting budget and cap, max 4). Refundable until Continue; cleared when the season starts. The
  original only had the four coach ratings, so a maxed coach's points went unused. The "unused points"
  warning now shows only when something is still affordable.
- **[Differs] The user's ratings decline with age**: past 70 each rating drops 1 a year at 71-73, 2 at
  74-76, 3 at 77-79... (never below 40), applied as the coach ages (Updating Records) and noted on the
  Upgrade Coach screen. Computer coaches already lose (age - 70) a year in coachUpdate.
- **Sim Game ▾ stops**: Sim to <the user's mid-season tournament> (before week 5), Sim Mid-Season
  Tournament (weeks 5-7), Sim to Conference Play (before the first conference game), then Sim Regular
  Season / Sim Season. Each appears only when it applies.
- The user's own job change no longer posts "A rivalry is brewing with <the new school>" (the coach-move
  heat between the two schools still counts).

## Player editing, recruit filter, coach followers (2026-12-08)

- **[Differs] Edit Player only on the user's own players** (`player_page.dart`): the pencil is hidden on
  every other school's player pages.
- **Recruit filter layout**: every dropdown and checkbox sits in one fixed right-hand column (the label is
  `Expanded`; `Flexible` + `Spacer` left short labels' rows short, so the State dropdown sat 8 px left).
- **[Differs] Players follow the coach** (`transfers.dart` `followChance` / `_rollFollowers`): when the
  user is hired away (not fired), `acceptOffer` keeps `userFormerSchoolId`; at the next retention each
  scholarship player there rolls 10% + a third of the prestige gained + 5 for a starter − 5 for a
  senior-to-be (3..30%, about 1-2 a move). Followers enter the portal, are a Notification, and
  `coachFollowers` (saved) gives them +4 interest in the user's school (`recruitInterestInSchool`) and
  ignores their prestige threshold for it (targets, Affordable filter). They are not added to the
  user's board: he still recruits them. Their recruit page reads "Following You" instead of "Transfer From".
  The Commits tab lists them under "Wants to Follow" (after Lost, before Transferred Out) until they
  sign with the user.

## Interface cleanup and bug reports (2026-12-08)

- **[Differs] One interface style**: the Modern style (`ModernStyle`, `UiMode`, the Original/Modern toggles
  on the home screen and in Settings, the `uiMode` preference) is gone; the app is the original look only.
- **[Differs] No About link** on the home screen (`AboutScreen` is still in the dev gallery).
- **[Differs] Submit a Bug Report** (`ui/screens/bug_report_screen.dart`, `util/bug_report.dart`) replaces
  Settings > Logs and the home screen's 🐞: the player writes what happened, Send posts it to a Discord
  webhook (a message plus `bug-report.txt` = `AppLog.bugReport()`). The webhook comes from
  `--dart-define=BUG_WEBHOOK=...` at build time (not in git); without one, or when sending fails, the report
  is copied to the clipboard. The log file is still in Files (Campus Dynasty > logs).

## Game Preview betting line (2026-12-08)

- **[Differs] Betting Line card** replaces Score Prediction (`BettingLine` in `league/prediction.dart`):
  sportsbook rows (away on top, "@ HOME" under it) with spread and total to the half point at -110, and
  moneylines from the win chance plus a 4.5% book margin (to 5; to 50 past 1000; -10000..+5000); the
  projected score is a line under it.
- **[Differs] Win chance from the spread**: `winChance(margin)` = normal CDF at margin / 9.3 (`marginSd`,
  fitted with `test_tools/line_calibration_probe_test.dart`). The original counted wins over 1000 noisy
  games, which was overconfident (its 90-97% favourites won 83%); now every band matches the engine
  (80-90% → 85%, 90-97% → 93%). The Win Prediction ring shows this chance.

## NIT (2026-12-08, `app/lib/league/nit.dart`)

- **[Differs] The NIT**: picked at selection (week 34, after the National Tournament's field), 32 schools
  outside it - the two best by NET of each of the five most prestigious conferences, then the best of the
  rest by NET (the real NIT's rules since 2025). Four brackets seeded 1-8 by an S-curve, named after their
  1 seeds; round 1 is 1-8, 4-5, 2-7, 3-6. Played weeks 35-39 alongside the National Tournament; the better
  seed hosts through the quarterfinals (real home court: `isNeutralSite` / engine `homeCourt` now apply in
  the postseason only to these games), semifinals and championship are neutral. Universes under 200
  schools (Lite) play 16 schools in four rounds.
- The user's school is told by a Notification and can decline on the NIT screen until its first game (the
  next school by NET takes the seed). NIT screen in the drawer; dashboard/schedule label "NIT First Round"
  etc. with NIT seeds; a separate NIT section on the schedule.
- NIT games are kept apart from the National Tournament everywhere: `tournamentRound` (history, prestige,
  coach tournament record), the carousel's "in the tournament" protection, rivalry weights (an NIT loss to a
  rival weighs like a conference tournament one; heat like a first-round meeting), First Four detection
  (Lite), job-security wording ("knocked out of the NIT"). History rows gain `nit` (1-5 round, 6 champion;
  "NIT Champions"); archived results flag NIT games (bit 14; overtimes now 6 bits).

## Menu (2026-12-08)

- **[Differs] Grouped menu**: Your Program (School, Strategy, Rivalries), League (Rankings, Statistics,
  Tournaments, Awards, History), Settings. Dashboard and News are only in the bottom bar. The tournaments
  (Mid-Season, Conference, National, NIT) are one **Tournaments** page (`tournaments_screen.dart`) with the
  user's status in each ("4 seed · Second Round", "Out in the Quarterfinal", "Projected: 5 seed", "No bid");
  ones not set yet are greyed. Awards is always in the menu (empty note before the first awards).
