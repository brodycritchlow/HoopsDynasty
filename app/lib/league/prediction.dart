import 'dart:math' as math;

import '../model/school.dart';
import 'league.dart';
import 'midseason.dart';
import 'rankings.dart';

/// matchupPrediction's result.
class Prediction {
  Prediction(this.homePercentage, this.homePoints, this.awayPoints, {double? homeMargin, double? total})
    : homeMargin = homeMargin ?? (homePoints - awayPoints).toDouble(),
      total = total ?? (homePoints + awayPoints).toDouble();
  final double homePercentage;
  final int homePoints, awayPoints;

  /// The expected home margin and combined score, unrounded (the betting line's spread and total).
  final double homeMargin, total;
  int get overUnder => homePoints + awayPoints;

  BettingLine get line => BettingLine.of(this);
}

/// The preview's sportsbook line (not in the original, which showed the predicted score and O/U): the
/// spread and total to the half point at -110, and moneylines from the win chance with the book's margin.
class BettingLine {
  BettingLine({
    required this.homeSpread,
    required this.total,
    required this.homeMoneyline,
    required this.awayMoneyline,
  });

  /// The book's margin on a two-way moneyline (about 4.5%, like -110 / -110).
  static const vig = 0.045;

  /// Juice on the spread and the total.
  static const juice = -110;

  /// Negative: home is favoured by that many points.
  final double homeSpread;
  final double total;
  final int homeMoneyline, awayMoneyline;

  double get awaySpread => -homeSpread;

  factory BettingLine.of(Prediction p) {
    double half(double v) => (v * 2).round() / 2;
    final spread = half(-p.homeMargin);
    final pHome = p.homePercentage.clamp(0.0, 1.0);
    return BettingLine(
      homeSpread: spread == 0 ? 0 : spread,
      total: half(p.total),
      homeMoneyline: moneyline(pHome + vig / 2),
      awayMoneyline: moneyline(1 - pHome + vig / 2),
    );
  }

  /// American odds for an implied probability [q] (vig included): -100q/(1-q) for a favourite,
  /// +100(1-q)/q for an underdog; to 5 (to 50 past 1000), within -10000..+5000.
  static int moneyline(double q) {
    final c = q.clamp(0.0196, 0.990);
    final raw = c >= 0.5 ? -100 * c / (1 - c) : 100 * (1 - c) / c;
    final step = raw.abs() >= 1000 ? 50 : 5;
    final v = (raw / step).round() * step;
    if (v > -100 && v < 100) return c >= 0.5 ? -100 : 100;
    return v.clamp(-10000, 5000);
  }

  /// "-6.5", "+6.5", or "PK" for a pick'em.
  static String spreadText(double v) {
    if (v == 0) return 'PK';
    final t = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return v > 0 ? '+$t' : t;
  }

  static String oddsText(int v) => v > 0 ? '+$v' : '$v';

  static String totalText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

/// One team's numbers in the preview's Team Preview table (per game, percentages 0..100).
class TeamPreview {
  TeamPreview(this.values);
  final Map<String, double> values;
  double operator [](String k) => values[k] ?? 0;
}

/// The spread of real margins around the predicted one, fitted to the engine
/// (test_tools/line_calibration_probe_test.dart: favourites by 3-6 won 69%, 6-9 79%, 9-13 87%, 13-20 96%).
/// Real college basketball is about 10-11.
const marginSd = 9.3;

/// The chance of winning with an expected [margin]: the normal CDF at margin / [marginSd].
double winChance(double margin) => 0.5 * (1 + _erf(margin / (marginSd * math.sqrt2)));

/// Abramowitz-Stegun 7.1.26 (error under 1.5e-7).
double _erf(double x) {
  final t = 1 / (1 + 0.3275911 * x.abs());
  final y =
      1 -
      (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) *
          t *
          math.exp(-x * x);
  return x >= 0 ? y : -y;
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
  /// the seed gap (tournaments) and momentum; 1000 noisy games average the scores.
  /// [Differs] The win chance is the expected margin against a normal spread of [marginSd] points (the
  /// original counted the noisy games' wins, which was overconfident: its 90-97% favourites won 83% in
  /// the engine), so the ring and the betting line agree with how games actually go.
  Prediction matchupPrediction(School home, School away) {
    final hc = coachBySchool[home.id], ac = coachBySchool[away.id];
    int seedOf(School s) => userWeek > conferenceChampionshipWeek
        ? (schoolSeed(s) ?? 0)
        : (userWeek > regularSeasonFinaleWeek ? s.conferenceRanking : 0);
    final hs = seedOf(home), as = seedOf(away);
    final div = userWeek <= conferenceChampionshipWeek ? 10 : (userWeek <= 37 ? 4 : 2);
    final homeCourt = !isNeutralSite(userWeek, home.id, away.id) ? 3 : 0;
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
    var ht = 0.0, at = 0.0;
    for (var i = 0; i < 1000; i++) {
      final h = hExp + rnd.nextInt(10) - rnd.nextInt(10);
      final a = aExp + rnd.nextInt(10) - rnd.nextInt(10);
      ht += h;
      at += a;
    }
    final margin = (ht - at) / 1000;
    return Prediction(
      roundTo(winChance(margin), 3),
      (ht / 1000).round(),
      (at / 1000).round(),
      homeMargin: margin,
      total: (ht + at) / 1000,
    );
  }
}
