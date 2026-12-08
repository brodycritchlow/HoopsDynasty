import 'dart:math' as math;

import '../model/school.dart';
import '../util/helpers.dart';
import 'league.dart';
import 'midseason.dart';
import 'net.dart';

/// Weekly rankings: `schoolRating` and its helpers (functions/school.dart) and the ranking part of
/// `DBHelper.simWeekUpdate` (database/dbhelper.dart). Constants were checked against the arm64 code;
/// see docs/engine_constant_audit.md ("Rankings").

/// round(x, places) from functions/general.dart.
double roundTo(double x, int places) {
  final f = math.pow(10, places);
  return (x * f).round() / f;
}

/// One row of the original per-school schedule table, for games already played this season.
class SchoolGame {
  SchoolGame(this.opponent, this.win, this.week, {this.home = false, bool? neutral})
    : neutral = neutral ?? week > regularSeasonFinaleWeek;
  final School opponent;
  final bool win;
  final int week;

  /// Played at home (when not [neutral]); tournament and mid-season event games are on neutral courts.
  final bool home;
  final bool neutral;
}

/// The season's results by school, built once per ranking pass (the original read the
/// SchoolSchedules table through the cache).
class SeasonIndex {
  SeasonIndex(League l) {
    for (final s in l.schools) {
      bySchool[s.id] = [];
    }
    for (final g in l.thisSeasonGames) {
      final r = g.result;
      final neutral = l.isNeutralGame(g);
      bySchool[r.home.id]?.add(SchoolGame(r.away, r.homeWon, g.week, home: true, neutral: neutral));
      bySchool[r.away.id]?.add(SchoolGame(r.home, !r.homeWon, g.week, neutral: neutral));
    }
  }
  final Map<int, List<SchoolGame>> bySchool = {};
  List<SchoolGame> of(School s) => bySchool[s.id] ?? const [];
}

extension Rankings on League {
  /// The NCAA's quadrant system (not in the original): a game's quadrant by the opponent's national rank
  /// (the NET from week 6, league/net.dart) and the venue. NCAA thresholds (362 teams), scaled to this universe's size:
  ///   Q1 home 1-30, neutral 1-50, away 1-75; Q2 home 31-75, neutral 51-100, away 76-135;
  ///   Q3 home 76-160, neutral 101-200, away 136-240; Q4 the rest.
  int quadOf(SchoolGame g) {
    final scale = schools.length / 362.0;
    final limits = g.neutral
        ? const [50, 100, 200]
        : g.home
        ? const [30, 75, 160]
        : const [75, 135, 240];
    final rank = g.opponent.nationalRanking;
    for (var q = 0; q < 3; q++) {
      if (rank <= (limits[q] * scale).round()) return q + 1;
    }
    return 4;
  }

  /// Wins and losses by quadrant (index 0 = Q1).
  List<(int, int)> quadRecords(School s, SeasonIndex idx) {
    final w = List.filled(4, 0), l = List.filled(4, 0);
    for (final g in idx.of(s)) {
      final q = quadOf(g) - 1;
      g.win ? w[q]++ : l[q]++;
    }
    return [for (var q = 0; q < 4; q++) (w[q], l[q])];
  }

  int _games(School s) => s.ssnw + s.ssnl;

  /// rpi: (win% + opponents' win% + opponents' opponents' win%) / 4, rounded to 3 places.
  /// The /4 (not /3 or the usual .25/.5/.25 weights) is the original's.
  double rpi(School s, SeasonIndex idx) {
    final played = idx.of(s);
    if (played.isEmpty || userWeek >= coachProgressWeek) return 0;
    var oppW = 0, oppL = 0, oppOppW = 0, oppOppL = 0;
    for (final g in played) {
      oppW += g.opponent.ssnw;
      oppL += g.opponent.ssnl;
      for (final og in idx.of(g.opponent)) {
        oppOppW += og.opponent.ssnw;
        oppOppL += og.opponent.ssnl;
      }
    }
    return roundTo(
      (s.ssnw / math.max(_games(s), 1) + oppW / math.max(oppW + oppL, 1) + oppOppW / math.max(oppOppW + oppOppL, 1)) /
          4.0,
      3,
    );
  }

