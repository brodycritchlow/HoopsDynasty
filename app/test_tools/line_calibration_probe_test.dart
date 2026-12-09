import 'dart:io';
import 'dart:math' as math;

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/prediction.dart';
import 'package:flutter_test/flutter_test.dart';

/// How the preview's prediction compares with what the engine does: spread error, margin spread, and how
/// often favourites win by predicted win chance and by spread.
void main() {
  test('line calibration', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final rows = <(double, double, double)>[]; // predicted margin, win chance, actual margin (home)
    for (final seed in [11, 12]) {
      final l = League.create(data, userSchoolId: 0, seed: seed);
      while (l.userWeek <= regularSeasonFinaleWeek && l.canSimWeek) {
        final week = l.userWeek;
        final preds = [for (final m in l.thisWeek) (m, l.matchupPrediction(m.home, m.away))];
        l.simWeek();
        for (final (m, p) in preds) {
          final g = l.playedGame(m.home.id, week);
          if (g == null) continue;
          rows.add((p.homeMargin, p.homePercentage, (g.result.homeScore - g.result.awayScore).toDouble()));
        }
      }
    }
    final err = [for (final r in rows) r.$3 - r.$1];
    final mean = err.reduce((a, b) => a + b) / err.length;
    final sd = math.sqrt(err.map((e) => (e - mean) * (e - mean)).reduce((a, b) => a + b) / err.length);
    // ignore: avoid_print
    print('CAL games ${rows.length}, margin error mean ${mean.toStringAsFixed(2)} sd ${sd.toStringAsFixed(2)}');
    for (final (lo, hi) in [(0.5, 0.6), (0.6, 0.7), (0.7, 0.8), (0.8, 0.9), (0.9, 0.97), (0.97, 1.01)]) {
      final b = rows.where((r) {
        final f = math.max(r.$2, 1 - r.$2);
        return f >= lo && f < hi;
      }).toList();
      final won = b.where((r) => r.$2 >= 0.5 ? r.$3 > 0 : r.$3 < 0).length;
      // ignore: avoid_print
      print('CAL win% $lo-$hi: ${b.length} games, favourite won ${(100 * won / math.max(b.length, 1)).round()}%');
    }
    for (final (lo, hi) in [(0.0, 3.0), (3.0, 6.0), (6.0, 9.0), (9.0, 13.0), (13.0, 20.0), (20.0, 99.0)]) {
      final b = rows.where((r) => r.$1.abs() >= lo && r.$1.abs() < hi).toList();
      final won = b.where((r) => r.$1 >= 0 ? r.$3 > 0 : r.$3 < 0).length;
      // ignore: avoid_print
      print('CAL spread $lo-$hi: ${b.length} games, favourite won ${(100 * won / math.max(b.length, 1)).round()}%');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
