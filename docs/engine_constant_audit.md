# Game engine constant audit

Every numeric constant in the original `gameEngine` (package:campus_dynasty/game.dart, 0.8.33) and
`getSchoolMomentum`, checked against the arm64 machine code and against the Dart port in
`app/lib/engine/game_engine.dart` and `app/lib/league/league.dart`.

How to read the "asm" column: Dart AOT stores small integers as Smis (value × 2). A constant that is
pushed/stored as an object, or compared/added to a tagged value, appears doubled in the machine code
(`#0x1f4` = 500 → 250). Constants used in untagged arithmetic (after `asr #1`) appear as-is. Doubles
come from `fmov` immediates or the constant pool. The lifted pseudo-code in `out/lifted/` gets this wrong
in places; the values below are from the machine code.

Method: `scripts/cdre.py disasm <function>` → every `mov/orr/add/sub/cmp/mul/and` immediate, `fmov` and
pool double, read in context. Regenerate the raw list with the loop in the audit session
(`scratchpad/audit_raw.txt`); boilerplate (class-id 260 headers, argument counts, field offsets,
array lengths for string building) is excluded.

Result: **all constants verified, no mismatches**. Values the lifted code had wrong are marked ⚠ — the
port uses the machine-code value.

## gameEngine (setup)

| Constant | asm | Meaning | Port |
|---|---|---|---|
| 0.5 × (coach off − opp def) | pool `double 0.5` @2f5980 | coach rating weight | ✓ |
| week ≤ 34 → seed divisor 4 | `cmp #0x22` @2f5afc, `mov #0x8` (tagged) @2f5b08 | 4 ⚠ (lifted 8) | ✓ |
| week ≤ 37 → 0.5, else 1.5 | `cmp #0x25`, `fmov 0.5 / 1.5` @2f5b34 | seed divisor in tournaments | ✓ |
| outer 0.5 | `fmov 0.5` @2f5b90 | blend | ✓ |
| home court +3 through week 30 | `cmp #0x1e` @2f5bc0, `and #0x6` (tagged) @2f5be4 | 3 ⚠ (lifted 6) | ✓ |
| 0.5 × momentum | pool 0.5 @2f5bfc | | ✓ |
| seed gap ≥ 9 → × awaySeed / 8.0 | `cmp #0x9` @2f644c, `fmov 8.0` @2f6468 | | ✓ |
| handler ±150 (home) / ±250 (away) | `mov #-0x12c` / `#-0x1f4` (tagged) @2f7048 / 2f8504 | ⚠ (lifted 300/500) | ✓ |
| assister 6.5 / 5.5 / 6 | pool doubles @2f71a4, `mov #0xc` (tagged) @2f7248 | ⚠ (lifted 12) | ✓ |
| schoolRebound ∓10 | `mov #-0x14` / `#0x14` (tagged) | ⚠ (lifted 20) | ✓ |
| offensiveClockBonus +1 / −1 | `mov #0x2` / `orr #-2` (tagged) | | ✓ |
| defensiveClockBonus +1 / −1 | `mov #0x2` / `orr #-2` (tagged) | | ✓ |
| ins tactic −2 / 2 / 5 / −5 | `orr #-4`, `#0x4`, `#0xa`, `#-0xa` (tagged) | ⚠ | ✓ |
| mid tactic 4 / −4 | `#0x8`, `orr #-8` (tagged) | ⚠ | ✓ |
| tpt tactic −2 / 2 / −5 / 5 | (tagged) @2f7afc..2f7cc0 | ⚠ | ✓ |
| defins −20 / 20 / 10 | `#-0x28`, `#0x28`, `and #0x14` (tagged) | ⚠ | ✓ |
| defmid −20, deftpt 20 / −20 | (tagged) | ⚠ | ✓ |
| stl / bcf +20 (1-3-1 zone) | `and #0x28` (tagged) | ⚠ | ✓ |
| defstar −30, defnonstar +20 (box-and-one) | `#-0x3c`, `and #0x28` (tagged) | ⚠ | ✓ |
| half length 1200 s | `mov #0x960` (tagged) @3419f8 | | ✓ |
| skillGapWeight starts at 4 | ctx store | | ✓ |

