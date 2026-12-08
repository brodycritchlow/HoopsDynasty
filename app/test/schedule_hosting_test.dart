// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/create/program_type.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/midseason.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('non-conference weeks follow the program-type table (home / away / neutral of 14)', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final totals = {
      for (final t in ProgramType.values) t: [0, 0, 0, 0],
    }; // home, away, neutral, schools
    final confHome = <int, int>{}, confGames = <int, int>{};
    for (final seed in [1, 2]) {
      final l = League.create(data, userSchoolId: 7, seed: seed);
      while (l.userWeek <= 14) {
        l.simWeek();
      }
      final types = l.programTypes;
      for (final s in l.schools) {
        final t = totals[types.of(s)]!;
        t[3]++;
        for (var w = 1; w <= 14; w++) {
          final g = l.playedGame(s.id, w);
          if (g == null) continue;
          if (l.isNeutralGame(g)) {
            t[2]++;
          } else if (g.home.id == s.id) {
            t[0]++;
          } else {
            t[1]++;
          }
        }
      }
      for (final week in l.schedule.skip(14)) {
        for (final m in week) {
          if (m.home.conference != m.away.conference) continue;
          for (final x in [m.home, m.away]) {
            confGames.update(x.id, (v) => v + 1, ifAbsent: () => 1);
          }
          confHome.update(m.home.id, (v) => v + 1, ifAbsent: () => 1);
        }
      }
    }
    print('type: home away neutral (target)');
    for (final type in ProgramType.values) {
      final t = totals[type]!;
      if (t[3] == 0) continue;
      final avg = [for (var i = 0; i < 3; i++) t[i] / t[3]];
      final want = type.targets;
      print(
        '${type.label.padRight(23)} ${avg.map((v) => v.toStringAsFixed(1)).join(' / ')} '
        '(${want.home} / ${want.away} / ${want.neutral}), ${t[3] ~/ 2} schools',
      );
      if (t[3] < 10) continue; // too few to average
      expect(avg[0], closeTo(want.home, 1.6), reason: '${type.label} home');
      expect(avg[1], closeTo(want.away, 1.6), reason: '${type.label} away');
      expect(avg[2], closeTo(want.neutral, 1.6), reason: '${type.label} neutral');
    }
    final off = [for (final id in confGames.keys) (2 * (confHome[id] ?? 0) - confGames[id]!).abs()]..sort();
    print('conference imbalance (2h-g): median ${off[off.length ~/ 2]}, 95% ${off[(off.length * 0.95).floor()]}');
    // conference venues stay balanced: 95% within 1.5 games of even
    expect(off[(off.length * 0.95).floor()], lessThanOrEqualTo(3));
    expect(MidseasonEvents.firstWeek, 5);
  });
}
