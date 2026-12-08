import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

/// Score distribution over a season: lowest games, per-team histogram.
void main() {
  test('scores', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    while (l.canSimWeek) {
      l.simWeek();
    }
    final pts = <int>[];
    final low = <String>[];
    for (final g in l.games) {
      final r = g.result;
      pts
        ..add(r.homeScore)
        ..add(r.awayScore);
      final lo = r.homeScore < r.awayScore ? r.homeScore : r.awayScore;
      if (lo < 50) {
        low.add(
          'w${g.week} ${r.home.school}(${r.home.overall}) ${r.homeScore} - ${r.away.school}(${r.away.overall}) ${r.awayScore} ot${r.overtimes}',
        );
      }
    }
    pts.sort();
    final n = pts.length;
    // ignore: avoid_print
    print(
      'games ${l.games.length} team-scores: min ${pts.first} p1 ${pts[n ~/ 100]} p5 ${pts[n ~/ 20]} p50 ${pts[n ~/ 2]} p95 ${pts[n * 95 ~/ 100]} max ${pts.last}',
    );
    final buckets = <int, int>{};
    for (final p in pts) {
      buckets[p ~/ 10 * 10] = (buckets[p ~/ 10 * 10] ?? 0) + 1;
    }
    // ignore: avoid_print
    print((buckets.keys.toList()..sort()).map((k) => '$k: ${buckets[k]}').join('  '));
    // ignore: avoid_print
    print('under 50: ${low.length}');
    final sums = <String, num>{};
    final fgPct = <double>[];
    for (final g in l.games) {
      final r = g.result;
      for (final roster in [r.homeRoster, r.awayRoster]) {
        var fga = 0.0, fgm = 0.0;
        for (final p in roster) {
          final b = r.playerBox[p.id];
          if (b == null) continue;
          for (final k in b.keys) {
            sums[k] = (sums[k] ?? 0) + b[k]!;
          }
          fga += b['fga'] ?? 0;
          fgm += b['fgm'] ?? 0;
        }
        if (fga > 0) fgPct.add(fgm / fga);
      }
    }
    final tg = l.games.length * 2;
    // ignore: avoid_print
    print(
      'per team-game: ${[
        for (final k in ['points', 'fga', 'fgm', 'tpa', 'tpm', 'fta', 'ftm', 'turnovers', 'rebounds', 'offensiveRebounds', 'assists', 'fouls'])
          if (sums[k] != null) '$k ${(sums[k]! / tg).toStringAsFixed(1)}',
      ].join(', ')}',
    );
    fgPct.sort();
    // ignore: avoid_print
    print(
      'FG% p1 ${fgPct[fgPct.length ~/ 100].toStringAsFixed(3)} p5 ${fgPct[fgPct.length ~/ 20].toStringAsFixed(3)} p50 ${fgPct[fgPct.length ~/ 2].toStringAsFixed(3)}',
    );
    // ignore: avoid_print
    print('box keys: ${sums.keys.join(' ')}');
    final worst = [...l.games]
      ..sort((a, b) {
        int lo(r) => r.homeScore < r.awayScore ? r.homeScore : r.awayScore;
        return lo(a.result).compareTo(lo(b.result));
      });
    for (final g in worst.take(6)) {
      final r = g.result;
      for (final side in [(r.home, r.homeRoster, r.homeScore), (r.away, r.awayRoster, r.awayScore)]) {
        num t(String k) => side.$2.fold<num>(0, (a, p) => a + (r.playerBox[p.id]?[k] ?? 0));
        // ignore: avoid_print
        print(
          'w${g.week} ${side.$1.school} ${side.$3}: fga ${t('fga')} fgm ${t('fgm')} tpa ${t('tpa')} fta ${t('fta')} '
          'tov ${t('turnovers')} orb? reb ${t('rebounds')} min ${t('minutes').round()} players ${side.$2.where((p) => (r.playerBox[p.id]?['minutes'] ?? 0) > 0).length}',
        );
      }
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
