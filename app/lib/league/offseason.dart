import 'dart:math' as math;

import 'legacy.dart';
import 'investments.dart';
import '../create/league_create.dart';
import '../create/player_create.dart';
import '../create/rivals.dart';
import '../create/schedule_create.dart';
import '../model/coach.dart';
import '../model/player.dart';
import '../model/school.dart';
import '../util/helpers.dart';
import 'carousel.dart';
import 'history.dart';
import 'archive.dart';
import 'selection.dart';
import 'league.dart';
import 'nit.dart';
import 'midseason.dart';
import 'nil.dart';
import 'transfers.dart';
import 'rankings.dart';
import 'realignment.dart';
import 'rivalry_heat.dart';
import 'recruiting.dart';

/// The offseason (offseason.dart and the Loading*Progress screens in main.dart), week by week:
///
///  41 Championship Parade -> [offseasonRecords]  (LoadingHistoryProgress "Updating Records...")
///  42 Coach Progress      -> [offseasonCoaches]  (LoadingCoachProgress "Contacting Athletic Directors...")
///  43 Coaching Carousel   -> [offseasonDraft]    (LoadingDraftProgress "Drafting Players...")
///  44 NBA Draft           -> [offseasonPlayers]  (LoadingPlayerProgress "Training Players...")
///  45-48 Recruiting, 49 Custom Schedule -> [newSeason] (LoadingNewSeason "Commencing Classes...")
///
/// Not ported yet: the coaching carousel (week 43 passes straight to the draft) and recruiting
/// (weeks 45-48 are skipped; rosters are topped up with walk-ons as in newSeasonUpdate).
/// Constants are the machine-code values; see docs/engine_constant_audit.md ("Offseason").
extension Offseason on League {
  // ------------------------------------------------------------------------------- week 41 -> 42

  /// National tournament finish for [s]: 0 none, 1-6 the round of its last game, 7 champion.
  int tournamentRound(School s) {
    // the NIT's games are not the National Tournament's
    final last = seasonGames(s.id).where((g) => !isNitGame(g)).lastOrNull;
    if (last == null) return 0;
    final r = last.week - conferenceChampionshipWeek;
    if (r < 0) return 0;
    return r == 6 && last.wonBy(s.id) ? 7 : r;
  }

  /// The First Four: 0 not in it, 1 won it, 2 lost it.
  int firstFourResult(School s) {
    final m = firstFourOf(s.id);
    final g = m == null ? null : firstFourGame(m);
    if (g == null) return 0;
    return g.wonBy(s.id) ? 1 : 2;
  }

  /// Conference tournament finish: 0 none, 1-4 the round of its last conference-tournament game, 5 champion.
  int conferenceTournamentRound(School s) {
    PlayedGame? last;
    for (final g in seasonGames(s.id)) {
      if (g.week <= conferenceChampionshipWeek) last = g;
    }
    if (last == null) return 0;
    final r = last.week - regularSeasonFinaleWeek;
    if (r < 0) return 0;
    return r == 4 && last.wonBy(s.id) ? 5 : r;
  }

  /// updateSchoolPrestige (functions/school.dart):
  ///   mean of five terms x 1.3, then scaled by (prestige + 60) / 120 when falling or
  ///   (180 - prestige) / 120 when rising, rounded and added to prestige (15..95).
  int updatedPrestige(School s) {
    final w = s.ssnw, l = s.ssnl, games = math.max(w + l, 1);
    final pct = w / games;
    final p = s.prestige;
    final quality =
        (pct * w / games / (s.overall + s.overall) * 100000.0 +
            (s.initialNationalRanking - s.nationalRanking) * 150 / (p + 50) +
            (s.initialConferenceRanking - s.conferenceRanking) * 100 / (p + 50) -
            206.0) /
        50.0;
    const roundBonus = {0: 0, 1: 1, 2: 2, 3: 3, 4: 3, 5: 4, 6: 6, 7: 8};
    final terms = <num>[
      quality,
      roundBonus[tournamentRound(s)]!,
      (s.initialNationalRanking - s.nationalRanking) / 20.0,
      (w - 15) * (12.0 / p),
      (w - expectedWins(s)) / 3.0,
    ];
    final change = mean(terms) * 1.3;
    final scaled = change < 0 ? change * ((p + 60) / 120.0) : change * ((120 - p + 60) / 120.0);
    return bind(p + scaled.round(), 15, 95);
  }

