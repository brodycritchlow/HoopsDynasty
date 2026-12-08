import '../model/school.dart';
import 'program_type.dart';
import '../util/helpers.dart';

typedef Matchup = ({School home, School away});

/// Port of createNationalSchedule (functions/create.dart @ 0x2b98c0).
///
/// 30 weeks (index 0..29):
///  * 0..13  non-conference: random pairs from different conferences that have not met yet;
///           the home team is drawn from schools with homeGames <= week/2.
///  * 14     rivalry week: national (out-of-conference) rivals, everyone else random non-conference.
///  * 15..28 conference play: each conference pairs every school once, arch rival held back.
///  * 29     arch-rival finale; the school with fewer home games hosts.
class ScheduleFactory {
  ScheduleFactory(this.rng);
  final Rng rng;

  late Map<int, List<School>> _opponents; // every opponent so far
  late Map<int, List<School>> _homeGames; // opponents hosted

  static const buyHostPrestige = 60;
  static const buyGap = 20;

  /// Mid-season tournaments (league/midseason.dart): schedule index of round 1 (week 5) and the rounds.
  static const eventFirstWeek = 4;
  static const eventRounds = 3;
  static bool isEventIndex(int week) => week >= eventFirstWeek && week < eventFirstWeek + eventRounds;

  /// Round 1 of a seeded 8-school field: 1v8, 4v5, 2v7, 3v6 (the better seed listed first).
  static List<(School, School)> eventFirstRound(List<School> f) => [
    (f[0], f[7]),
    (f[3], f[4]),
    (f[1], f[6]),
    (f[2], f[5]),
  ];

  /// Non-conference games hosted and played so far (prestige-based hosting).
  final Map<int, int> _ncHome = {}, _ncGames = {};

  /// Program types for this schedule (home shares and showcase games follow [ProgramType.targets]).
  late ProgramTypes _types;

  /// Neutral-site games made here (schedule index, home id, away id): the mid-season tournaments' first
  /// round, showcase games and the user's neutral picks. The league keeps them (league/midseason.dart).
  final List<(int, int, int)> neutralSites = [];

  /// Neutral showcase games each school still wants (weeks 8-14, after the tournaments).
  final Map<int, int> _showcaseNeed = {};
  static const showcaseWeeks = (first: 7, last: 13);

  void _planShowcases(List<School> schools, Set<int> inEvent) {
    for (final s in schools) {
      final want = _types.of(s).targets.neutral - (inEvent.contains(s.id) ? eventRounds : 0);
      if (want > 0) _showcaseNeed[s.id] = want.clamp(0, 2);
    }
  }

  /// This week's showcases among [pool]: schools still wanting one, best first, each paired with the next
  /// one from another conference it hasn't met. Returns the pairs (better school listed first).
  List<(School, School)> _showcases(List<School> pool) {
    final needy = pool.where((s) => (_showcaseNeed[s.id] ?? 0) > 0).toList()
      ..sort((a, b) => b.prestige.compareTo(a.prestige));
    final out = <(School, School)>[];
    while (needy.length >= 2) {
      final a = needy.removeAt(0);
      final b = needy.where((o) => o.conference != a.conference && !_opponents[a.id]!.contains(o)).firstOrNull;
      if (b == null) continue;
      needy.remove(b);
      _showcaseNeed[a.id] = _showcaseNeed[a.id]! - 1;
      _showcaseNeed[b.id] = _showcaseNeed[b.id]! - 1;
      out.add((a, b));
    }
    return out;
  }

  /// The share of its home-or-away non-conference games [s] hosts (ProgramType.homeShare).
  double homeShareTarget(School s) => _types.of(s).homeShare;

  /// The host of a non-conference game: the school furthest below its [homeShareTarget].
  School _prestigeHost(School a, School b) {
    double need(School s) => homeShareTarget(s) * ((_ncGames[s.id] ?? 0) + 1) - (_ncHome[s.id] ?? 0);
    final na = need(a), nb = need(b);
    if ((na - nb).abs() > 1e-9) return na > nb ? a : b;
    return _homeGames[a.id]!.length <= _homeGames[b.id]!.length ? a : b;
  }

  /// Conference games [s] has hosted (conference venues balance on these alone, so hosting most
  /// non-conference games doesn't push a big program onto the road in conference play).
  int _confHome(School s) => _homeGames[s.id]!.where((o) => o.conference == s.conference).length;

  bool _wantsBuyGame(School host) => host.prestige >= buyHostPrestige && rng.nextInt(3) == 0;
  bool _canVisit(School host, School s) => s.conference != host.conference && !_opponents[host.id]!.contains(s);

