import 'dart:math' as math;

import '../create/recruit_create.dart';
import '../create/rivals.dart';
import '../model/school.dart';
import 'league.dart';
import 'nit.dart';
import 'realignment.dart';
import 'archive.dart';
import 'recruiting.dart';

/// Rivalries that form in play (not in the original, where national rivals were fixed).
///
/// Every out-of-conference pair of schools carries heat. It builds from what happens between them:
///  * National Tournament meetings: [tournamentMeeting], plus [tournamentRound] per round (a Final
///    Four meeting counts more than a first-round one), plus [closeGame] if decided by 5 or fewer;
///  * non-conference regular-season games: [closeGame] if close, [upset] if the winner's prestige
///    was 15+ below the loser's; national rivals add [rivalryWeek] for their rivalry-week game;
///  * a coach leaving one school for another (the user too): [coachMove];
///  * conference arch rivals split by realignment: [splitRivals];
///  * a 4-5 star recruit won over an out-of-conference runner-up: [recruitBattle].
/// Nearby schools heat up faster (same state x1.5, within 300 miles x1.25, over 700 x0.75), and all
/// heat cools by [decay] a season. Current national rivals never drop below [tradition].
///
/// At the end of a season a pair with [formAt]+ heat becomes national rivals if it is over 1.5x + [margin]
/// both schools' current national rivalries; their old partners are left without one. At most
/// [maxNewPerSeason] new rivalries a season. They are announced (news + Notifications) and meet in
/// rivalry week from the next season. The user's school gets a notification the moment one of its
/// rivalries climbs past a [levels] step (brewing / heating up / red hot), right after the game,
/// coaching move or signing that did it; its current national rival only at red hot.
extension RivalryHeat on League {
  static const decay = 0.75;
  static const tradition = 4.5;
  static const formAt = 5.5;
  static const redHotAt = 8.0;
  static const margin = 1.0;
  static const brewingAt = 3.0;
  static const maxNewPerSeason = 1;

  static const tournamentMeeting = 3.0;
  static const tournamentRound = 0.5;
  static const closeGame = 0.75;
  static const upset = 1.0;
  static const rivalryWeek = 1.0;
  static const coachMove = 3.0;
  static const splitRivals = 6.0;
  static const recruitBattle = 0.5;

  /// The rivalry-week game (schedule index 14).
  static const rivalryWeekNumber = 15;

  static int heatKey(int a, int b) => a < b ? a * 100000 + b : b * 100000 + a;

  double heat(int a, int b) => rivalryHeat[heatKey(a, b)] ?? 0;

  /// Distance factor: rivalries are mostly local.
  double proximity(School a, School b) {
    final miles = NationalRivals.miles(data, a.homeState, b.homeState);
    if (a.homeState == b.homeState) return 1.5;
    if (miles <= 300) return 1.25;
    if (miles > 700) return 0.75;
    return 1.0;
  }

  /// Adds [amount] (scaled by [proximity]) to the pair's heat.
  void addHeat(int a, int b, double amount, {bool quiet = false}) {
    final sa = schoolById[a], sb = schoolById[b];
    if (sa == null || sb == null || a == b) return;
    // an older save builds its history first (coach moves, realignment and recruiting add heat too)
    ensureRivalryHeat();
    final before = heat(a, b);
    final v = amount * proximity(sa, sb);
    rivalryHeat.update(heatKey(a, b), (h) => h + v, ifAbsent: () => v);
    if (!quiet && (a == userSchoolId || b == userSchoolId)) {
      _heatNotice(a == userSchoolId ? sb : sa, before + v);
    }
  }

  /// Heat levels the user hears about (Notifications) when a rivalry of his school climbs past them.
  static const levels = [
    (brewingAt, 'A rivalry is brewing with'),
    (5.0, 'Your rivalry is heating up with'),
    (redHotAt, 'Your rivalry is red hot with'),
  ];

  static int levelOf(double heat) => levels.where((l) => heat >= l.$1).length;

  /// Each level is announced once; it re-arms only after the rivalry cools 2 below it (offseason).
  void _heatNotice(School other, double after) {
    final key = heatKey(userSchoolId, other.id);
    final level = levelOf(after);
    if (level <= (rivalryNoticed[key] ?? 0)) return;
    rivalryNoticed[key] = level;
    final (at, text) = levels[level - 1];
    // the current national rival is warm every year (rivalry week): only red hot is news
    if (at < redHotAt && other.id == userSchool.nationalRival) return;
    _story(other, '$text ${other.school}.');
  }