  /// historyUpdate + schoolPrestigeUpdate + updateCoachesAge.
  void offseasonRecords() {
    final champ = nationalChampion;
    if (champ != null) leagueHistory.add(LeagueSeason(season: userSeason, champion: champ.id));
    for (final r in rosters.values) {
      for (final p in r) {
        if (p.ssng == 0) continue;
        playerHistory.add(
          PlayerSeason(
            season: userSeason,
            player: p.id,
            school: p.schoolid,
            grade: p.grade,
            stats: {
              'g': p.ssng,
              'm': p.ssnm,
              'p': p.ssnp,
              'a': p.ssna,
              'r': p.ssnr,
              's': p.ssns,
              'b': p.ssnb,
              't': p.ssnt,
              'fga': p.ssnfga,
              'fgm': p.ssnfgm,
              'tpa': p.ssntpa,
              'tpm': p.ssntpm,
              'fta': p.ssnfta,
              'ftm': p.ssnftm,
            },
          ),
        );
      }
    }
    for (final s in schools) {
      final before = s.prestige;
      final conf = conferences.firstWhere(
        (c) => c.name == s.conference,
        orElse: () => Conference(id: -1, name: '', prestige: 55, upper: 95, lower: 15),
      );
      // bindPrestige is on in the original: the conference's bounds apply
      s.prestige = bind(updatedPrestige(s), conf.lower, conf.upper);
      schoolHistory.add(
        SchoolSeason(
          season: userSeason,
          school: s.id,
          coach: coachBySchool[s.id]!.id,
          wins: s.ssnw,
          losses: s.ssnl,
          round: tournamentRound(s),
          conferenceRound: conferenceTournamentRound(s),
          conferenceRank: s.conferenceRanking,
          nationalRank: s.nationalRanking,
          prestigeBefore: before,
          prestigeAfter: s.prestige,
          firstFour: firstFourResult(s),
          nit: nitResult(s),
        ),
      );
    }
    // conference moves: due ones are made (the season's history above keeps the old conference)
    offseasonRealignment();
    // rivalry heat: the season's games, then new national rivals (scheduled from next season)
    offseasonRivalries();
    // the user's upgrade points are earned from the season just finished
    userUpgradePoints = coachUpgradePoints(userSchool).values.fold(0, (a, b) => a + b);
    userUpgradeSpent.clear();
    // updateCoachesAge: every coach with a school
    for (final c in coaches) {
      if (c.schoolid < 0) continue;
      c
        ..age += 1
        ..careerExperience += 1
        ..schoolExperience += 1;
    }
    // the user's ratings slip with age too (not in the original)
    userAgeDecline();
    userWeek = coachProgressWeek;
  }

  /// coachUpgradeRatingBreakdown: the user's upgrade points for the season.
  Map<String, int> coachUpgradePoints(School s) {
    final wins = (s.ssnw * s.ssnw / 400).floor();
    final expectations = ((s.initialNationalRanking - s.nationalRanking) * 20 / (600 - s.initialNationalRanking))
        .floor();
    final r = (lastGame(s.id)?.week ?? 0) - conferenceChampionshipWeek;
    final tournament = r <= 0
        ? 0
        : r <= 2
        ? 1
        : r <= 4
        ? 2
        : r <= 5
        ? 3
        : 4;
    final finalGame = playedGame(s.id, conferenceChampionshipWeek);
    final conference = finalGame != null && finalGame.wonBy(s.id) ? 2 : 0;
    return {
      'wins': math.max(wins, 0),
      'expectations': math.max(expectations, 0),
      'tournament': tournament,
      'conference': conference,
      'auto': 1,
    };
  }

  /// This season's history row for [s] (after [offseasonRecords]).
  SchoolSeason? seasonRecord(School s, [int? season]) {
    for (final h in historyOf(s.id).reversed) {
      if (h.season == (season ?? userSeason)) return h;
    }
    return null;
  }

  // ------------------------------------------------------------------------------- week 42 -> 43

  /// Points per game scored / allowed this season (Cache.getSchoolStats ppg / papg).
  ({double ppg, double papg}) schoolScoring(School s) {
    var pts = 0, allowed = 0, n = 0;
    for (final g in seasonGames(s.id)) {
      final r = g.result;
      final home = r.home.id == s.id;
      pts += home ? r.homeScore : r.awayScore;
      allowed += home ? r.awayScore : r.homeScore;
      n++;
    }
    return n == 0 ? (ppg: 0.0, papg: 0.0) : (ppg: pts / n, papg: allowed / n);
  }