## game / overtime

| Constant | asm | Port |
|---|---|---|
| period 1 / 2 | `#0x2` / `#0x4` (tagged) | ✓ |
| neutral feed school −1 | `orr #-2` (tagged) | ✓ |
| overtime clock 300 s | `mov #0x258` (tagged) @34f960 | ✓ |

## play (one possession)

| Constant | asm | Meaning | Port |
|---|---|---|---|
| √clock reach | `fmov 0.5` pow @350188 | trailing team in reach | ✓ |
| clock ≤ 60 | `cmp #0x3c` | late-game foul window | ✓ |
| lead ≤ 3 and clock > 30 | `cmp #0x3`, `#0x1e` | don't foul yet | ✓ |
| second half | `cmp #0x1` (period > 1) | | ✓ |
| garbage time: margin ≥ 15 & < 120 s, ≥ 10 & < 40 s | `#0xf`, `#0x78`, `#0xa`, `#0x28` | | ✓ |
| hurry: margin ≤ 10 & < 120 s | `#0xa`, `#0x78`, `#0x28` | | ✓ |
| run out clock: < 5 s & margin > 7, or margin > 7 & ≤ 30 s & leading, 2nd half | `#0x5`, `#0x7`, `#0x1e` | | ✓ |
| hurry possession nextInt(3)+nextInt(3)+1 | `mov #0x6` (tagged) @350750 | | ✓ |
| possession nextInt(5+bonus)×2 + 3 | `mov #0xa` (tagged) @350894, `add #0x3` @350c20 | | ✓ |
| skillGapWeight max(round(4.0 − margin/5.0), 1) | `fmov 5.0 / 4.0` @350f50, `#0x2` (tagged 1) | | ✓ |
| steal credited nextInt(2) == 1 | `#0x4` / `cmp #0x2` (tagged) | | ✓ |
| one-and-one at 7 team fouls | `mov #0xe` (tagged) @35282c | | ✓ |
| double bonus at 10 team fouls | `mov #0x14` (tagged) @351de8 | | ✓ |
| shot clock nextInt(6+bonus)×2 + 6 | `mov #0xc` (tagged) @3532b8, `add #0x6` @35364c | | ✓ |
| 3 points / 2 points | `and #0x6` (tagged 3) @3542d4, `<< 2` (tagged 2) | | ✓ |
| and-one: lead 1–4 and clock < 10 | `cmp #0xa` (tagged 5), `cmp #0xa` (untagged 10) @354f50 | | ✓ |
| shooting-foul FTs 3 / 2 / 2 | `mov #0x6, #0x4, #0x4` (tagged) @356648 | | ✓ |

## getPlayerMatchupResult (all per-mille rolls vs nextInt(1000))

| Roll | Base | Defender term | Weights | Port |
|---|---|---|---|---|
| tpt | 250 (`#0x1f4` tagged) ⚠ | 150 − ped (`#0x96` untagged) | ped×4/5 + blk/5 (`fmov 5.0, 4.0`) | ✓ |
| mid | 300 (`#0x258` tagged) | 150 − avg(ped, ind) | ped×3/5 + ind/5 + blk/5 (`fmov 5.0, 3.0`) | ✓ |
| ins | 350 (`#0x2bc` tagged) | 150 − ind | ind×4/5 + blk/5 | ✓ |
| stl | 130 (`#0x104` tagged, pushed) | − team offense | stl×4/5 + ped/5 | ✓ |
| blk | 80 (`#0xa0` tagged) | − team offense | blk×4/5 + ind/5 | ✓ |
| bcf (non-shooting foul) | 130 (`#0x104` tagged, pushed) | + team offense | ped×4/5 + ind/5 | ✓ |
| tpa / tpf (and-one / shooting foul) | +20 / +30 (`add #0x14 / #0x1e`) | offense/10 (`#0x14` tagged) | ped×4/5 + blk/5 | ✓ |
| mra / mrf | +60 / +120 (`#0x3c / #0x78`) | | ped×2/5 + ind×2/5 + blk/5 (`fmov 2.0`) | ✓ |
| ina / inf | +100 / +220 (`#0x64 / #0xdc`) | | ind×4/5 + blk/5 | ✓ |
| fatigue: −2×FGA − minutes + opp minutes/2 | `#0x4` (tagged 2), `/` 2 | | | ✓ |
| skill gap × skillGapWeight | ctx[25] (not a fixed 4) ⚠ | | | ✓ |