  /// sos: (opponents' win% + opponents' opponents' win%) / 3, rounded to 3 places (shown on the school page).
  double sos(School s, SeasonIndex idx) {
    var oppW = 0, oppL = 0, oppOppW = 0, oppOppL = 0;
    for (final g in idx.of(s)) {
      oppW += g.opponent.ssnw;
      oppL += g.opponent.ssnl;
      for (final og in idx.of(g.opponent)) {
        oppOppW += og.opponent.ssnw;
        oppOppL += og.opponent.ssnl;
      }
    }
    return roundTo((oppW / math.max(oppW + oppL, 1) + oppOppW / math.max(oppOppW + oppOppL, 1)) / 3.0, 3);
  }

  /// sov / wol: the combined win% of the teams this school beat (sov) or lost to (wol).
  double _recordOf(School s, SeasonIndex idx, {required bool wins}) {
    final games = idx.of(s).where((g) => g.win == wins).toList();
    if (games.isEmpty || userWeek >= coachProgressWeek) return 0;
    var w = 0, l = 0;
    for (final g in games) {
      w += g.opponent.ssnw;
      l += g.opponent.ssnl;
    }
    return roundTo(w / math.max(w + l, 1), 3);
  }

  double sov(School s, SeasonIndex idx) => _recordOf(s, idx, wins: true);
  double wol(School s, SeasonIndex idx) => _recordOf(s, idx, wins: false);

  /// per: + (256 - opponent rank) / (games + 60) per win, - opponent rank / (games + 60) per loss,
  /// all / 256 (rankScale), rounded to 3 places.
  double per(School s, SeasonIndex idx) {
    final played = idx.of(s);
    if (played.isEmpty || userWeek >= coachProgressWeek) return 0;
    var d = 0.0;
    for (final g in played) {
      final n = played.length + 60;
      d += g.win ? (rankScale - g.opponent.nationalRanking) / n : -(g.opponent.nationalRanking / n);
    }
    return roundTo(d / rankScale, 3);
  }

  /// getSchoolRecent: the last five games, weighted (i + 1) / 3 so the latest counts most.
  /// A win is worth (512 - opponent rank) / 256, a loss costs (256 + opponent rank) / 256.
  double recent(School s, SeasonIndex idx) {
    final played = idx.of(s);
    if (played.isEmpty || userWeek >= coachProgressWeek) return 0;
    final n = math.min(played.length, 5);
    var d = 0.0;
    for (var i = 0; i < n; i++) {
      final g = played[played.length + i - n];
      final rank = g.opponent.nationalRanking;
      final v = g.win ? (2 * rankScale - rank) / rankScale : (rankScale + rank) / rankScale;
      d += (g.win ? 1 : -1) * v * ((i + 1) / 3.0);
    }
    return d;
  }

  /// schoolConferencePrestige; a conference that isn't found counts as 55 like the original's default.
  int conferencePrestige(School s) {
    for (final c in conferences) {
      if (c.name == s.conference) return c.prestige;
    }
    return 55;
  }

  /// programRating: rounded mean of prestige, initial prestige and conference prestige.
  int programRating(School s) => average([s.prestige, s.initialPrestige, conferencePrestige(s)]);

  /// schoolRating, the preseason poll (league/net.dart takes over from week [netFirstWeek]): mostly roster
  /// and program, with w = bind(sqrt(week) * 5.5, 0, 30) moving weight onto results (win%, RPI, quality
  /// wins and losses, per, momentum and recent form) in the first weeks. The original also counted the
  /// head coach's offense and defense ratings at full weight all season, which kept a losing team with a
  /// famous coach in the top 10; the coach is left out here.
  double schoolRating(School s, SeasonIndex idx) {
    final week = userWeek >= coachProgressWeek ? 1 : userWeek;
    final w = bind(math.sqrt(week) * 5.5, 0.0, 30.0);
    final games = math.max(_games(s), 1);

    var r = (s.overall - 65) / 25.0 * 100.0 * ((90 - 2 * w) * 0.01);
    r += (programRating(s) - 15) / 80.0 * 100.0 * ((120 - 2 * w) * 0.0025);
    r += s.ssnw / games * 100.0 * (w * 0.015);
    r += (rpi(s, idx) - 0.3) / 0.4 * 100.0 * (w * 0.0025);
    r += sov(s, idx) * s.ssnw / games / 25.0 * 100.0 * (w * 0.0025);
    r -= wol(s, idx) * s.ssnl / games / 25.0 * 100.0 * (w * 0.0025);
    r += (per(s, idx) - 0.3) / 0.4 * 100.0 * (w * 0.02);
    r += momentum(s) * 0.05;
    r += recent(s, idx);
    return r;
  }