  /// schoolAttribute: a roster attribute weighted by planned minutes (sum / 200).
  double schoolAttribute(School s, int Function(Player) attr) =>
      rosters[s.id]!.fold<double>(0, (a, p) => a + attr(p) * p.minutes / 5.0 / 40.0);

  /// coachUpdate: every computer coach's offense, defense and development change by how the school
  /// ranked, weighted by the school's all-time win % (1 - win % when the change is negative), minus
  /// one per year over 70; each stays in 40..99. The original compares the offense-rating rank with
  /// the defense-rating rank for "off", and points-scored with points-allowed rank for "def" (the
  /// four sorts run in that order: offense, ppg, defense, papg); kept as it is.
  void offseasonCoaches() {
    final byOffense = [...schools]..sort((a, b) => b.offense.compareTo(a.offense));
    final scoring = {for (final s in schools) s.id: schoolScoring(s)};
    final byPpg = [...schools]..sort((a, b) => scoring[b.id]!.ppg.compareTo(scoring[a.id]!.ppg));
    final byDefense = [...schools]..sort((a, b) => b.defense.compareTo(a.defense));
    final byPapg = [...schools]..sort((a, b) => scoring[a.id]!.papg.compareTo(scoring[b.id]!.papg));

    for (final c in coaches) {
      if (c.userCoach == 1 || c.id == userCoach.id || c.schoolid < 0) continue;
      final s = schoolById[c.schoolid];
      if (s == null) continue;
      final r1 = byOffense.indexOf(s) + 1, r2 = byPpg.indexOf(s) + 1;
      final r3 = byDefense.indexOf(s) + 1, r4 = byPapg.indexOf(s) + 1;
      final pct = s.progw + s.progl > 0 ? (s.progw / (s.progw + s.progl) * 1000.0).round() / 1000.0 : 0.0;
      final age = c.age > 70 ? c.age - 70 : 0;
      int delta(double d, bool positive) => (d * (positive ? pct : 1.0 - pct)).round() - age;
      final dOff = delta((r1 - r3) / 40.0, r1 >= r3);
      final dDef = delta((r2 - r4) / 40.0, r2 >= r4);
      final pot = schoolAttribute(s, (p) => p.pot);
      final dDev = delta((pot - 73.5) / 3.0, pot >= 73.5);
      int clamp(int v) => math.max(math.min(v, 99), 40);
      c
        ..off = clamp(c.off + dOff)
        ..def = clamp(c.def + dDef)
        ..dev = clamp(c.dev + dDev);
    }
    // week 43: the coaching carousel opens (finishCarousel then runs the draft)
    userWeek = coachProgressWeek + 1;
    openCarousel();
  }

  /// CoachProgressState: the user spends upgrade points, one rating point each (40..99).
  void spendUpgradePoint(String rating) {
    if (userUpgradePoints <= 0 || _upgradeRating(rating) >= 99) return;
    _setUpgradeRating(rating, _upgradeRating(rating) + 1);
    userUpgradePoints--;
    userUpgradeSpent[rating] = (userUpgradeSpent[rating] ?? 0) + 1;
  }

  /// Takes back a point spent on [rating] this offseason (never below where the rating started).
  void refundUpgradePoint(String rating) {
    final spent = userUpgradeSpent[rating] ?? 0;
    if (spent <= 0) return;
    _setUpgradeRating(rating, _upgradeRating(rating) - 1);
    userUpgradePoints++;
    if (spent == 1) {
      userUpgradeSpent.remove(rating);
    } else {
      userUpgradeSpent[rating] = spent - 1;
    }
  }

  int _upgradeRating(String rating) {
    final c = userCoach;
    return switch (rating) {
      'off' => c.off,
      'def' => c.def,
      'dev' => c.dev,
      'rec' => c.rec,
      _ => 99, // unknown: nothing to upgrade
    };
  }

  void _setUpgradeRating(String rating, int v) {
    final c = userCoach;
    switch (rating) {
      case 'off':
        c.off = v;
      case 'def':
        c.def = v;
      case 'dev':
        c.dev = v;
      case 'rec':
        c.rec = v;
    }
  }

  // ------------------------------------------------------------------------------- week 43 -> 44

