import 'dart:io';

import 'package:campus_dynasty/create/schedule_create.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/util/helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('custom non-conference opponents: placed by week, alternating venue, everyone plays once a week', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 0, seed: 3);
    final me = l.userSchool;
    final picks = l.schools
        .where((s) => s.conference != me.conference && s.id != me.nationalRival && s.id != me.id)
        .take(14)
        .toList();
    final weeks = ScheduleFactory(Rng(11)).create(l.schools, user: me, custom: picks);
    for (var w = 0; w < 14; w++) {
      final m = weeks[w].firstWhere((m) => m.home.id == me.id || m.away.id == me.id);
      final opp = m.home.id == me.id ? m.away : m.home;
      expect(opp.id, picks[w].id, reason: 'week $w');
      expect(m.home.id == me.id, w.isOdd, reason: 'week $w venue');
    }
    for (var w = 0; w < 30; w++) {
      final ids = [
        for (final m in weeks[w]) ...[m.home.id, m.away.id],
      ];
      expect(ids.toSet().length, ids.length, reason: 'week $w: nobody twice');
      expect(ids.length, l.schools.length, reason: 'week $w: everyone plays');
    }
  });
}
