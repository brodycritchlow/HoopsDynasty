import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/rivalry_heat.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League fresh() => League.create(data, userSchoolId: 7, seed: 3)..rivalryHeatSeeded = true;

  test('games heat up out-of-conference pairs only; nearby pairs faster', () {
    final l = League.create(data, userSchoolId: 7, seed: 3);
    while (l.canSimWeek && l.userWeek <= regularSeasonFinaleWeek) {
      l.simWeek();
    }
    for (final e in l.rivalryHeat.entries) {
      final a = l.schoolById[e.key ~/ 100000]!, b = l.schoolById[e.key % 100000]!;
      expect(a.conference, isNot(b.conference));
    }
    expect(l.rivalryHeat, isNotEmpty);
    final near = fresh(), far = fresh();
    final ky = near.schools.where((s) => s.homeState == 'KY').toList();
    final a = ky.first, b = ky.firstWhere((s) => s.conference != a.conference);
    near.addHeat(a.id, b.id, 2);
    expect(near.heat(a.id, b.id), 3); // same state x1.5
    final c = far.schools.firstWhere((s) => s.homeState == 'CA' && s.conference != a.conference);
    far.addHeat(a.id, c.id, 2);
    expect(far.heat(a.id, c.id), 1.5); // over 700 miles x0.75
  });

  test('the user hears each heat level once, until the rivalry cools', () {
    final l = fresh();
    final me = l.userSchool;
    final other = l.schools.firstWhere((s) => s.conference != me.conference && s.id != me.nationalRival);
    final f = l.proximity(me, other);
    final n0 = l.notifications.length;
    l.addHeat(me.id, other.id, 3.2 / f);
    expect(l.news.last.story, 'A rivalry is brewing with ${other.school}.');
    l.addHeat(me.id, other.id, 0.1 / f);
    expect(l.notifications.length, n0 + 1);
    l.addHeat(me.id, other.id, 5.0 / f);
    expect(l.news.last.story, 'Your rivalry is red hot with ${other.school}.');
    expect(l.notifications.length, n0 + 2);
    // cools a little: still not news again
    l.rivalryHeat[RivalryHeat.heatKey(me.id, other.id)] = 7.0;
    l.addHeat(me.id, other.id, 1.5 / f);
    expect(l.notifications.length, n0 + 2);
  });

  test('a hot pair becomes national rivals; an established rivalry needs a clearly hotter one', () {
    final l = fresh();
    final free = l.schools.where((s) => s.nationalRival < 0).toList();
    final a = free.first, b = free.firstWhere((s) => s.conference != a.conference);
    l.rivalryHeat[RivalryHeat.heatKey(a.id, b.id)] = 8 / RivalryHeat.decay;
    l.offseasonRivalries();
    expect(a.nationalRival, b.id);
    expect(b.nationalRival, a.id);
    expect(l.news.last.story, contains('now national rivals'));

    final paired = l.schools.firstWhere((s) => s.nationalRival >= 0 && s != a && s != b);
    final old = l.schoolById[paired.nationalRival]!;
    final c = l.schools.firstWhere((s) => s.nationalRival < 0 && s.conference != paired.conference && s != a && s != b);
    l.rivalryHeat[RivalryHeat.heatKey(paired.id, old.id)] = 6 / RivalryHeat.decay;
    l.rivalryHeat[RivalryHeat.heatKey(paired.id, c.id)] = 9 / RivalryHeat.decay; // < 6 x 1.5 + 1
    l.offseasonRivalries();
    expect(paired.nationalRival, old.id);
    l.rivalryHeat[RivalryHeat.heatKey(paired.id, c.id)] = 20 / RivalryHeat.decay;
    l.offseasonRivalries();
    expect(paired.nationalRival, c.id);
    expect(old.nationalRival, -1);
    // conference arch rivals never change
    for (final s in l.schools) {
      expect(l.schoolById[s.conferenceRival]!.conferenceRival, s.id);
    }
  });

  test('formsAt is the heat a pair needs to form (the Rivalries page bar)', () {
    final l = fresh();
    final free = l.schools.where((s) => s.nationalRival < 0).toList();
    final a = free.first, b = free.firstWhere((s) => s.conference != a.conference);
    expect(l.formsAt(a, b), RivalryHeat.formAt);
    expect(l.formsAt(a, l.schools.firstWhere((s) => s != a && s.conference == a.conference)), double.infinity);
    final paired = l.schools.firstWhere((s) => s.nationalRival >= 0 && s.conference != a.conference);
    l.rivalryHeat[RivalryHeat.heatKey(paired.id, paired.nationalRival)] = 6;
    expect(l.formsAt(a, paired), 6 * 1.5 + RivalryHeat.margin);
    expect(l.formsAt(paired, l.schoolById[paired.nationalRival]!), RivalryHeat.formAt);
    l.rivalryHeat[RivalryHeat.heatKey(a.id, b.id)] = 4;
    expect(l.hottestPairs().map((p) => p.$3), [6.0, 4.0]);
    expect(l.hottestPairs()[1], (a, b, 4.0));
    // a pair at formsAt after cooling does form
    l.rivalryHeat[RivalryHeat.heatKey(a.id, b.id)] = l.formsAt(a, b) / RivalryHeat.decay + 0.01;
    l.offseasonRivalries();
    expect(a.nationalRival, b.id);
  });

  test('an older save rebuilds its heat from history, the same as live play', () {
    final l = League.create(data, userSchoolId: 7, seed: 3);
    while (l.canSimWeek) {
      l.simWeek();
    }
    final live = Map.of(l.rivalryHeat)..removeWhere((_, v) => v < 1);
    l
      ..rivalryHeat.clear()
      ..rivalryHeatSeeded = false
      ..ensureRivalryHeat();
    for (final e in live.entries) {
      final a = e.key ~/ 100000, b = e.key % 100000;
      if (l.schoolById[a]!.nationalRival == b) continue; // the backfill also sets the tradition floor
      expect(l.heat(a, b), closeTo(e.value, 0.01));
    }
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.rivalryHeatSeeded, isTrue);
    expect(back.rivalryHeat.length, l.rivalryHeat.length);
  });
}