  /// Heat from one played game (called as each game is recorded).
  void rivalryGameHeat(PlayedGame g) {
    final v = _gameHeat(
      season: g.season,
      // an NIT meeting heats up like a National Tournament first-round one, whatever the round
      week: isNitGame(g) ? conferenceChampionshipWeek + 1 : g.week,
      home: g.home,
      away: g.away,
      homeScore: g.result.homeScore,
      awayScore: g.result.awayScore,
      homePrestige: g.home.prestige,
      awayPrestige: g.away.prestige,
    );
    if (v > 0) addHeat(g.home.id, g.away.id, v);
  }

  double _gameHeat({
    required int season,
    required int week,
    required School home,
    required School away,
    required int homeScore,
    required int awayScore,
    required int homePrestige,
    required int awayPrestige,
  }) {
    if (conferenceIn(home.id, season) == conferenceIn(away.id, season)) return 0;
    final close = (homeScore - awayScore).abs() <= 5;
    if (week > conferenceChampionshipWeek) {
      return tournamentMeeting + tournamentRound * (week - conferenceChampionshipWeek) + (close ? closeGame : 0);
    }
    if (week > regularSeasonFinaleWeek) return 0;
    final homeWon = homeScore > awayScore;
    var v = close ? closeGame : 0.0;
    if ((homeWon ? awayPrestige - homePrestige : homePrestige - awayPrestige) >= 15) v += upset;
    if (week == rivalryWeekNumber && home.nationalRival == away.id) v += rivalryWeek;
    return v;
  }

  /// A save from before rivalry heat (or a new league): the heat is rebuilt once from every past
  /// season's results (archive included), each season's worth cooled by [decay] per year since, plus
  /// each coach's last move (cooled by his years at the new school). No notifications.
  void ensureRivalryHeat() {
    if (rivalryHeatSeeded) return;
    rivalryHeatSeeded = true;
    // past this season's cooling (week 41) the season just played has cooled once too
    final cooled = userWeek > nationalChampionshipWeek + 1 ? 1 : 0;
    final prestigeThen = {for (final h in schoolHistory) h.school * 10000 + h.season: h.prestigeBefore};
    int prestige(School s, int season) => prestigeThen[s.id * 10000 + season] ?? s.prestige;
    for (final s in schools) {
      for (final r in resultsOf(s.id)) {
        if (r.home != s.id) continue; // each game once
        final away = schoolById[r.away];
        if (away == null) continue;
        final v = _gameHeat(
          season: r.season,
          week: r.nit ? conferenceChampionshipWeek + 1 : r.week, // as rivalryGameHeat does
          home: s,
          away: away,
          homeScore: r.homeScore,
          awayScore: r.awayScore,
          homePrestige: prestige(s, r.season),
          awayPrestige: prestige(away, r.season),
        );
        if (v > 0) addHeat(s.id, away.id, v * math.pow(decay, userSeason - r.season + cooled), quiet: true);
      }
    }
    for (final c in coaches) {
      final path = c.schools.split(',').map(int.tryParse).whereType<int>().toList();
      if (c.schoolid < 0 || path.length < 2 || path.last != c.schoolid || path[path.length - 2] == c.schoolid) continue;
      addHeat(path[path.length - 2], c.schoolid, coachMove * math.pow(decay, c.schoolExperience), quiet: true);
    }
    rivalryHeat.removeWhere((_, v) => v < 1);
    _keepTradition();
  }

  void _keepTradition() {
    for (final s in schools) {
      if (s.nationalRival > s.id) {
        rivalryHeat.update(
          heatKey(s.id, s.nationalRival),
          (v) => v < tradition ? tradition : v,
          ifAbsent: () => tradition,
        );
      }
    }
  }

  /// Schools [s] is heating up with, hottest first (excluding the current national rival).
  List<(School, double)> heatedWith(School s, {double min = brewingAt}) {
    final out = <(School, double)>[];
    rivalryHeat.forEach((k, v) {
      if (v < min) return;
      final a = k ~/ 100000, b = k % 100000;
      if (a != s.id && b != s.id) return;
      final other = schoolById[a == s.id ? b : a];
      if (other == null || other.id == s.nationalRival) return;
      out.add((other, v));
    });
    return out..sort((x, y) => y.$2.compareTo(x.$2));
  }

