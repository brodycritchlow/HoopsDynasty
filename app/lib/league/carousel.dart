import 'dart:math' as math;

import 'legacy.dart';
import '../create/league_create.dart';
import '../model/coach.dart';
import '../model/school.dart';
import '../util/helpers.dart';
import 'history.dart';
import 'archive.dart';
import 'league.dart';
import 'offseason.dart';
import 'rankings.dart';
import 'realignment.dart';
import 'rivalry_heat.dart';

/// The coaching carousel's week (CarouselState): who retires, is fired, goes to the NBA, sits on the
/// hot seat, and which jobs are open; plus the user's applications.
class CarouselWeek {
  CarouselWeek({
    required this.vacancies,
    required this.fired,
    required this.hotSeat,
    required this.coolSeat,
    required this.retired,
    required this.nba,
    required this.userFired,
    required this.chances,
  });

  final List<int> vacancies; // school ids
  final List<int> fired, hotSeat, coolSeat, retired, nba; // coach ids
  bool userFired;
  final Map<int, int> chances; // school id -> the user's chance (0..100)
  final Set<int> applied = {}; // schools that turned the user down
  int? offer; // a school that offered the user its job (waiting for Accept / Decline)

  /// The user retired and is a new coach in the same universe, looking for a first job.
  bool newCoach = false;

  Map<String, dynamic> toJson() => {
    'vacancies': vacancies,
    'fired': fired,
    'hotSeat': hotSeat,
    'coolSeat': coolSeat,
    'retired': retired,
    'nba': nba,
    'userFired': userFired,
    'chances': {for (final e in chances.entries) '${e.key}': e.value},
    'applied': applied.toList(),
    'offer': offer,
    'newCoach': newCoach,
  };

  factory CarouselWeek.fromJson(Map<String, dynamic> j) =>
      CarouselWeek(
          vacancies: List<int>.from(j['vacancies'] as List),
          fired: List<int>.from(j['fired'] as List),
          hotSeat: List<int>.from(j['hotSeat'] as List),
          coolSeat: List<int>.from(j['coolSeat'] as List),
          retired: List<int>.from(j['retired'] as List),
          nba: List<int>.from(j['nba'] as List),
          userFired: j['userFired'] as bool,
          chances: {for (final e in (j['chances'] as Map).entries) int.parse(e.key as String): e.value as int},
        )
        ..applied.addAll(List<int>.from(j['applied'] as List))
        ..offer = j['offer'] as int?
        ..newCoach = (j['newCoach'] as bool?) ?? false;
}

/// Coaching changes (functions/school.dart coachFired / coachHotSeated / coachCoolSeated / coachRetired /
/// coachNBA / getCoachingChanges, functions/general.dart coachHireRating / coachNBARating, CarouselState in
/// main.dart). Read at week 43, after the coach update; this season's records are still in place.
extension Carousel on League {
  /// This school's history rows during [c]'s tenure, oldest first.
  List<SchoolSeason> _tenure(Coach c) {
    final rows = historyOf(c.schoolid);
    final start = math.max(rows.length - c.schoolExperience - 1, 0);
    return rows.sublist(start);
  }

  /// coachMomentum: this season's wins against the last seasons of the tenure (average of three gaps).
  int coachMomentum(Coach c) {
    if (c.schoolid < 0) return 0;
    final s = schoolById[c.schoolid]!;
    final rows = _tenure(c)..sort((a, b) => b.season.compareTo(a.season));
    if (rows.isEmpty) return 0;
    if (rows.length < 2) return s.ssnw - rows[0].wins;
    return (((s.ssnw - rows[0].wins) + (s.ssnw - rows[1].wins) + (s.ssnw - rows.last.wins)) / 3).round();
  }

  /// coachImprovement: wins never went down during the tenure.
  bool coachImprovement(Coach c) {
    var prev = 0;
    for (final h in _tenure(c)) {
      if (h.wins < prev) return false;
      prev = h.wins;
    }
    return true;
  }

  /// coachStagnation: three+ years in, and every season had fewer wins than bind(years, 0, 20).
  bool coachStagnation(Coach c) {
    if (c.schoolid < 0 || c.schoolExperience < 3) return false;
    final rows = historyOf(c.schoolid);
    final tenure = rows.sublist(math.max(rows.length - c.schoolExperience, 0));
    return tenure.length > 1 && tenure.every((h) => h.wins < bind(c.schoolExperience, 0, 20));
  }