  /// draftRating: pro rating x 40 + games / 2 x (ppg + apg + rpg + 5 spg + 5 bpg - topg).
  int draftRating(Player p) {
    final pro = PlayerFactory.proRating(p.overall, p.pot, programRating(schoolById[p.schoolid]!), p.gradeid);
    p.pro = pro;
    final g = p.ssng > 1 ? p.ssng : (p.ssng < 1 ? 1 : p.ssng);
    return (pro * 40 +
            p.ssng / 2.0 * (p.ssnp / g + p.ssna / g + p.ssnr / g + p.ssns * 5 / g + p.ssnb * 5 / g - p.ssnt / g))
        .round();
  }

  /// Cache.buildDraft(limit): the best of everyone (limit / 2), of sophomores and up (limit / 4),
  /// juniors and up (limit / 6) and seniors (limit / 12), each by draftRating and without repeats.
  List<Player> draftProspects([int limit = 90]) {
    final all = [for (final s in schools) ...rosters[s.id]!];
    final rating = {for (final p in all) p: draftRating(p)};
    int byRating(Player a, Player b) => rating[b]!.compareTo(rating[a]!);
    final chosen = <Player>[];
    for (final (minGrade, share) in [(1, 2.0), (2, 4.0), (3, 6.0), (4, 12.0)]) {
      final pool = all.where((p) => p.gradeid >= minGrade && !chosen.contains(p)).toList()..sort(byRating);
      chosen.addAll(pool.take(math.min(limit / share, pool.length.toDouble()).round()));
    }
    return chosen;
  }

  /// draftUpdate: each prospect's chance (_getDraftProbability) is rolled; up to 60 are drafted,
  /// lightly shuffled (shuffleListSemi) and given picks in a lightly shuffled NBA order.
  void offseasonDraft() {
    final prospects = draftProspects();
    int probability(Player p) {
      if (p.gradeid == 4) return 100;
      final i = prospects.indexOf(p);
      if (i > 40 && p.gradeid == 1) return 0;
      if (i > 55 && p.gradeid == 2) return 0;
      if (i < 10) return 100;
      if (i > -1) return 90 - i + (4 - p.gradeid) * 10;
      return 0;
    }

    final drafted = <Player>[];
    for (final p in prospects) {
      if (drafted.length >= 60) break;
      if (rng.nextInt(100) < probability(p)) drafted.add(p);
    }
    rng.shuffleListSemi(drafted);
    final teams = rng.shuffleListSemi([...data.nbaTeams]);
    draft
      ..clear()
      ..addAll([
        for (var i = 0; i < drafted.length; i++)
          DraftPick(
            season: userSeason,
            pick: i + 1,
            team: teams[i % teams.length],
            player: drafted[i].id,
            school: drafted[i].schoolid,
            name: drafted[i].name,
            position: drafted[i].position,
            grade: drafted[i].grade,
          ),
      ]);
    userWeek = coachProgressWeek + 2; // draftWeek
  }

  // ------------------------------------------------------------------------------- week 44 -> 45

  /// progressFactors: upgrade points for a returning player.
  int progressFactors(Player p, Coach c) =>
      ((p.pot - 50 + 2 * bind(c.dev - 70, 0, 30) + rng.nextInt(40)) / 1.75 * 10.0) ~/ 45;

  /// progressPlayer: up a grade; then (computer schools always, the user's only with Auto Upgrade)
  /// each upgrade point lands on an attribute by the position's upgradeDistribution (+1, max 99);
  /// ratings, archetype and pro rating are recomputed, usage resets and season stats clear.
  void progressPlayer(Player p) {
    if (p.gradeid < 4) {
      p.gradeid++;
      p.grade = data.gradeMap[p.gradeid]!;
    }
    final upgrade = options.autoUpgrade || p.schoolid != userSchoolId;
    if (upgrade) {
      var points = progressFactors(p, coachBySchool[p.schoolid]!) + (p.schoolid == userSchoolId ? campBonus : 0);
      final dist = data.upgradeDistribution[p.positionid]!;
      var guard = 0;
      while (points > 0 && guard++ < 1000) {
        final roll = rng.nextInt(100);
        var cumulative = 0;
        for (final e in dist.entries) {
          cumulative += e.value;
          if (roll <= cumulative) {
            if (_attr(p, e.key) < 99) {
              _setAttr(p, e.key, _attr(p, e.key) + 1);
              points--;
            }
            break;
          }
        }
      }
    }
    _rerate(p);
    p
      ..usage = math.max(p.sho - 50, 0)
      ..ssnp = 0
      ..ssna = 0
      ..ssnr = 0
      ..ssns = 0
      ..ssnb = 0
      ..ssnt = 0
      ..ssng = 0
      ..ssnm = 0
      ..ssntpa = 0
      ..ssntpm = 0
      ..ssnfga = 0
      ..ssnfgm = 0
      ..ssnfta = 0
      ..ssnftm = 0;
  }