  /// The heat [a] and [b] need (after the offseason cooling) to become national rivals: [formAt], or
  /// enough to beat either school's current national rivalry (see [_formRivalries]). Infinite for two
  /// schools in the same conference.
  double formsAt(School a, School b) {
    if (a.conference == b.conference) return double.infinity;
    double need(School s) => s.nationalRival < 0 || s.nationalRival == (s == a ? b : a).id
        ? formAt
        : math.max(formAt, heat(s.id, s.nationalRival) * 1.5 + margin);
    return math.max(need(a), need(b));
  }

  /// Every heated out-of-conference pair (both schools), hottest first.
  List<(School, School, double)> hottestPairs({double min = 1}) {
    final out = <(School, School, double)>[];
    rivalryHeat.forEach((k, v) {
      if (v < min) return;
      final a = schoolById[k ~/ 100000], b = schoolById[k % 100000];
      if (a == null || b == null || a.conference == b.conference) return;
      out.add((a, b, v));
    });
    return out..sort((x, y) => y.$3.compareTo(x.$3));
  }

  /// End of season (offseasonRecords, after realignment): heat cools, current national rivals keep
  /// their [tradition], then the hottest pairs may become national rivals. (Games add heat as they
  /// are played: [rivalryGameHeat].)
  void offseasonRivalries() {
    ensureRivalryHeat();
    rivalryHeat.updateAll((_, v) => v * decay);
    rivalryHeat.removeWhere((_, v) => v < 1);
    _keepTradition();
    rivalryNoticed.updateAll((k, n) => levelOf((rivalryHeat[k] ?? 0) + 2) < n ? levelOf((rivalryHeat[k] ?? 0) + 2) : n);
    rivalryNoticed.removeWhere((_, n) => n == 0);
    _formRivalries();
  }

  void _formRivalries() {
    final hot = rivalryHeat.entries.where((e) => e.value >= formAt).toList()
      ..sort((x, y) => y.value.compareTo(x.value));
    var made = 0;
    final touched = <int>{};
    for (final e in hot) {
      if (made >= maxNewPerSeason) break;
      final a = schoolById[e.key ~/ 100000], b = schoolById[e.key % 100000];
      if (a == null || b == null || a.conference == b.conference) continue;
      if (a.nationalRival == b.id || touched.contains(a.id) || touched.contains(b.id)) continue;
      double incumbent(School s) => s.nationalRival >= 0 ? heat(s.id, s.nationalRival) : 0;
      // an existing rivalry only gives way to a clearly hotter one
      bool beats(School s) => s.nationalRival < 0 || e.value >= incumbent(s) * 1.5 + margin;
      if (!beats(a) || !beats(b)) continue;
      final ended = [
        for (final s in [a, b])
          if (schoolById[s.nationalRival] case final old?) (s, old),
      ];
      NationalRivals.set(schoolById, a, b);
      touched.addAll([a.id, b.id]);
      made++;
      final (first, second) = b.id == userSchoolId ? (b, a) : (a, b);
      final who = first.id == userSchoolId
          ? 'You and ${second.school} are'
          : '${first.school} and ${second.school} are';
      final endedText = ended.isEmpty
          ? ''
          : ' It ends ${ended.map((p) => p.$1.id == userSchoolId ? 'your rivalry with ${p.$2.school}' : "${p.$1.school}'s rivalry with ${p.$2.school}").join(' and ')}.';
      _story(first, '$who now national rivals and will meet in rivalry week from ${seasonYear + 1}.$endedText');
    }
  }

  /// Signing day (before the class is cleared at newSeason): a 4-5 star recruit's out-of-conference
  /// runner-up (the school with the most points on him after the winner) resents the winner.
  void recruitingRivalries() {
    for (final r in recruits) {
      if (!r.isCommitted || RecruitFactory.recruitStars(r) < 4) continue;
      final winner = schoolById[r.committed];
      if (winner == null) continue;
      final others = [
        for (final t in targets[r.id] ?? const <Target>[])
          if (t.school != winner.id && t.total > 0) t,
      ]..sort((x, y) => y.total.compareTo(x.total));
      if (others.isEmpty) continue;
      final runnerUp = schoolById[others.first.school];
      if (runnerUp == null || runnerUp.conference == winner.conference) continue;
      addHeat(winner.id, runnerUp.id, recruitBattle);
    }
  }

  void _story(School s, String text) {
    news.add(NewsStory(season: userSeason, week: userWeek, story: text, link: s.id, linktype: 'School'));
    notifications.add(news.length - 1);
  }
}