  /// coachTournamentMiss: five+ years in, the last (up to) five seasons all without a tournament
  /// bid, in a conference of prestige 50+.
  bool coachTournamentMiss(Coach c) {
    if (c.schoolid < 0 || c.schoolExperience < 5) return false;
    final rows = historyOf(c.schoolid).reversed.where((h) => h.coach == c.id).toList();
    final last = rows.take(5).toList();
    return last.length > 1 && last.every((h) => h.round == 0) && conferencePrestige(schoolById[c.schoolid]!) >= 50;
  }

  /// The coach's record against his school's rivals (the conference arch rival and the national rival)
  /// over his tenure there (not in the original, which ignored rivalry games).
  ({int wins, int losses}) rivalryRecord(Coach c) {
    var w = 0, l = 0;
    for (final (won, _) in _rivalryGames(c)) {
      won ? w++ : l++;
    }
    return (wins: w, losses: l);
  }

  /// How much a rivalry game counts: a regular-season game 1, a conference tournament game
  /// [conferenceTournamentRivalryWeight], a National Tournament game (First Four included)
  /// [nationalTournamentRivalryWeight]. Losing to a rival when the season is on the line stings more.
  static const conferenceTournamentRivalryWeight = 3;
  static const nationalTournamentRivalryWeight = 4;
  static int rivalryWeight(int week) => week > conferenceChampionshipWeek
      ? nationalTournamentRivalryWeight
      : week > regularSeasonFinaleWeek
      ? conferenceTournamentRivalryWeight
      : 1;

  /// The rivalry record with postseason games weighted ([rivalryWeight]).
  ({int wins, int losses}) weightedRivalryRecord(Coach c) {
    var w = 0, l = 0;
    for (final (won, week) in _rivalryGames(c)) {
      won ? w += rivalryWeight(week) : l += rivalryWeight(week);
    }
    return (wins: w, losses: l);
  }

  /// (won, week) of every game against the rivals over the coach's tenure.
  Iterable<(bool, int)> _rivalryGames(Coach c) sync* {
    if (c.schoolid < 0) return;
    final s = schoolById[c.schoolid]!;
    final rivals = {s.conferenceRival, s.nationalRival}..removeWhere((id) => id < 0 || id == s.id);
    if (rivals.isEmpty) return;
    final seasons = {
      for (final h in historyOf(s.id))
        if (h.coach == c.id) h.season,
      userSeason,
    };
    for (final g in resultsOf(s.id, seasons: seasons)) {
      // an NIT game weighs like a conference tournament game, not a National Tournament one
      if (rivals.contains(g.opponentOf(s.id))) yield (g.wonBy(s.id), g.nit ? regularSeasonFinaleWeek + 1 : g.week);
    }
  }

  /// This season's postseason game [s] lost to a rival, if any: (rival, 'National Tournament',
  /// '`conference` Tournament' or 'NIT').
  (School, String)? rivalElimination(School s) {
    final rivals = {s.conferenceRival, s.nationalRival}..removeWhere((id) => id < 0 || id == s.id);
    for (final g in resultsOf(s.id, seasons: {userSeason})) {
      if (g.week <= regularSeasonFinaleWeek || g.wonBy(s.id)) continue;
      final opp = g.opponentOf(s.id);
      if (!rivals.contains(opp)) continue;
      final event = g.nit
          ? 'NIT'
          : g.week > conferenceChampionshipWeek
          ? 'National Tournament'
          : '${conferenceIn(s.id, userSeason)} Tournament';
      return (schoolById[opp]!, event);
    }
    return null;
  }

  /// Rivalry pressure on the fire rating: 25 a net (weighted) loss to the rivals over the tenure, at
  /// most ±300. A National Tournament loss to a rival is -100, a conference tournament one -75.
  int rivalryPressure(Coach c) {
    final r = weightedRivalryRecord(c);
    return bind((r.wins - r.losses) * 25, -300, 300).toInt();
  }

  /// Three+ years in and 25% or less of 6+ (weighted) rivalry games won (a 25-win season excuses it).
  bool coachLosingRivalry(Coach c) {
    if (c.schoolid < 0 || c.schoolExperience < 3) return false;
    final r = weightedRivalryRecord(c);
    final g = r.wins + r.losses;
    return g >= 6 && r.wins * 4 <= g && schoolById[c.schoolid]!.ssnw < 25;
  }

