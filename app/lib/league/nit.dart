import 'dart:math' as math;

import '../create/schedule_create.dart';
import '../model/school.dart';
import 'league.dart';

/// The National Invitation Tournament (not in the original): 32 schools that missed the National
/// Tournament, picked at selection the way the real NIT has picked since 2025 - the two best by NET of
/// each of the five strongest conferences ([powerConferences]) get a bid, then the best of the rest by
/// NET. Four brackets seeded 1-8 (an S-curve by NET); the better seed hosts the first three rounds, the
/// semifinals and the championship are on a neutral floor. It runs alongside the National Tournament,
/// weeks 35-39. A universe under 200 schools plays a 16-school NIT (four rounds). The user's school can
/// decline its bid before the first round (the next school by NET takes its place).
extension Nit on League {
  static const firstWeek = conferenceChampionshipWeek + 1;
  static const powerConferences = 5;
  static const perPowerConference = 2;

  int get nitSize => schools.length >= 200 ? 32 : 16;
  int get nitRounds => (math.log(nitSize) / math.ln2).round();
  int get _perBracket => nitSize ~/ 4;

  bool isNitWeek(int week) => week >= firstWeek && week < firstWeek + nitRounds;

  /// The round names, last one "Championship" (16 schools skip the Second Round).
  List<String> get nitRoundNames => [
    'First Round',
    if (nitRounds == 5) 'Second Round',
    'Quarterfinals',
    'Semifinals',
    'Championship',
  ];

  String nitRoundName(int round) => nitRoundNames[round - 1];

  /// Rounds before the semifinals are at the better seed's gym.
  bool _hostedRound(int round) => round <= nitRounds - 2;

  /// The NIT game of [week] between [a] and [b], if it is one (this season).
  bool isNitMatch(int week, int a, int b) {
    if (!isNitWeek(week)) return false;
    final round = week - firstWeek + 1;
    if (nit.length < round) return false;
    return nit[round - 1].any((m) => (m.home.id == a && m.away.id == b) || (m.home.id == b && m.away.id == a));
  }

  /// An NIT game at the better seed's gym (rounds before the semifinals).
  bool isNitHomeGame(int week, int home, int away) =>
      isNitMatch(week, home, away) && _hostedRound(week - firstWeek + 1);

  /// [g] was an NIT game (this season's bracket; earlier seasons by the archive's flag).
  bool isNitGame(PlayedGame g) => g.season == userSeason && isNitMatch(g.week, g.home.id, g.away.id);

  /// This week's NIT games.
  List<Matchup> nitGames(int week) {
    if (!isNitWeek(week)) return const [];
    final round = week - firstWeek + 1;
    return nit.length >= round ? nit[round - 1] : const [];
  }

  /// [school]'s NIT game label for [week] ("NIT First Round"), or null.
  String? nitGameLabel(int school, int week) {
    final round = week - firstWeek + 1;
    if (!isNitWeek(week) || nit.length < round) return null;
    if (!nit[round - 1].any((m) => m.home.id == school || m.away.id == school)) return null;
    return 'NIT ${nitRoundName(round)}';
  }

  bool get userInNit => nitSeeds.containsKey(userSchoolId);

  /// Week 35 with the First Four still to play and the user's NIT first-round game waiting behind it: the
  /// user plays (or sims) his own game and the First Four is simulated just before it.
  bool get userNitGameAfterFirstFour =>
      firstFourPending && firstFourOf(userSchoolId) == null && nitGameLabel(userSchoolId, userWeek) != null;

  /// Plays the First Four first when [userNitGameAfterFirstFour], so the next simWeek plays the user's game.
  void clearFirstFourForNit() {
    if (userNitGameAfterFirstFour) simWeek();
  }

  /// The user can still turn the bid down: invited, and the first round not played yet.
  bool get canDeclineNit =>
      userInNit && nit.length == 1 && userWeek == firstWeek && playedGame(userSchoolId, firstWeek) == null;