  /// [custom]: the user's non-conference opponents for weeks 1-14 (CustomSchedule); [customHome] says
  /// which of them the user hosts (by default the odd weeks, 0-based, as in the original).
  ///
  /// Buy games (not in the original): in a non-conference week a program of prestige [buyHostPrestige]+
  /// hosts a school at least [buyGap] lower a third of the time.
  List<List<Matchup>> create(
    List<School> schools, {
    bool liteMode = false,
    School? user,
    List<School>? custom,
    List<bool>? customHome,
    List<List<School>> events = const [],
    List<bool>? customNeutral,
    Map<String, int>? conferencePrestige,
  }) {
    final weeks = List.generate(30, (_) => <Matchup>[]);
    _opponents = {for (final s in schools) s.id: []};
    _types = ProgramTypes(schools, conferencePrestige: conferencePrestige);
    _homeGames = {for (final s in schools) s.id: []};
    final byConference = <String, List<School>>{};
    for (final s in schools) {
      byConference.putIfAbsent(s.conference, () => []).add(s);
    }
    // the original handled 16-school conferences only; any other universe uses the general schedule
    if (byConference.values.any((c) => c.length != 16)) {
      return _createGeneral(schools, byConference, user: user, custom: custom, customHome: customHome, events: events);
    }

    void add(int week, School home, School away, {bool neutral = false}) {
      if (neutral) {
        weeks[week].add((home: home, away: away));
        _opponents[home.id]!.add(away);
        _opponents[away.id]!.add(home);
        neutralSites.add((week, home.id, away.id));
        return;
      }
      if (home.conference != away.conference) {
        _ncHome[home.id] = (_ncHome[home.id] ?? 0) + 1;
        for (final x in [home, away]) {
          _ncGames[x.id] = (_ncGames[x.id] ?? 0) + 1;
        }
      }
      weeks[week].add((home: home, away: away));
      _opponents[home.id]!.add(away);
      _homeGames[home.id]!.add(away);
      _opponents[away.id]!.add(home);
    }

    bool canHost(School s, int week) => _homeGames[s.id]!.length <= week / 2.0;

    // ---- non-conference weeks
    final inEvent = {
      for (final f in events)
        for (final s in f) s.id,
    };
    for (final f in events) {
      for (final (a, b) in eventFirstRound(f)) {
        add(eventFirstWeek, a, b, neutral: true);
      }
    }
    _planShowcases(schools, inEvent);
    for (var week = 0; week < 14; week++) {
      final pool = [...schools];
      // mid-season tournament weeks: their schools play in the event (later rounds join as they're set)
      if (isEventIndex(week)) pool.removeWhere((s) => inEvent.contains(s.id));
      if (user != null &&
          custom != null &&
          week < custom.length &&
          pool.contains(user) &&
          pool.contains(custom[week])) {
        final opp = custom[week];
        if (customNeutral != null && week < customNeutral.length && customNeutral[week]) {
          add(week, user, opp, neutral: true);
        } else {
          (customHome != null && week < customHome.length ? customHome[week] : week.isOdd)
              ? add(week, user, opp)
              : add(week, opp, user);
        }
        pool
          ..remove(opp)
          ..remove(user);
      }
      if (week >= showcaseWeeks.first && week <= showcaseWeeks.last) {
        for (final (a, b) in _showcases(pool)) {
          add(week, a, b, neutral: true);
          pool
            ..remove(a)
            ..remove(b);
        }
      }
      for (var k = 0, n = pool.length ~/ 2; k < n; k++) {
        final home = rng.randomFromList(pool.where((s) => canHost(s, week))) ?? rng.randomFromList(pool)!;
        pool.remove(home);
        final cupcake = _wantsBuyGame(home)
            ? rng.randomFromList(
                // a cupcake that is not behind on home games, so venues stay balanced
                pool.where((s) => _canVisit(home, s) && home.prestige - s.prestige >= buyGap && !canHost(s, week)),
              )
            : null;
        final away =
            cupcake ??
            rng.randomFromList(
              pool.where((s) => s.conference != home.conference && !_opponents[home.id]!.contains(s)),
            ) ??
            rng.randomFromList(pool)!;
        pool.remove(away);
        // a buy game is the big program's home game; otherwise the venue goes by prestige
        final host = cupcake != null ? home : _prestigeHost(home, away);
        add(week, host, identical(host, home) ? away : home);
      }
    }

    // ---- rivalry week
    {
      const week = 14;
      final rivals = <School>[];
      final others = <School>[];
      for (final s in schools) {
        final hasRival = s.nationalRival >= 0 && (!liteMode || s.nationalRival < 128);
        (hasRival ? rivals : others).add(s);
      }
      for (var k = 0, n = rivals.length ~/ 2; k < n; k++) {
        final a = rng.randomFromList(rivals)!;
        rivals.remove(a);
        final b = rivals.firstWhere((s) => s.id == a.nationalRival);
        rivals.remove(b);
        add(week, a, b);
      }
      others.addAll(rivals); // unmatched rivals (should not happen)
      for (var k = 0, n = others.length ~/ 2; k < n; k++) {
        final home = rng.randomFromList(others)!;
        others.remove(home);
        final away =
            rng.randomFromList(
              others.where(
                (s) =>
                    s.conference != home.conference && !_opponents[home.id]!.contains(s) && s.id != home.nationalRival,
              ),
            ) ??
            rng.randomFromList(others)!;
        others.remove(away);
        add(week, home, away);
      }
    }

    // ---- conference weeks
    for (var week = 15; week < 29; week++) {
      for (final conf in byConference.values) {
        for (final m in _conferenceWeek(conf, week)) {
          add(week, m.home, m.away);
        }
      }
    }

    // ---- arch-rival finale
    {
      const week = 29;
      final pool = [...schools];
      for (var k = 0, n = schools.length ~/ 2; k < n; k++) {
        var a = rng.randomFromList(pool)!;
        pool.remove(a);
        var b = pool.firstWhere((s) => s.conferenceRival == a.id, orElse: () => rng.randomFromList(pool)!);
        pool.remove(b);
        if (_confHome(a) > _confHome(b)) {
          final t = a;
          a = b;
          b = t;
        }
        add(week, a, b);
      }
    }
    return weeks;
  }