  void _rerate(Player p) {
    p.sho = bind(PlayerFactory.shoRating(p.ins, p.mid, p.tpt), 40, 99);
    p.offense = bind(PlayerFactory.offRating(p.sho, p.ins, p.mid, p.tpt, p.pas, p.drb, p.reb, p.positionid), 40, 99);
    p.defense = bind(PlayerFactory.defRating(p.reb, p.stl, p.ped, p.blk, p.ind, p.positionid), 40, 99);
    p.overall = bind(PlayerFactory.ovrRating(p.offense, p.defense), 40, 99);
    final name = PlayerFactory.buildMapArchetype(
      p.offense,
      p.defense,
      p.sho,
      p.ins,
      p.mid,
      p.tpt,
      p.drb,
      p.pas,
      p.reb,
      p.ped,
      p.stl,
      p.ind,
      p.blk,
      p.positionid,
    );
    p.archetype = data.positionArchetypes[p.positionid]!.keys.toList().indexOf(name);
    p.pro = bind(PlayerFactory.proRating(p.overall, p.pot, programRating(schoolById[p.schoolid]!), p.gradeid), 40, 99);
  }

  static int _attr(Player p, String k) => switch (k) {
    'ins' => p.ins,
    'mid' => p.mid,
    'tpt' => p.tpt,
    'drb' => p.drb,
    'pas' => p.pas,
    'reb' => p.reb,
    'ped' => p.ped,
    'ind' => p.ind,
    'stl' => p.stl,
    'blk' => p.blk,
    _ => 99,
  };

  static void _setAttr(Player p, String k, int v) {
    switch (k) {
      case 'ins':
        p.ins = v;
      case 'mid':
        p.mid = v;
      case 'tpt':
        p.tpt = v;
      case 'drb':
        p.drb = v;
      case 'pas':
        p.pas = v;
      case 'reb':
        p.reb = v;
      case 'ped':
        p.ped = v;
      case 'ind':
        p.ind = v;
      case 'stl':
        p.stl = v;
      case 'blk':
        p.blk = v;
    }
  }

  /// Training applies (DraftState.advance): only with Auto Upgrade off.
  bool get needsTraining => !options.autoUpgrade;

  static const trainingAttributes = ['ins', 'mid', 'tpt', 'drb', 'pas', 'reb', 'ped', 'ind', 'stl', 'blk'];

  /// PlayerProgressState.initState: the user's returning players (not drafted, not seniors), best at each
  /// position first, each with progressFactors points to spend.
  List<Player> trainingPlayers() {
    final drafted = draft.map((d) => d.player).toSet();
    final list = rosters[userSchoolId]!.where((p) => !drafted.contains(p.id) && p.gradeid != 4).toList()
      ..sort(
        (a, b) => a.positionid != b.positionid ? a.positionid.compareTo(b.positionid) : b.overall.compareTo(a.overall),
      );
    for (final p in list) {
      trainingPoints.putIfAbsent(p.id, () => progressFactors(p, userCoach) + campBonus);
      trainingSpent.putIfAbsent(p.id, () => {for (final a in trainingAttributes) a: 0});
    }
    return list;
  }

  int trainingLeft(Player p) =>
      (trainingPoints[p.id] ?? 0) - (trainingSpent[p.id]?.values.fold<int>(0, (a, b) => a + b) ?? 0);

  /// +1 / -1 on one attribute (one point each, never above 99).
  void train(Player p, String attr, int delta) {
    final spent = trainingSpent[p.id]!;
    if (delta > 0 && (trainingLeft(p) <= 0 || _attr(p, attr) + spent[attr]! >= 99)) return;
    if (delta < 0 && spent[attr]! <= 0) return;
    spent[attr] = spent[attr]! + delta;
  }