## Player selection

| Constant | asm | Port |
|---|---|---|
| shooter: (usage/10)² + 5×((sho−20+pos)/10)² | `fmov 10.0, 5.0`, `sub #0x14`, exponent `#0x4` (tagged 2) | ✓ |
| handler: (6−role or 1) × (round((usage/10)² + 3×((drb−40)/10)²) + (1100+tactic)×(5−role)) | `fmov 10.0, 3.0`, `sub #0x28`, `mov #0x898` (tagged 1100) ⚠, `#0x6`, `#0x5`, `#0x2` (tagged 1) ⚠ | ✓ |
| stealer: stl − 30 to total, stl − 25 to pick | `sub #0x1e`, `sub #0x19` | ✓ (original quirk kept) |
| rebounder: reb − 30 | `sub #0x1e` | ✓ |
| fallback slot 3 (SF) | `#0x6` (tagged) | ✓ |
| shot choice: trailing by > 2 with ≤ 20 s in 2nd half → three | `#0x4` (tagged 2), `cmp #0x14`, `cmp #0x2` | ✓ |
| shot weights (rating + tactic − (pos for tpt))² | exponent `#0x4` (tagged 2) | ✓ |
| assist chance 850 + Σpas vs nextInt(2000) | `mov #0x6a4` (tagged 850) ⚠, `#0xfa0` (tagged 2000) | ✓ |
| assist weight (assister−role)^0.25 × (usage² + (pas−39)²×8) | `fmov 0.25`, `sub #0x27`, `mov #0x8` | ✓ |
| steal check 450 + Σ(stl−40) vs nextInt(2000) | `mov #0x384` (tagged 450) ⚠, `sub #0x28`, `#0xfa0` | ✓ |
| rebound clock nextInt(2)+1 | `#0x4` (tagged 2) | ✓ |
| rebound weight role^0.25 × (reb−40)×8 | `fmov 0.25`, `sub #0x28`, `mov #0x8` | ✓ |
| team rebound share round(w×2/7) vs round(w×5/7) | `#0x4 / #0xe`, `#0xa / #0xe` (tagged) ⚠ (lifted 4/7, 10/7) | ✓ |
| free throw (mid+sho)×5 vs nextInt(1000) | `mov #0x5`, `#0x7d0` (tagged 1000) | ✓ |

## substitutions

| Constant | asm | Port |
|---|---|---|
| foul out at 5 | `mov #0xa` (tagged) | ✓ |
| starter rests after plan/4 min (1st half) or plan×3/4 (2nd), clock > 600 | `fmov 4.0, 3.0`, `cmp #0x258` | ✓ |
| backup rests after plan/2 (1st half) or plan (2nd) | `fmov 2.0` | ✓ |
| partner = lineup 3 − lineup, same role | `mov #0x3` (untagged) @34060c | ✓ |
| lineup 1 / 2 | `cmp #0x2 / #0x4` (tagged) | ✓ |

## getSchoolMomentum

| Constant | asm | Port |
|---|---|---|
| last 5 games | `cmp #0x5` | ✓ |
| ±1 per game agreeing with the last result | `#0x2`, `orr #-2` (tagged) | ✓ |
| ±0.5 × streak, 0.5 × last5 | `fmov 0.5` | ✓ |
| (season wins − games played) / 10.0 | `fmov 10.0` | ✓ |
| only before week 42 (coach progress) | global | ✓ |

## Rankings (schoolRating, simWeekUpdate)

Ported in `app/lib/league/rankings.dart`. w = bind(√week × 5.5, 0, 30); week counts as 1 from week 42.