  /// createConferenceWeekSchedule: retries up to 5 times when it paints itself into a corner.
  List<Matchup> _conferenceWeek(List<School> conf, int week) {
    for (var attempt = 1; ; attempt++) {
      final pool = [...conf];
      final out = <Matchup>[];
      var stuck = false;
      for (var k = 0, n = conf.length ~/ 2; k < n; k++) {
        final home =
            rng.randomFromList(pool.where((s) => _confHome(s) <= (week - 15) / 2.0)) ?? rng.randomFromList(pool)!;
        pool.remove(home);
        final fresh = pool.where((s) => !_opponents[home.id]!.contains(s) && s.id != home.conferenceRival).toList();
        School away;
        if (fresh.isNotEmpty) {
          away = rng.randomFromList(fresh)!;
        } else {
          if (attempt < 5) {
            stuck = true;
            break;
          }
          away =
              rng.randomFromList(
                pool.where((s) => _opponents[home.id]!.indexOf(s) < 13 && s.id != home.conferenceRival),
              ) ??
              rng.randomFromList(pool)!;
        }
        pool.remove(away);
        out.add((home: home, away: away));
      }
      if (!stuck) return out;
    }
  }

  /// Any universe (conferences of 4-20, odd sizes allowed): each conference plays a full round robin in
  /// the last weeks of the season (its final round is the arch-rival pairings); before that every school
  /// free that week plays a non-conference opponent (week 15: national rivals; weeks 1-14: the user's
  /// custom opponents). An odd school out has a bye.
  List<List<Matchup>> _createGeneral(
    List<School> schools,
    Map<String, List<School>> byConference, {
    School? user,
    List<School>? custom,
    List<bool>? customHome,
    List<List<School>> events = const [],
    List<bool>? customNeutral,
  }) {
    final weeks = List.generate(30, (_) => <Matchup>[]);
    final busy = List.generate(30, (_) => <int>{});
    School fewerHome(School a, School b) =>
        (a.conference == b.conference
            ? _confHome(a) <= _confHome(b)
            : _homeGames[a.id]!.length <= _homeGames[b.id]!.length)
        ? a
        : b;
    void add(int week, School a, School b, {School? host, bool neutral = false}) {
      if (neutral) {
        weeks[week].add((home: a, away: b));
        _opponents[a.id]!.add(b);
        _opponents[b.id]!.add(a);
        neutralSites.add((week, a.id, b.id));
        busy[week]
          ..add(a.id)
          ..add(b.id);
        return;
      }
      // conference games: the school with fewer home games hosts; non-conference: by prestige
      final nonConference = a.conference != b.conference;
      final home = host ?? (nonConference ? _prestigeHost(a, b) : fewerHome(a, b));
      final away = identical(home, a) ? b : a;
      if (nonConference) {
        _ncHome[home.id] = (_ncHome[home.id] ?? 0) + 1;
        for (final x in [a, b]) {
          _ncGames[x.id] = (_ncGames[x.id] ?? 0) + 1;
        }
      }
      weeks[week].add((home: home, away: away));
      _opponents[home.id]!.add(away);
      _homeGames[home.id]!.add(away);
      _opponents[away.id]!.add(home);
      busy[week]
        ..add(home.id)
        ..add(away.id);
    }

    for (final conf in byConference.values) {
      final rounds = _roundRobin(conf);
      final start = 30 - rounds.length;
      for (var i = 0; i < rounds.length; i++) {
        for (final (a, b) in rounds[i]) {
          add(start + i, a, b);
        }
      }
    }

    // mid-season tournaments: round 1 now, the schools kept free for rounds 2 and 3
    for (final f in events) {
      for (final (a, b) in eventFirstRound(f)) {
        add(eventFirstWeek, a, b, neutral: true);
      }
      for (var w = eventFirstWeek + 1; w < eventFirstWeek + eventRounds; w++) {
        busy[w].addAll(f.map((s) => s.id));
      }
    }
    _planShowcases(schools, {
      for (final f in events)
        for (final s in f) s.id,
    });

    for (var week = 0; week < 30; week++) {
      final free = schools.where((s) => !busy[week].contains(s.id)).toList();
      bool isFree(School s) => free.contains(s);
      void pair(School a, School b, {School? host, bool neutral = false}) {
        add(week, a, b, host: host, neutral: neutral);
        free
          ..remove(a)
          ..remove(b);
      }

      if (user != null && custom != null && week < 14 && week < custom.length) {
        final opp = custom[week];
        final userHosts = customHome != null && week < customHome.length ? customHome[week] : null;
        final neutral = customNeutral != null && week < customNeutral.length && customNeutral[week];
        if (isFree(user) && isFree(opp)) {
          pair(user, opp, host: userHosts == null || neutral ? null : (userHosts ? user : opp), neutral: neutral);
        }
      }
      if (week >= showcaseWeeks.first && week <= showcaseWeeks.last) {
        for (final (a, b) in _showcases(free)) {
          pair(a, b, neutral: true);
        }
      }
      if (week == 14) {
        for (final s in [...free]) {
          if (!isFree(s) || s.nationalRival < 0) continue;
          final rival = free.where((o) => o.id == s.nationalRival).firstOrNull;
          if (rival != null) pair(s, rival, host: fewerHome(s, rival)); // rivals trade home games
        }
      }
      rng.shuffleList(free);
      while (free.length >= 2) {
        final a = free.first;
        final cupcake = week < 14 && _wantsBuyGame(a)
            ? free
                  .skip(1)
                  .where(
                    (o) =>
                        _canVisit(a, o) &&
                        a.prestige - o.prestige >= buyGap &&
                        _homeGames[o.id]!.length >= _homeGames[a.id]!.length,
                  )
                  .firstOrNull
            : null;
        if (cupcake != null) {
          pair(a, cupcake, host: a);
          continue;
        }
        final b =
            free.skip(1).where((o) => o.conference != a.conference && !_opponents[a.id]!.contains(o)).firstOrNull ??
            free.skip(1).where((o) => o.conference != a.conference).firstOrNull ??
            free[1];
        pair(a, b);
      }
    }
    return weeks;
  }