  /// PlayerProgressState.advance: the spent points are applied; points left over are assigned the way
  /// computer schools' are (by the position's upgradeDistribution).
  void applyTraining() {
    for (final p in trainingPlayers()) {
      final spent = trainingSpent[p.id]!;
      for (final a in trainingAttributes) {
        _setAttr(p, a, math.min(_attr(p, a) + spent[a]!, 99));
      }
      var left = trainingLeft(p);
      final dist = data.upgradeDistribution[p.positionid]!;
      var guard = 0;
      while (left > 0 && guard++ < 1000) {
        final roll = rng.nextInt(100);
        var cumulative = 0;
        for (final e in dist.entries) {
          cumulative += e.value;
          if (roll <= cumulative) {
            if (_attr(p, e.key) < 99) {
              _setAttr(p, e.key, _attr(p, e.key) + 1);
              left--;
            }
            break;
          }
        }
      }
    }
    trainingPoints.clear();
    trainingSpent.clear();
  }

  /// DraftState "Departing": [school]'s drafted players and graduating seniors.
  List<Departure> departures(int school) {
    final draftedIds = draft.map((d) => d.player).toSet();
    return [
      for (final p in rosters[school]!)
        if (draftedIds.contains(p.id))
          Departure(p, school, 'Drafted')
        else if (p.gradeid >= 4)
          Departure(p, school, 'Graduated'),
    ];
  }

  /// playerUpdate: drafted players and graduating seniors leave; everyone else progresses.
  /// Returns who left.
  /// [interactive]: stop at the Retention screen (the app); otherwise retention runs without the user
  /// paying anyone, and recruiting starts with the transfers in the class.
  List<Departure> offseasonPlayers({bool interactive = false}) {
    legacyUpdate(); // LoadingPlayerProgress: legacyUpdate, then playerUpdate
    final draftedIds = draft.map((d) => d.player).toSet();
    final departed = <Departure>[];
    for (final s in schools) {
      final roster = rosters[s.id]!;
      final stay = <Player>[];
      for (final p in roster) {
        if (draftedIds.contains(p.id)) {
          departed.add(Departure(p, s.id, 'Drafted'));
        } else if (p.gradeid >= 4) {
          departed.add(Departure(p, s.id, 'Graduated'));
        } else {
          progressPlayer(p);
          stay.add(p);
        }
      }
      rosters[s.id] = stay;
    }
    for (final d in departed) {
      formerPlayers[d.player.id] = d.player;
    }
    // retention and the transfer portal (not in the original), then LoadingPlayerProgress builds the
    // recruiting targets and budget: recruiting week 1
    startRetention();
    if (interactive) return departed;
    startRecruiting();
    return departed;
  }

  // ------------------------------------------------------------------------------- week 49 -> 1

