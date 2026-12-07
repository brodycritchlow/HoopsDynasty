// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profile', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final league = League.create(data, userSchoolId: 0, seed: 2026);
    final rs = [];
    while (!league.regularSeasonOver) {
      rs.addAll(league.simWeek());
    }
    double m(num Function(dynamic) f) => rs.map(f).fold<double>(0, (a, b) => a + b) / rs.length / 2;
    num t(dynamic r, String k) => r.homeBox[k]! + r.awayBox[k]!;
    print(
      'per team-game: FGA ${m((r) => t(r, 'fga')).toStringAsFixed(1)} FG% ${(100 * m((r) => t(r, 'fgm')) / m((r) => t(r, 'fga'))).toStringAsFixed(1)} '
      '3PA ${m((r) => t(r, 'tpa')).toStringAsFixed(1)} FTA ${m((r) => t(r, 'fta')).toStringAsFixed(1)} REB ${m((r) => t(r, 'rebounds')).toStringAsFixed(1)} '
      'OREB ${m((r) => t(r, 'offensiveRebounds')).toStringAsFixed(1)} TO ${m((r) => t(r, 'turnovers')).toStringAsFixed(1)} PF ${m((r) => t(r, 'fouls')).toStringAsFixed(1)} AST ${m((r) => t(r, 'assists')).toStringAsFixed(1)}',
    );
    // starters' share of team rebounds and FTA
    num st(dynamic r, String k) {
      num s = 0;
      for (final ro in [r.homeRoster, r.awayRoster]) {
        for (final p in ro) {
          if (p.lineup == 1) s += r.playerBox[p.id]![k]!;
        }
      }
      return s;
    }

    print(
      'starter share: REB ${(100 * m((r) => st(r, 'rebounds')) / m((r) => t(r, 'rebounds'))).toStringAsFixed(0)}% FTA ${(100 * m((r) => st(r, 'fta')) / m((r) => t(r, 'fta'))).toStringAsFixed(0)}% MIN ${(100 * m((r) => st(r, 'minutes')) / 200 / 1).toStringAsFixed(0)}%',
    );
  });
}