  /// A round robin for one conference (circle method), relabelled so its last round pairs each school
  /// with its arch rival; an odd conference gives one school a bye each round.
  List<List<(School, School)>> _roundRobin(List<School> conf) {
    final used = <int>{};
    final pairs = <(School?, School?)>[];
    for (final s in conf) {
      if (used.contains(s.id)) continue;
      final r = conf.where((x) => x.id == s.conferenceRival && x.id != s.id && !used.contains(x.id)).firstOrNull;
      if (r != null && r.conferenceRival == s.id) {
        pairs.add((s, r));
        used
          ..add(s.id)
          ..add(r.id);
      }
    }
    final rest = <School?>[...conf.where((s) => !used.contains(s.id))];
    rng.shuffleList(rest);
    if (rest.length.isOdd) rest.add(null);
    for (var i = 0; i + 1 < rest.length; i += 2) {
      pairs.add((rest[i], rest[i + 1]));
    }
    final m = pairs.length * 2;
    // circle method on 0..m-1: 0 fixed, the rest rotate
    List<(int, int)> roundOf(int r) {
      final arr = [0, for (var i = 0; i < m - 1; i++) 1 + (i + r) % (m - 1)];
      return [for (var i = 0; i < m ~/ 2; i++) (arr[i], arr[m - 1 - i])];
    }

    final rounds = [for (var r = 0; r < m - 1; r++) roundOf(r)];
    // label the last round's pairs as the rival pairs
    final label = List<School?>.filled(m, null);
    final last = rounds.last;
    for (var k = 0; k < last.length; k++) {
      label[last[k].$1] = pairs[k].$1;
      label[last[k].$2] = pairs[k].$2;
    }
    return [
      for (final round in rounds)
        [
          for (final (a, b) in round)
            if (label[a] != null && label[b] != null) (label[a]!, label[b]!),
        ],
    ];
  }
}