  /// The user's job security (not in the original, which only said so at the carousel): the carousel's
  /// own rules applied to the season so far. [level] 0 secure, 1 stable, 2 warm seat (heading to the hot
  /// seat), 3 hot seat, 4 gone (fired if the season ended today); [reasons] says why.
  ({int level, String label, List<String> reasons}) jobSecurity() {
    final c = userCoach;
    if (c.schoolid < 0) return (level: 1, label: 'Between Jobs', reasons: const []);
    final s = schoolById[c.schoolid]!;
    final reasons = <String>[];
    if (c.hotseat) reasons.add('On the hot seat since last season');
    if (coachImprovement(c) && c.schoolExperience > 0) reasons.add('Wins up every year: the AD is patient');
    if (coachStagnation(c)) reasons.add('Three+ years without enough wins');
    if (coachTournamentMiss(c)) reasons.add('No National Tournament in five years');
    final r = rivalryRecord(c);
    if (r.wins + r.losses > 0) {
      final rival = schoolById[s.conferenceRival]?.school ?? 'rivals';
      reasons.add(
        'Rivalry record ${r.wins}-${r.losses} (vs $rival and the national rival)'
        '${coachLosingRivalry(c) ? ': the boosters are restless' : ''}',
      );
    }
    final out = rivalElimination(s);
    if (out != null) reasons.add('Knocked out of the ${out.$2} by ${out.$1.school}');
    final rating = coachFireRating(c);
    final games = s.ssnw + s.ssnl;
    if (games > 0) {
      reasons.add(
        rating > 200
            ? 'Beating expectations this season'
            : rating > -100
            ? 'Meeting expectations this season'
            : 'Falling short of expectations this season',
      );
    }
    final early = games < 8 && userWeek <= regularSeasonFinaleWeek;
    if (!early && coachFired(c)) {
      return (level: 4, label: "You're Gone", reasons: ['Fired if the season ended today', ...reasons]);
    }
    if (c.hotseat) {
      final cooling = !early && coachCoolSeated(c);
      return (level: 3, label: cooling ? 'Hot Seat (cooling)' : 'Hot Seat', reasons: reasons);
    }
    if (!early && coachHotSeated(c)) return (level: 2, label: 'Warm Seat', reasons: reasons);
    if (rating > 200 || coachImprovement(c)) return (level: 0, label: 'Secure', reasons: reasons);
    return (level: 1, label: 'Stable', reasons: reasons);
  }

  /// coachFireRating: results against expectations; -100 a season on the hot seat; plus the rivalry
  /// pressure (not in the original).
  int coachFireRating(Coach c) {
    if (c.schoolid < 0) return 0;
    final s = schoolById[c.schoolid]!;
    final g = s.ssnw + s.ssnl;
    final ip = c.initialPrestige;
    final v =
        s.ssnw * s.ssnw * 100000 / bind(g * g, 1, 1000000) / s.overall +
        (s.initialNationalRanking - s.nationalRanking) * 150 / (ip + 50) +
        (s.initialConferenceRanking - s.conferenceRanking) * 100 / (ip + 50) +
        (s.prestige - ip) * 20 +
        10 * coachMomentum(c) +
        rivalryPressure(c);
    return (v - 100 * (c.hotseat ? 1 : 0)) ~/ 1;
  }

  /// In the National Tournament (First Four included; the NIT doesn't count).
  bool _inTournament(int school) =>
      firstFourOf(school) != null ||
      (nationalTournament.isNotEmpty &&
          nationalTournament.first.any((m) => m.home.id == school || m.away.id == school));

  /// coachFired.
  bool coachFired(Coach c) {
    if (c.schoolid < 0) return false;
    if (_inTournament(c.schoolid) || coachImprovement(c)) return false;
    final s = schoolById[c.schoolid]!;
    if (coachFireRating(c) > -100 && !coachStagnation(c) && !coachTournamentMiss(c) && !coachLosingRivalry(c)) {
      return false;
    }
    final momentum = coachMomentum(c) / math.max(c.schoolExperience, 1);
    return momentum < 0.5 && c.schoolExperience > 2 && c.hotseat && s.conferenceRanking >= 8 && s.ssnw < 20;
  }