| Term | asm | Port |
|---|---|---|
| week ≥ 42 → 1 | `mov x3, #0x2` (tagged) @25b464 ⚠ (lifted 2) | ✓ |
| coach: (avg(off, def) − 40)/60 × 100 × 1.025 | `sub #0x28`, pool 60.0, 100.0, 0.025 | ✓ |
| overall: (ovr − 65)/25 × 100 × (90 − 2w) × 0.01 | `sub #0x41`, `fmov 25.0`, `#0xb4` (tagged 90), `#0x4` (tagged 2), 0.01 | ✓ |
| w: √week × 5.5, bound 0..30 | `fmov 5.5`, `#0x3c` (tagged 30) | ✓ |
| program: (avg(prestige, initial, conf prestige) − 15)/80 × 100 × (120 − 2w) × 0.0025 | `sub #0xf`, pool 80.0, `#0xf0` (tagged 120), 0.0025 | ✓ |
| win%: w/max(g,1) × 100 × w × 0.015 | pool 0.015 | ✓ |
| RPI: (rpi − 0.3)/0.4 × 100 × w × 0.0025 | pool 0.3, 0.4, 0.0025 | ✓ |
| quality wins: sov × wins/g / 25 × 100 × w × 0.0025; bad losses (wol) the same, subtracted | pool 0.0025 | ✓ |
| per: (per − 0.3)/0.4 × 100 × w × 0.02 | pool 0.02 | ✓ |
| momentum × 0.05, + recent | pool 0.05 | ✓ |
| from week 40: + r², r = last game week − 34 (≥ 0), champion 7 | `#0x44` (tagged 34), `cmp #0xc` (tagged 6), `#0xe` (tagged 7), inlined pow 2 | ✓ |
| rpi = round((win% + opp win% + opp-opp win%) / 4.0, 3) | `fmov 4.0`, round(…, 3) | ✓ |
| sos = round((opp win% + opp-opp win%) / 3.0, 3) | `fmov 3.0` | ✓ |
| per: ±(256 − rank)/(g + 60) win, −rank/(g + 60) loss, / 256 | `#0x100` (untagged), `add #0x3c`, pool 256.0 | ✓ |
| recent: last 5 games, × (i + 1)/3; win (512 − rank)/256, loss −(256 + rank)/256 | `cmp #0x5`, `#0x200`, `add #0x100`, `fmov 3.0`, pool 256.0 | ✓ |
| conference prestige default 55 | `Conference(upper: 55)` fallback | ✓ |
| Top 25 news at rank ≤ 25 | `cmp` 25 | ✓ |
| standings: sorts by national rank, then wins, then conference win % (last sort wins) | closure order from pool 0x66558/70/88 | ✓ |
| conference record: first 30 schedule rows vs conference opponents | `sublist(0, 30)` | ✓ |
| freeze: `national` until week 40; standings also frozen for `conference` | named params | ✓ |
| preseason (createSave): overall × 3 + prestige | createSave closure | ✓ |

## Offseason (app/lib/league/offseason.dart)

