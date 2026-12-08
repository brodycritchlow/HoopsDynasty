// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/create/rivals.dart';
import 'package:campus_dynasty/data/custom_schools.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  late String text;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    text = File('assets/data/schools_default.txt').readAsStringSync();
  });

  test('generated national rivals look like the built-in ones', () {
    final l = League.create(data, userSchoolId: 0, seed: 1);
    final real = {for (final s in l.schools) s.id: s.nationalRival};
    for (final s in l.schools) {
      s.nationalRival = -1;
    }
    final pairs = NationalRivals.assign(l.schools, data);
    final paired = l.schools.where((s) => s.nationalRival >= 0).length;
    final sameState = pairs.where((p) => p.$1.homeState == p.$2.homeState).length;
    final matches = pairs.where((p) => real[p.$1.id] == p.$2.id).length;
    print('paired $paired / ${l.schools.length}, same state $sameState / ${pairs.length}, real pairs $matches');
    expect(paired, closeTo(l.schools.length * 0.4, 2));
    for (final (a, b) in pairs) {
      expect(a.conference, isNot(b.conference));
      expect(a.nationalRival, b.id);
      expect(b.nationalRival, a.id);
      expect(NationalRivals.miles(data, a.homeState, b.homeState), lessThanOrEqualTo(NationalRivals.maxMiles));
    }
    // the built-in universe: two in three pairs share a state
    expect(sameState / pairs.length, greaterThan(0.5));
  });

  test('a custom file without ooc_rival gets national rivals; named ones are kept', () {
    final custom = text.replaceFirst('CT.MA.RI;', 'CT.MA.RI, ooc_rival: Hadley;');
    final rows = readSchoolData(custom, defaults: data.schoolsList);
    final l = League.create(data.withSchools(rows), userSchoolId: 0, seed: 2);
    final storrs = l.schools.firstWhere((s) => s.school == 'Storrs');
    expect(l.schoolById[storrs.nationalRival]!.school, 'Hadley');
    expect(l.schools.where((s) => s.nationalRival >= 0).length, closeTo(l.schools.length * 0.4, 2));
    // the schedule's rivalry week pairs them
    final week = l.schedule[14];
    for (final s in l.schools.where((s) => s.nationalRival >= 0)) {
      expect(
        week.any((m) => m.home == s && m.away.id == s.nationalRival || m.away == s && m.home.id == s.nationalRival),
        isTrue,
        reason: s.school,
      );
    }
  });

  test('setting a national rival re-pairs and leaves the old partners without one', () {
    final l = League.create(data, userSchoolId: 0, seed: 1);
    final a = l.schools.firstWhere((s) => s.nationalRival >= 0);
    final oldA = l.schoolById[a.nationalRival]!;
    final b = l.schools.firstWhere((s) => s.nationalRival >= 0 && s != a && s != oldA && s.conference != a.conference);
    final oldB = l.schoolById[b.nationalRival]!;
    NationalRivals.set(l.schoolById, a, b);
    expect(a.nationalRival, b.id);
    expect(b.nationalRival, a.id);
    expect(oldA.nationalRival, -1);
    expect(oldB.nationalRival, -1);
    // never in the same conference
    final mate = l.schools.firstWhere((s) => s.conference == a.conference && s != a);
    NationalRivals.set(l.schoolById, a, mate);
    expect(a.nationalRival, -1);
    expect(b.nationalRival, -1);
    expect(NationalRivals.candidates(l.schools, data, a).every((s) => s.conference != a.conference), isTrue);
  });
}