  /// coachHotSeated.
  bool coachHotSeated(Coach c) {
    if (c.schoolid < 0 || coachImprovement(c)) return false;
    if (coachStagnation(c) || coachTournamentMiss(c) || coachLosingRivalry(c)) return true;
    final s = schoolById[c.schoolid]!;
    if (coachFireRating(c) > -100) return false;
    if (c.schoolExperience <= 1 && c.hotseat) return false;
    return s.conferenceRanking >= 8 && s.ssnw <= 22;
  }

  /// coachCoolSeated: off the hot seat after a good year.
  bool coachCoolSeated(Coach c) {
    if (c.schoolid < 0) return false;
    final s = schoolById[c.schoolid]!;
    final good = coachFireRating(c) > 200 || s.conferenceRanking <= 4 || s.ssnw > 24;
    return good && c.hotseat;
  }

  /// coachRetired: computer coaches at 65 + rand(5) + rand(5); the user at 75 unless Unlimited Age.
  bool coachRetired(Coach c) {
    if (c.id == userCoach.id) return !options.unlimitedAge && c.age >= 75;
    return c.age >= rng.nextInt(5) + rng.nextInt(5) + 65;
  }

  /// coachNBARating.
  int coachNBARating(Coach c) {
    final s = schoolById[c.schoolid]!;
    final pr = programRating(s);
    final exp = math.max(c.careerExperience, 1);
    final ratings = average([c.off, c.def, c.dev, c.rec]);
    final honours =
        c.tournamentAppearances * 10 + c.conferenceTitles * 20 + c.finalFours * 20 + c.nationalTitles * 30 / exp * 100;
    final v =
        2 * c.wins / exp +
        (s.prestige - c.initialPrestige) +
        ratings +
        pr / 2.0 +
        honours -
        c.age / 5 -
        c.schoolExperience * pr / 30 -
        pr * pr / 100;
    return v.round();
  }

  /// coachNBA: a strong coach, 4-10 years in, 55 or younger (never the user).
  bool coachNBA(Coach c) =>
      c.id != userCoach.id &&
      coachNBARating(c) >= 240 &&
      c.schoolExperience <= 10 &&
      c.schoolExperience > 3 &&
      c.age <= 55;

  /// coachHireRating: ratings, winning, program, prestige gained, honours, age, momentum.
  double coachHireRating(Coach c) {
    final s = c.schoolid >= 0 ? schoolById[c.schoolid]! : null;
    final ratings = average([c.off, c.def, c.dev, c.rec]).toDouble();
    final g = math.max(c.wins + c.losses, 1);
    var v = ratings + ratings * 0.3 + (c.wins / g - 0.5) / 0.5 * 200 * 0.3;
    final program = s != null ? programRating(s) : 0;
    final fired = coachFired(c);
    v += program * 0.2 * (fired ? 1 : 2);
    v += ((s?.prestige ?? 15) - c.initialPrestige) / 40 * 100.0 * 0.7;
    v += (c.tournamentAppearances * 10 + c.conferenceTitles * 20 + c.finalFours * 20 + c.nationalTitles * 50) * 0.1;
    v += (75 - c.age) / 45 * 100.0 * 0.2;
    v += coachMomentum(c) / 30 * 100.0 * 0.2;
    return v;
  }

  /// biasHireRating: + 15 for the school's home state, + 10 for a pipeline state, + (current school
  /// prestige - this school's prestige) / 5.
  double biasHireRating(Coach c, School target) => _biasHireRating(c, target, coachHireRating(c));

  double _biasHireRating(Coach c, School target, double rating) {
    final home = c.schoolid >= 0 ? schoolById[c.schoolid]!.homeState : '';
    final pipes = c.schoolid >= 0 ? schoolById[c.schoolid]!.pipelineStates : const <String>[];
    final from = c.schoolid >= 0 ? schoolById[c.schoolid]!.prestige : 30;
    return rating +
        (target.homeState == home ? 15 : 0) +
        (pipes.contains(target.homeState) ? 10 : 0) +
        (from - target.prestige) / 5.0;
  }

  /// Would [c] take [target]'s job? (a step up of 10+ program points, three years in, or just fired)
  bool _wouldMove(Coach c, School target, Set<int> firedIds) {
    if (c.schoolid == target.id || c.id == userCoach.id) return false;
    if (firedIds.contains(c.id)) return true;
    if (c.schoolid < 0) return false;
    final from = schoolById[c.schoolid]!;
    return programRating(from) + 10 <= programRating(target) && c.schoolExperience >= 3;
  }