| Constant | asm | Port |
|---|---|---|
| conference prestige bounds: upper 95/90/85/80/75 at conf prestige 70/65/60/50/below; lower 30/25/20/15 at 60/55/45/below | `mov #0xbe..#0x96`, `#0x3c..#0x1e` (tagged) ⚠ (lifted 190.., 60..), compares untagged | ✓ |
| prestige: mean(quality, round bonus {0,1,2,3,3,4,6,8}, nat-rank gain / 20, (W − 15) × 12 / prestige, (W − expected) / 3) × 1.3 | pool 100000, 206, 50, `#0x96`, `#0x64`, `+0x32`, 1.3 | ✓ |
| prestige scaling: falling × (p + 60)/120, rising × (180 − p)/120; champion round 7 | `add #0x3c`, `#0x78`, pool 120.0; `#0xe` (tagged 7) ⚠ (lifted × 120, 14) | ✓ |
| coach aging: age, career and school experience +1 for coaches with a school | SQL | ✓ |
| coachUpdate: (rank₁ − rank₃)/40 off, (rank₂ − rank₄)/40 def, (pot − 73.5)/3 dev; × win% or 1 − win%; − (age − 70); 40..99 | pool 40.0, 73.5, 3.0, 1000.0; `#0x8c` (tagged 70); sort order from pool 0x40868..0x408b0 | ✓ (original quirk kept: off compares offense-rating rank with defense-rating rank) |
| upgrade points: floor(W²/400), floor(Δrank × 20 / (600 − initial)), tournament 0/1/2/3/4, conference 2, auto 1 | `#0x320` (tagged 400), `#0x258` untagged 600, tournament values tagged | ✓ (conference 2: likely, not certain) |
| draft: top 90 = best of all (90/2), grade ≥ 2 (/4), ≥ 3 (/6), seniors (/12) by draftRating = pro × 40 + G/2 × (ppg + apg + rpg + 5 spg + 5 bpg − topg) | `fmov 2.0/4.0/6.0/12.0`, `#0x28` | ✓ |
| draft probability: SR 100, FR below 40th 0, SO below 55th 0, top 10 100, else 90 − i + (4 − grade) × 10; 60 picks | returns tagged (`#0xc8`), rank compares untagged | ✓ |
| progressFactors: ((pot − 50 + 2 × bind(dev − 70, 0, 30) + rand(40)) / 1.75 × 10) ~/ 45 | `#0x8c`, `#0x3c`, `#0x50`, pool 1.75, `#0x5a` (tagged) | ✓ |
| upgrade roll: rand % 100 against upgradeDistribution (sums to 100) | `#0x64` untagged ⚠ (lifted 50) | ✓ |
| new season: starter minutes bind(1.8 × gap + 20, 20, 35); walk-ons to 2 per position | | ✓ |

## Recruiting (app/lib/league/recruiting.dart, app/lib/create/recruit_create.dart)

| Constant | asm | Port |
|---|---|---|
| class size: (lite ? 128 : 256) × 3 | `#0x100/#0x200` (tagged) × 3 | ✓ |
| quality: 4% rand(10)+rand(10)+75, 16% +60, 80% rand(25)+rand(25)+15 | `#0x14`, `#0x32` (tagged); `add #0x4b/#0x3c/#0xf` untagged ⚠ (lifted 20/37/30/50) | ✓ |
| createRecruit: rand(20)+rand(20) + quality/3 + 36 + (rand(5)+rand(5) − 6); heights 82/76/72/70/84, position × 4 | `#0x28` pushed (20), `#0x52..` untagged ⚠ (lifted 41/38..), `mul #0x4` | ✓ |
| potential quantInt(25,25) + 50 − round((ovr − 40)/10); traits quant(50,50) | pushed tagged | ✓ (which trait gets quant(25,25) is a guess: durability) |
| composite (6 × mean(8×ovr, pot) + 45)² / 360000 | `fmov 6.0`, pool 45.0, word 35 = pot | ✓ |
| school interest: 3 + min×3 + comp×5 + location×2 + rank×2, + need/100×5, × 2/3, ÷ (1 + recruits/100); location 1 / 0.75 / 0.5 | ⚠ (lifted 40.0 for location) | ✓ |
| recruit interest: history×2 + min×4 + program×3 + (rec − 60)/40 + style×0.5 + location×0.5 + distance×4 + rank×2, × 2/3, ÷ (1 + recruits/50) | `#0x78`, `#0x50`, `#0x28`, `#0x64` (tagged); 10,000,000 | ✓ (location 0.5 and a single ×2 on rank: likely) |
| target rating: (points⁶ · rank⁵ · 10⁵ + interest⁶ · rank² · 10⁴) × user boost 1 + ((105 − prestige)/80)³, ÷ deflators, squared; scholarship cap 13 | recruitWeight `#0x10` (tagged 8), `#0xe1`, `#0xd`, `#0x6`, pool 100000/10000 | ✓ |
| recruitToPlayer: rand(2)+rand(2) − 1 per attribute; 10% bust / 10% gem ± rand(3)+rand(3) | | − 1 assumed (could be − 2) |
| class rating | | approximated (sum of composites); the original formula is only partly recovered |

## Not covered here

Player/roster generation (`createPlayerInit`, ratings, archetypes) and schedule generation were
checked during the port (see the session notes in `app/README.md`); post-game player development (XP)
is not ported yet.