  /// newSeasonUpdate: a new national schedule; every position topped up to two players with freshman
  /// walk-ons; depth charts by overall (starter bind(1.8 x gap + 20, 20, 35) minutes, backup the rest);
  /// team ratings; records cleared; national and conference rankings by schoolRating (which also
  /// become the initial rankings); then the season starts at week 1.
  /// newSeasonUpdate(customSchedule): [custom] holds the user's 14 non-conference opponents.
  void newSeason({List<School>? custom, List<bool>? customHome, List<bool>? customNeutral}) {
    // before the bracket is cleared: which of the finished season's games were the First Four
    final firstFour = {
      for (final g in thisSeasonGames)
        if (isFirstFourGame(g)) g,
    };
    final nitGamesPlayed = {
      for (final g in thisSeasonGames)
        if (isNitGame(g)) g,
    };
    final factory = LeagueFactory(data, rng);
    for (final s in schools) {
      final roster = rosters[s.id]!;
      final taken = roster.map((p) => int.tryParse(p.jersey) ?? 0).toList();
      for (var pos = 1; pos <= 5; pos++) {
        while (roster.where((p) => p.positionid == pos).length < 2) {
          final jersey = factory.players.getJerseyNumber(pos, taken);
          taken.add(jersey);
          final p = factory.players.createPlayerInit(s, pos, 1, jersey, newPlayerId(), 2)..onScholarship = 0;
          roster.add(p);
        }
      }
      resetLineup(s);
      s
        ..ssnw = 0
        ..ssnl = 0
        ..seed = 0;
    }
    // signing day's recruiting battles
    recruitingRivalries();
    // custom universes made before national rivals were generated get them now
    if (data.isCustom && schools.every((s) => s.nationalRival < 0)) NationalRivals.assign(schools, data);
    // the mid-season tournaments: the ones planned on Custom Schedule (with the user's pick), else fresh
    events = plannedEvents ?? planEvents();
    plannedEvents = null;
    final scheduler = ScheduleFactory(rng);
    schedule = scheduler.create(
      schools,
      liteMode: options.liteMode,
      user: userSchool,
      custom: custom,
      customHome: customHome,
      customNeutral: customNeutral,
      events: eventFields,
      conferencePrestige: {for (final c in conferences) c.name: c.prestige},
    );
    keepNeutralSites(scheduler);
    recordBuyGames();
    pruneNilDeals();
    conferenceTournament.clear();
    nationalTournament.clear();
    firstFour.clear();
    firstFourPlayed = true;
    nit.clear();
    nitSeeds.clear();

    // rankings for the new season (week counts as 1 in schoolRating from week 42 on)
    final idx = SeasonIndex(this);
    final rating = {for (final s in schools) s: schoolRating(s, idx)};
    final sorted = [...schools]..sort((a, b) => rating[b]!.compareTo(rating[a]!));
    for (var i = 0; i < sorted.length; i++) {
      sorted[i]
        ..nationalRanking = i + 1
        ..initialNationalRanking = i + 1;
    }
    for (final c in conferences) {
      final members = sorted.where((s) => s.conference == c.name).toList();
      for (var i = 0; i < members.length; i++) {
        members[i]
          ..conferenceRanking = i + 1
          ..initialConferenceRanking = i + 1;
      }
    }
    weeklyRanks.clear();
    draftHistory.addAll(draft);
    draft.clear();
    userUpgradePoints = 0;
    userUpgradeSpent.clear();
    userInvestments.clear();
    // createRecruitingClass: next year's class
    recruits.clear();
    walkOns.clear();
    userRecruited.clear();
    targets.clear();
    userBudget = 0;
    ensureRecruitingClass();
    userSeason++;
    userWeek = 1;
    // the finished season leaves memory for the archive (written by the next save)
    sealSeasonsThrough(userSeason - 1, firstFour: firstFour, nit: nitGamesPlayed);
  }

  /// Whether [resetLineup] would move anyone: a player out of his position's slot (after a position
  /// change in Edit Player) or a position group out of overall order. The Roster tab then offers
  /// Auto-Sort Lineup.
  bool lineupNeedsSort(School s) {
    final roster = rosters[s.id]!;
    for (var pos = 1; pos <= 5; pos++) {
      // by depth: 1, 2, 3... in the position's slot, best first (equal overalls either way)
      final group = roster.where((p) => p.positionid == pos).toList()..sort((a, b) => a.lineup.compareTo(b.lineup));
      for (var i = 0; i < group.length; i++) {
        if (group[i].role != pos || group[i].lineup != i + 1) return true;
        if (i > 0 && group[i].overall > group[i - 1].overall) return true;
      }
    }
    return false;
  }

  /// resetLineup: per position by overall, starter / backup minutes, then team ratings
  /// (minute-weighted, minutes / 200).
  void resetLineup(School s) {
    final roster = rosters[s.id]!;
    for (var pos = 1; pos <= 5; pos++) {
      final group = roster.where((p) => p.positionid == pos).toList()..sort((a, b) => b.overall.compareTo(a.overall));
      if (group.isEmpty) continue;
      if (group.length == 1) {
        group[0]
          ..minutes = 40
          ..lineup = 1
          ..role = pos;
        continue;
      }
      final starter = bind((1.8 * (group[0].overall - group[1].overall)).round() + 20, 20, 35);
      group[0]
        ..minutes = starter
        ..lineup = 1;
      group[1]
        ..minutes = 40 - starter
        ..lineup = 2;
      for (var i = 2; i < group.length; i++) {
        group[i]
          ..minutes = 0
          ..lineup = i + 1;
      }
      for (final p in group) {
        p.role = pos;
      }
    }
    var ovr = 0.0, off = 0.0, def = 0.0;
    for (final p in roster) {
      final w = p.minutes / 200.0;
      ovr += p.overall * w;
      off += p.offense * w;
      def += p.defense * w;
    }
    s
      ..overall = ovr.round()
      ..offense = off.round()
      ..defense = def.round();
  }
}

/// A player leaving in the offseason (DraftState "Departing": Drafted / Graduated).
class Departure {
  Departure(this.player, this.school, this.reason);
  final Player player;
  final int school;
  final String reason;
}