  /// getCoachingChanges + CarouselState.initState: the week's changes and the user's job chances.
  void openCarousel() {
    final vacancies = <School>[],
        fired = <Coach>[],
        hot = <Coach>[],
        cool = <Coach>[],
        retired = <Coach>[],
        nba = <Coach>[];
    for (final c in coaches) {
      if (c.schoolid < 0) continue;
      // the user's retirement is offered on Coach Progress / New Coach, not decided here
      if (c.userCoach != 1 && coachRetired(c)) {
        retired.add(c);
        vacancies.add(schoolById[c.schoolid]!);
      } else if (coachFired(c)) {
        fired.add(c);
        vacancies.add(schoolById[c.schoolid]!);
      } else if (coachHotSeated(c)) {
        hot.add(c);
      } else if (coachNBA(c)) {
        nba.add(c);
        vacancies.add(schoolById[c.schoolid]!);
      } else if (coachCoolSeated(c)) {
        cool.add(c);
      }
    }
    vacancies.sort((a, b) => programRating(b).compareTo(programRating(a)));
    final userFired = fired.contains(userCoach);
    final week = CarouselWeek(
      vacancies: [for (final s in vacancies) s.id],
      fired: [for (final c in fired) c.id],
      hotSeat: [for (final c in hot) c.id],
      coolSeat: [for (final c in cool) c.id],
      retired: [for (final c in retired) c.id],
      nba: [for (final c in nba) c.id],
      userFired: userFired,
      chances: {},
    );
    carousel = week;
    computeJobChances();
  }

  /// _applyProbability, normalised so the best open job reads 100 (CarouselState.initState).
  void computeJobChances() {
    final week = carousel!;
    final firedIds = week.fired.toSet();
    final raw = <int, int>{};
    // Only the number of candidates ahead of the user matters. Compute each coach's expensive
    // career rating once, rather than recalculating it inside a sort for every vacancy.
    final ratings = <int, double>{};
    double rating(Coach c, School target) =>
        _biasHireRating(c, target, ratings.putIfAbsent(c.id, () => coachHireRating(c)));
    for (final id in week.vacancies) {
      final target = schoolById[id]!;
      if (id == userSchoolId && !week.userFired) continue;
      if (week.userFired) {
        raw[id] = bind((55 - programRating(target)) * 4, 0, 100);
        continue;
      }
      final pool = [
        for (final c in coaches)
          if (_wouldMove(c, target, firedIds)) c,
      ];
      final mine = rating(userCoach, target);
      final rank = math.min(pool.where((c) => rating(c, target) > mine).length, 10);
      var p = ((10 - rank) * (10 - rank) * (10 - rank) * (10 - rank) / 100).round();
      final me = userSchool;
      if (me.prestige + 15 > target.prestige) p += me.prestige - target.prestige;
      if (me.prestige + 15 < target.prestige) p -= target.prestige - me.prestige;
      if (programRating(me) + 15 <= programRating(target) && rank > 5) p = 0;
      raw[id] = math.max(p, 0);
    }
    final best = raw.values.fold<int>(1, math.max);
    week.chances
      ..clear()
      ..addAll({for (final e in raw.entries) e.key: week.userFired ? e.value : (100 * e.value / best).round()});
  }

  /// Retire (CoachProgress) or retirement at 75 (NewCoach "Retire"): the user's coach retires — his
  /// school opens up and no school will hire him again — and [setup] starts as a new coach in the same
  /// universe, without a job until he accepts an offer in the carousel.
  void retireUser(UserCoachSetup setup) {
    final week = carousel!;
    userUpgradeSpent.clear(); // the points were the old coach's
    final old = userCoach..userCoach = 0;
    if (!week.retired.contains(old.id)) week.retired.add(old.id);
    week.fired.remove(old.id);
    if (!week.vacancies.contains(old.schoolid)) week.vacancies.add(old.schoolid);
    final school = schoolById[old.schoolid]!;
    final c = LeagueFactory(
      data,
      rng,
    ).createCoachInit(school, coaches.fold<int>(0, (a, c) => math.max(a, c.id)) + 1, rng.randomFromList(schools)!.id);
    setup.applyTo(c, school);
    c
      ..userCoach = 1
      ..schoolid = -1
      ..schools = ''
      ..wins = 0
      ..losses = 0
      ..conferenceTitles = 0
      ..nationalTitles = 0
      ..tournamentAppearances = 0
      ..finalFours = 0;
    coaches.add(c);
    userCoachIds
      ..add(old.id)
      ..add(c.id);
    week
      ..userFired = true
      ..newCoach = true
      ..offer = null
      ..applied.clear();
    computeJobChances();
  }