  /// simWeekUpdate's ranking pass, run after each week's games (before the week advances).
  ///  * national rankings: the preseason poll (schoolRating) through week [netFirstWeek] - 1, then the
  ///    NET (league/net.dart), results only, every week including the tournaments. (The original ranked
  ///    by schoolRating all season and froze it during the national tournament.)
  ///  * conference standings: by conference win %, then season wins, then national rank. They stay
  ///    frozen during conference and national tournaments.
  ///  * news for the user: "You entered the Top 25 at #N" / "You fell out of the Top 25".
  void updateRankings({bool conference = false, bool national = false}) {
    final idx = SeasonIndex(this);
    final net = userWeek >= netFirstWeek ? netScores() : const <int, double>{};
    if (net.isNotEmpty || !national || userWeek >= nationalChampionshipWeek) {
      final rating = net.isNotEmpty
          ? {for (final s in schools) s: net[s.id] ?? -1e9}
          : {for (final s in schools) s: schoolRating(s, idx)};
      // ties keep last week's order
      final sorted = [...schools]
        ..sort((a, b) {
          final c = rating[b]!.compareTo(rating[a]!);
          return c != 0 ? c : a.nationalRanking.compareTo(b.nationalRanking);
        });
      for (var i = 0; i < sorted.length; i++) {
        final s = sorted[i];
        final rank = i + 1;
        if (s.id == userSchoolId) {
          if (s.nationalRanking > 25 && rank <= 25) {
            news.add(
              NewsStory(
                season: userSeason,
                week: userWeek,
                story: 'You entered the Top 25 at #$rank',
                link: s.id,
                linktype: 'School',
              ),
            );
          } else if (rank > 25 && s.nationalRanking <= 25) {
            news.add(
              NewsStory(
                season: userSeason,
                week: userWeek,
                story: 'You fell out of the Top 25',
                link: s.id,
                linktype: 'School',
              ),
            );
          }
        }
        s.nationalRanking = rank;
      }
    }

    if (!national && !conference) {
      for (final c in conferences) {
        final members = schools.where((s) => s.conference == c.name).toList();
        // three stable sorts, as in the original: the last one is the primary key
        _stableSort(members, (a, b) => a.nationalRanking.compareTo(b.nationalRanking));
        _stableSort(members, (a, b) => b.ssnw.compareTo(a.ssnw));
        _stableSort(members, (a, b) => conferenceWinPercentage(b, idx).compareTo(conferenceWinPercentage(a, idx)));
        for (var i = 0; i < members.length; i++) {
          members[i].conferenceRanking = i + 1;
        }
      }
    }
  }

  /// Regular-season conference record this season.
  (int, int) conferenceRecord(School s) {
    var w = 0, l = 0;
    for (final g in seasonGames(s.id)) {
      final opp = g.home.id == s.id ? g.away : g.home;
      if (opp.conference != s.conference || g.week > regularSeasonFinaleWeek) continue;
      g.wonBy(s.id) ? w++ : l++;
    }
    return (w, l);
  }

  /// conferenceWinPercentage: conference record as round(w / (w + l) * 1000), 0 with no games.
  int conferenceWinPercentage(School s, SeasonIndex idx) {
    var w = 0, l = 0;
    for (final g in idx.of(s)) {
      if (g.opponent.conference != s.conference || g.week > regularSeasonFinaleWeek) continue;
      g.win ? w++ : l++;
    }
    return w + l > 0 ? (w / (w + l) * 1000.0).round() : 0;
  }
}

/// Dart's List.sort uses insertion sort (stable) for lists this short; this guarantees it for any length.
void _stableSort<T>(List<T> list, int Function(T, T) compare) {
  final indexed = [for (var i = 0; i < list.length; i++) (i, list[i])];
  indexed.sort((a, b) {
    final c = compare(a.$2, b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  for (var i = 0; i < list.length; i++) {
    list[i] = indexed[i].$2;
  }
}