  /// The NIT bracket a school is in (0-3), by its place in round 1.
  int? nitBracketOf(int school) {
    if (nit.isEmpty) return null;
    final perBracketGames = _perBracket ~/ 2;
    final i = nit.first.indexWhere((m) => m.home.id == school || m.away.id == school);
    return i < 0 ? null : i ~/ perBracketGames;
  }

  /// A bracket's name: its 1 seed's school ("Durham Bracket").
  String nitBracketName(int bracket) {
    final perBracketGames = _perBracket ~/ 2;
    final first = nit.isEmpty ? null : nit.first[bracket * perBracketGames];
    return first == null ? 'Bracket ${bracket + 1}' : '${first.home.school} Bracket';
  }

  // ------------------------------------------------------------------------------------- selection

  /// The field, best first: the power conferences' two best by NET outside the National Tournament,
  /// then the rest by NET. [skip]: schools that may not be picked (the NCAA field, a declined bid).
  List<School> selectNit(Set<int> skip) {
    final pool = schools.where((s) => !skip.contains(s.id)).toList()
      ..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    final power = ([
      ...conferences,
    ]..sort((a, b) => b.prestige.compareTo(a.prestige))).take(powerConferences).map((c) => c.name).toSet();
    final picked = <School>[];
    for (final c in power) {
      picked.addAll(pool.where((s) => s.conference == c).take(perPowerConference));
    }
    for (final s in pool) {
      if (picked.length >= nitSize) break;
      if (!picked.contains(s)) picked.add(s);
    }
    return (picked.take(nitSize).toList()..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking)));
  }

  /// The order of seeds in a bracket's first round: 1-8, 4-5, 2-7, 3-6 (winners of neighbouring games meet,
  /// so the 1 seed's side meets the 2 seed's only in the bracket final).
  static List<int> seedOrder(int n) {
    var order = [1];
    while (order.length < n) {
      final size = order.length * 2;
      order = [
        for (final s in order) ...[s, size + 1 - s],
      ];
    }
    return order;
  }

  /// Selection (after the National Tournament's): seeds by an S-curve over four brackets, round 1 at the
  /// better seed's gym; news for the field and the user's invitation.
  void buildNit() {
    nit.clear();
    nitSeeds.clear();
    final ncaa = {
      for (final m in nationalTournament.isEmpty ? const <Matchup>[] : nationalTournament.first) ...[
        m.home.id,
        m.away.id,
      ],
      for (final m in firstFour) ...[m.home.id, m.away.id],
    };
    if (ncaa.isEmpty || schools.length < ncaa.length + nitSize) return;
    final field = selectNit(ncaa);
    final brackets = List.generate(4, (_) => <int, School>{});
    for (var i = 0; i < field.length; i++) {
      final line = i ~/ 4, pos = i % 4;
      final b = line.isEven ? pos : 3 - pos;
      brackets[b][line + 1] = field[i];
      nitSeeds[field[i].id] = line + 1;
    }
    final order = seedOrder(_perBracket);
    nit.add([
      for (final b in brackets)
        for (var i = 0; i < order.length; i += 2) (home: b[order[i]]!, away: b[order[i + 1]]!),
    ]);
    news.add(
      NewsStory(
        season: userSeason,
        week: userWeek,
        story: 'The NIT field is set: ${[for (final b in brackets) b[1]!.school].join(', ')} are the 1 seeds.',
        link: brackets.first[1]!.id,
        linktype: 'School',
      ),
    );
    if (userInNit) {
      _nitNews(
        'You have accepted a bid to the NIT as a ${nitSeeds[userSchoolId]} seed. '
        'You can still decline it on the NIT bracket before the first round.',
      );
      notifications.add(news.length - 1);
    }
  }

  /// The user turns the bid down: the best school by NET not in either field takes the same seed.
  void declineNit() {
    if (!canDeclineNit) return;
    final me = userSchool;
    final seed = nitSeeds.remove(me.id)!;
    final taken = {
      ...nitSeeds.keys,
      me.id,
      for (final m in nationalTournament.first) ...[m.home.id, m.away.id],
      for (final m in firstFour) ...[m.home.id, m.away.id],
    };
    final next = ([
      ...schools,
    ]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking))).firstWhere((s) => !taken.contains(s.id));
    nitSeeds[next.id] = seed;
    final round = nit.first;
    for (var i = 0; i < round.length; i++) {
      final m = round[i];
      if (m.home.id == me.id) round[i] = (home: next, away: m.away);
      if (m.away.id == me.id) round[i] = (home: m.home, away: next);
    }
    _nitNews('You declined your NIT bid. ${next.school} takes your place as a $seed seed.');
  }

  /// After an NIT round: winners of neighbouring games meet (the better seed at home while games are
  /// hosted); after the championship, the champion's news.
  void advanceNit(int week) {
    final round = week - firstWeek + 1;
    if (!isNitWeek(week) || nit.length != round) return;
    final winners = <School>[];
    for (final m in nit[round - 1]) {
      final g = playedGame(m.home.id, week);
      if (g == null) return;
      winners.add(g.result.winner);
      if (g.involves(userSchoolId)) {
        final r = g.result;
        final ws = r.homeWon ? r.homeScore : r.awayScore, ls = r.homeWon ? r.awayScore : r.homeScore;
        final opp = g.home.id == userSchoolId ? g.away : g.home;
        if (!g.wonBy(userSchoolId)) {
          _nitNews('You were eliminated from the NIT by ${opp.school}, $ls-$ws.');
        } else if (round == nitRounds) {
          _nitNews('You won the NIT! You beat ${opp.school} $ws-$ls in the championship.');
          notifications.add(news.length - 1);
        }
      }
    }
    if (round == nitRounds) {
      final champ = winners.single;
      if (champ.id != userSchoolId) {
        news.add(
          NewsStory(
            season: userSeason,
            week: week,
            story: '${champ.school} wins the NIT.',
            link: champ.id,
            linktype: 'School',
          ),
        );
        notifications.add(news.length - 1);
      }
      return;
    }
    School better(School a, School b) {
      final sa = nitSeeds[a.id] ?? 99, sb = nitSeeds[b.id] ?? 99;
      if (sa != sb) return sa < sb ? a : b;
      return a.nationalRanking <= b.nationalRanking ? a : b;
    }

    nit.add([
      for (var i = 0; i + 1 < winners.length; i += 2)
        if (better(winners[i], winners[i + 1]) == winners[i])
          (home: winners[i], away: winners[i + 1])
        else
          (home: winners[i + 1], away: winners[i]),
    ]);
  }

  /// The NIT finish of [s] this season: 0 not in it, 1.. the round of its last NIT game, rounds + 1 champion.
  int nitResult(School s) {
    if (!nitSeeds.containsKey(s.id)) return 0;
    var last = 0;
    var won = false;
    for (var r = 1; r <= nit.length; r++) {
      final g = playedGame(s.id, firstWeek + r - 1);
      if (g == null || !isNitGame(g)) continue;
      last = r;
      won = g.wonBy(s.id);
    }
    return last == nitRounds && won ? nitRounds + 1 : last;
  }

  void _nitNews(String text) =>
      news.add(NewsStory(season: userSeason, week: userWeek, story: text, link: userSchoolId, linktype: 'School'));
}

/// An NIT finish as text ("NIT Quarterfinals", "NIT Champions"), for a history row's [result] (0 none).
String nitResultName(int result, {int rounds = 5}) {
  if (result <= 0) return '';
  if (result > rounds) return 'NIT Champions';
  final names = ['First Round', if (rounds == 5) 'Second Round', 'Quarterfinals', 'Semifinals', 'Championship'];
  return 'NIT ${names[result - 1]}';
}

/// An archived NIT game's round name from its week ("NIT Quarterfinals"); [rounds] 5 for a 32-school NIT.
String nitWeekName(int week, {int rounds = 5}) {
  final names = ['First Round', if (rounds == 5) 'Second Round', 'Quarterfinals', 'Semifinals', 'Championship'];
  final r = week - Nit.firstWeek;
  return 'NIT ${r >= 0 && r < names.length ? names[r] : 'Game'}';
}