  /// _applyForJob: rand(100) <= chance gives an offer; a school that says no won't be asked again.
  bool applyForJob(int school) {
    final week = carousel!;
    if (week.applied.contains(school) || !week.chances.containsKey(school)) return false;
    if (rng.nextInt(100) <= week.chances[school]!) {
      week.offer = school;
      return true;
    }
    week.applied.add(school);
    return false;
  }

  void declineOffer() {
    final week = carousel!;
    if (week.offer != null) week.applied.add(week.offer!);
    week.offer = null;
  }

  /// _hired: the user moves to the new school; the old one becomes a vacancy.
  void acceptOffer() {
    final week = carousel!;
    final id = week.offer;
    if (id == null) return;
    final target = schoolById[id]!;
    final me = userCoach;
    final old = week.userFired ? null : schoolById[me.schoolid];
    _news(
      old == null ? '${target.school} hires ${me.name}.' : '${target.school} hires ${me.name} away from ${old.school}.',
      me.id,
    );
    week.vacancies.remove(id);
    if (old != null) week.vacancies.add(old.id);
    week.fired.remove(me.id);
    week.userFired = false;
    // hired away (not fired): some of his players there may want to follow him (startRetention)
    userFormerSchoolId = old?.id ?? -1;
    _move(me, target);
    userSchoolId = id;
    week.offer = null;
    week.chances.clear();
  }

  void _move(Coach c, School target) {
    // leaving one school for another starts bad blood between them (no notice for the user's own move: it
    // would read "a rivalry is brewing with" the school the user just joined)
    if (c.schoolid >= 0) addHeat(c.schoolid, target.id, RivalryHeat.coachMove, quiet: c.userCoach == 1);
    // a coach leaving another school frees it
    c
      ..schoolid = target.id
      ..initialPrestige = target.prestige
      ..hotseat = false
      ..schoolExperience = 0
      ..schools = c.schools.isEmpty ? '${target.id}' : '${c.schools},${target.id}';
    // the departing coach (retired / fired / NBA) still lists the school until the carousel runs:
    // the coach who just moved in is the school's coach
    coachBySchool = {
      for (final x in coaches)
        if (x.schoolid >= 0) x.schoolid: x,
    };
    coachBySchool[target.id] = c;
  }

  void _news(String story, int link) =>
      news.add(NewsStory(season: userSeason, week: userWeek, story: story, link: link, linktype: 'Coach'));

