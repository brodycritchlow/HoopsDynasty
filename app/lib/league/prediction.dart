import 'dart:math' as math;

import '../model/school.dart';
import 'league.dart';
import 'midseason.dart';
import 'rankings.dart';

/// matchupPrediction's result.
class Prediction {
  Prediction(this.homePercentage, this.homePoints, this.awayPoints);
  final double homePercentage;
  final int homePoints, awayPoints;
  int get overUnder => homePoints + awayPoints;
}

/// One team's numbers in the preview's Team Preview table (per game, percentages 0..100).
class TeamPreview {
  TeamPreview(this.values);
  final Map<String, double> values;
  double operator [](String k) => values[k] ?? 0;
}

extension Predictions on League {
  /// Per-game team totals this season, including points allowed ('papg').
  TeamPreview teamPreview(School s) {
    final games = seasonGames(s.id);
    final sums = <String, double>{};
    for (final g in games) {
      final mine = g.home.id == s.id ? g.result.homeBox : g.result.awayBox;
      for (final e in mine.entries) {
        sums[e.key] = (sums[e.key] ?? 0) + e.value;
      }
      sums['allowed'] = (sums['allowed'] ?? 0) + (g.home.id == s.id ? g.result.awayScore : g.result.homeScore);
    }
    final n = math.max(games.length, 1);
    double pg(String k) => (sums[k] ?? 0) / n;
    double pct(String m, String a) => (sums[a] ?? 0) == 0 ? 0 : 100 * (sums[m] ?? 0) / sums[a]!;
    return TeamPreview({
      'ppg': pg('points'),
      'papg': pg('allowed'),
      'rpg': pg('rebounds'),
      'apg': pg('assists'),
      'spg': pg('steals'),
      'bpg': pg('blocks'),
      'topg': pg('turnovers'),
      'fgp': pct('fgm', 'fga'),
      'tpp': pct('tpm', 'tpa'),
      'ftp': pct('ftm', 'fta'),
    });
  }

  /// matchupPrediction(home, away): each side's expected score blends its scoring this season with its
  /// offense rating (by games played), adjusted by the coaches' offense against the other's defense,
  /// the seed gap (tournaments) and momentum; then 1000 noisy games decide the win percentage.
  Prediction matchupPrediction(School home, School away) {
    final hc = coachBySchool[home.id], ac = coachBySchool[away.id];
    int seedOf(School s) => userWeek > conferenceChampionshipWeek
        ? (schoolSeed(s) ?? 0)
        : (userWeek > regularSeasonFinaleWeek ? s.conferenceRanking : 0);
    final hs = seedOf(home), as = seedOf(away);
    final div = userWeek <= conferenceChampionshipWeek ? 10 : (userWeek <= 37 ? 4 : 2);
    final homeCourt = userWeek <= regularSeasonFinaleWeek && !isNeutralSite(userWeek, home.id, away.id) ? 3 : 0;
    int edge(num off, num def, int seedGap) => (0.5 * (0.5 * (off - def) + seedGap / div)).round();
    final hOff = edge(hc?.off ?? 50, ac?.def ?? 50, as - hs) + homeCourt + (0.5 * momentum(home)).round();
    final hDef = edge(hc?.def ?? 50, ac?.off ?? 50, as - hs) + (0.5 * momentum(home)).round();
    final aOff = edge(ac?.off ?? 50, hc?.def ?? 50, hs - as) - homeCourt + (0.5 * momentum(away)).round();
    final aDef = edge(ac?.def ?? 50, hc?.off ?? 50, hs - as) + (0.5 * momentum(away)).round();
    double base(School s) {
      final g = s.ssnw + s.ssnl;
      return (g * teamPreview(s)['ppg'] + (41 - g) * s.offense) / 40;
    }

    final hExp = 0.9 * (base(home) + (hOff - aDef) / 4);
    final aExp = 0.9 * (base(away) + (aOff - hDef) / 4);
    final rnd = math.Random(home.id * 7919 + away.id * 104729 + userSeason * 31 + userWeek);
    var hw = 0;
    var ht = 0.0, at = 0.0;
    for (var i = 0; i < 1000; i++) {
      final h = hExp + rnd.nextInt(10) - rnd.nextInt(10);
      final a = aExp + rnd.nextInt(10) - rnd.nextInt(10);
      ht += h;
      at += a;
      if (h > a || (h == a && rnd.nextBool())) hw++;
    }
    return Prediction(roundTo(hw / 1000, 3), (ht / 1000).round(), (at / 1000).round());
  }
}
