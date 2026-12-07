// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/engine/game_engine.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/util/helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('elite tournament matchup', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final league = League.create(data, userSchoolId: 0, seed: 2026);
    while (!league.regularSeasonOver) {
      league.simWeek();
    }
    final top = league.top25;
    final home = top[0], away = top[1];
    final eng = GameEngine(Rng(5), userWeek: 38, momentum: league.momentum);
    final reb = <num>[], fta = <num>[], fgp = <double>[];
    for (var i = 0; i < 2000; i++) {
      final r = eng.play(
        home,
        away,
        league.coachBySchool[home.id]!,
        league.coachBySchool[away.id]!,
        league.rosters[home.id]!,
        league.rosters[away.id]!,
        homeSeed: 1,
        awaySeed: 2,
      );
      for (final ro in [r.homeRoster, r.awayRoster]) {
        num s(String k) => ro.where((p) => p.lineup == 1).fold<num>(0, (a, p) => a + r.playerBox[p.id]![k]!);
        reb.add(s('rebounds'));
        fta.add(s('fta'));
        fgp.add(s('fgm') / s('fga'));
      }
    }
    reb.sort();
    fta.sort();
    fgp.sort();
    String q(List l) =>
        '[p1 ${l[(l.length * 0.01).round()]}, median ${l[l.length ~/ 2]}, p99 ${l[(l.length * 0.99).round()]}]';
    print(
      '${home.school}(${home.overall}) vs ${away.school}(${away.overall}) starters REB ${q(reb)} FTA ${q(fta)} FG% p1 ${(fgp[(fgp.length * 0.01).round()] * 100).toStringAsFixed(0)} median ${(fgp[fgp.length ~/ 2] * 100).toStringAsFixed(0)}',
    );
    print(
      'share of games with starters REB>=38: ${(reb.where((x) => x >= 38).length / reb.length * 100).toStringAsFixed(2)}%  FTA>=26: ${(fta.where((x) => x >= 26).length / fta.length * 100).toStringAsFixed(2)}%  FG%<=38: ${(fgp.where((x) => x <= 0.378).length / fgp.length * 100).toStringAsFixed(1)}%',
    );
  });
}