  /// CarouselState.advance: NBA departures and retirements make the news; hot seats are set and
  /// cleared; fired coaches lose their jobs; then every open job is filled, best program first, by the
  /// coach who rates highest for it among those who would move (whose own school then opens up), or by a
  /// new coach (an assistant 2 in 3, otherwise a high-school coach).
  void advanceCarousel() {
    final week = carousel;
    if (week == null) return;
    final byId = {for (final c in coaches) c.id: c};
    final factory = LeagueFactory(data, rng);
    final teams = [...data.nbaTeams];
    for (final id in week.nba) {
      final c = byId[id]!;
      _news("${schoolById[c.schoolid]!.school}'s ${c.name} departing for ${rng.randomFromList(teams)}.", c.id);
      c.schoolid = -1;
      coaches.remove(c);
    }
    for (final id in week.retired) {
      final c = byId[id];
      if (c == null || c.id == userCoach.id) continue;
      _news(
        '${c.name} retiring from ${schoolById[c.schoolid]!.school}, leaving with a career record of '
        '${c.wins}-${c.losses}.',
        c.id,
      );
      c.schoolid = -1;
      coaches.remove(c);
    }
    for (final id in week.hotSeat) {
      byId[id]?.hotseat = true;
    }
    // the user hears when the rivalry is what put him there
    final me = userCoach;
    if (week.hotSeat.contains(me.id) && me.schoolid >= 0) {
      final school = schoolById[me.schoolid]!;
      final out = rivalElimination(school);
      if (out != null) {
        _news(
          "You're on the hot seat at ${school.school}: boosters haven't forgotten losing to ${out.$1.school} "
          'in the ${out.$2}.',
          me.id,
        );
      } else if (coachLosingRivalry(me)) {
        final r = rivalryRecord(me);
        final rival = schoolById[school.conferenceRival]?.school ?? 'your rivals';
        _news(
          "You're on the hot seat at ${school.school}: boosters are restless about a ${r.wins}-${r.losses} record "
          'against $rival and the other rivals.',
          me.id,
        );
      }
    }
    for (final id in week.coolSeat) {
      byId[id]?.hotseat = false;
    }
    final firedIds = week.fired.toSet()..remove(userCoach.id);
    final firedFrom = <int, School>{};
    for (final id in firedIds) {
      final c = byId[id]!;
      firedFrom[c.id] = schoolById[c.schoolid]!;
      c.schoolid = -1;
    }

    final open = [for (final id in week.vacancies) schoolById[id]!]..remove(userSchool);
    var nextCoachId = coaches.fold<int>(0, (a, c) => math.max(a, c.id)) + 1;
    var guard = 0;
    while (open.isNotEmpty && guard++ < 2000) {
      open.sort((a, b) => programRating(b).compareTo(programRating(a)));
      final target = open.removeAt(0);
      final pool = [
        for (final c in coaches)
          if (_wouldMove(c, target, firedIds) && c.schoolid != target.id) c,
      ];
      // Rebuild after each hire: a coach's school, tenure and firing status can change.
      final ratings = {for (final c in pool) c.id: biasHireRating(c, target)};
      pool.sort((a, b) => ratings[b.id]!.compareTo(ratings[a.id]!));
      if (pool.isNotEmpty) {
        final c = pool.first;
        final wasFired = firedIds.remove(c.id);
        final from = wasFired ? firedFrom[c.id]! : schoolById[c.schoolid]!;
        _news(
          wasFired
              ? '${c.name} hired by ${target.school} after being fired from ${from.school}.'
              : '${target.school} hires ${c.name} away from ${from.school}.',
          c.id,
        );
        if (!wasFired) open.add(from);
        _move(c, target);
      } else {
        final c = factory.createCoachInit(target, nextCoachId++, target.id)
          ..initialPrestige = target.prestige
          ..schools = '${target.id}';
        coaches.add(c);
        // after season 15, 1 in 20: one of the school's Hall of Famers comes back as head coach
        final legends = userSeason > 15
            ? hallOfFame.values.where((h) => h.schoolid == target.id && !coaches.any((x) => x.name == h.name)).toList()
            : const <HallOfFamer>[];
        if (userSeason > 15 && rng.nextInt(20) == 1 && legends.isNotEmpty) {
          final h = rng.randomFromList(legends)!;
          final look = h.appearance.split('_');
          if (look.length > 1) look[1] = const {'3': '2', '4': '3'}[look[1]] ?? look[1];
          final parts = h.name.split(' ');
          c
            ..firstname = parts.first
            ..lastname = parts.length > 1 ? parts.sublist(1).join(' ') : ''
            ..suffixname = ''
            ..name = h.name
            ..age = userSeason - h.firstSeason + 18
            ..appearance = look.join('_')
            ..almaMater = target.id;
          _news('Former star ${c.name} returning to ${target.school} as head coach.', c.id);
        } else if (rng.nextInt(3) != 0) {
          _news('${target.school} promotes assistant ${c.name} to head coach.', c.id);
        } else {
          final hs =
              rng.randomFromList(data.highSchoolList.where((h) => h['state'] == target.homeState).toList()) ??
              rng.randomFromList(data.highSchoolList)!;
          final name = hs['school'] as String;
          _news(
            '${c.name} hired by ${target.school}, leaving ${name.contains('Academy') ? name : '$name High School'} '
            '(${hs['state']}).',
            c.id,
          );
        }
        coachBySchool = {
          for (final x in coaches)
            if (x.schoolid >= 0) x.schoolid: x,
        };
      }
    }
    coachBySchool = {
      for (final x in coaches)
        if (x.schoolid >= 0) x.schoolid: x,
    };
    carousel = null;
  }

  /// Week 43 -> 44: the carousel, then the draft.
  void finishCarousel() {
    advanceCarousel();
    updateSchoolsRecords(); // LoadingDraftProgress: records, then the draft
    offseasonDraft();
  }
}
