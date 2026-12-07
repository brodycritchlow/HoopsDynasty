import 'dart:io';

import 'package:campus_dynasty/data/custom_schools.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  late String text;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    text = File('assets/data/schools_default.txt').readAsStringSync();
  });

  test('readSchoolData reproduces the default universe', () {
    final rows = readSchoolData(text, defaults: data.schoolsList);
    expect(rows, hasLength(256));
    // the bundled TXT and the hard-coded schoolsList differ in two rows in the original itself
    // (Brooklyn Blackbirds / Sharks; Fort Wayne / Brookside Mastadons)
    for (var i = 0; i < 256; i++) {
      if (i == 11 || i == 152) continue;
      final a = rows[i], b = data.schoolsList[i];
      for (final k in ['school', 'mascot', 'abbreviation', 'conference', 'prestige', 'state', 'states']) {
        expect(a[k], b[k], reason: '$i $k');
      }
    }
    expect(validateSchools(rows, data.states), isEmpty);
  });

  test('validation messages', () {
    final rows = readSchoolData(text, defaults: data.schoolsList);
    rows[0]['abbreviation'] = 'X';
    rows[1]['prestige'] = '99';
    rows[2]['state'] = 'ZZ';
    final errors = validateSchools(rows.take(255).toList(), data.states);
    expect(errors.any((e) => e.startsWith('Invalid abbreviation (X)')), isTrue);
    expect(errors.any((e) => e.startsWith('Invalid prestige (99)')), isTrue);
    expect(errors.any((e) => e.startsWith('Invalid home state (ZZ)')), isTrue);
    // any universe size from 32 up, conferences of 4-20
    expect(errors.any((e) => e.startsWith('Invalid number of schools')), isFalse);
    expect(validateSchools(rows.take(20).toList(), data.states).any((e) => e.contains('at least 32 schools')), isTrue);
    final tiny = readSchoolData(text, defaults: data.schoolsList).take(40).toList();
    for (var i = 0; i < 3; i++) {
      tiny[i]['conference'] = 'Tiny';
    }
    expect(validateSchools(tiny, data.states).any((e) => e.contains('Tiny (3)')), isTrue);
  });

  test('a renamed custom universe plays a season with arch rivals in conference', () {
    final custom = text
        .replaceAll('Storrs, Huskies', 'Gotham, Knights')
        .replaceFirst('PA.NY.NJ.DE.MD.DC;', 'PA.NY.NJ.DE.MD.DC, ic_rival: Gotham, font: 3;');
    final rows = readSchoolData(custom, defaults: data.schoolsList);
    expect(validateSchools(rows, data.states), isEmpty);
    final l = League.create(data.withSchools(rows), userSchoolId: 0, seed: 2);
    expect(l.userSchool.school, 'Gotham');
    expect(l.schoolById[1]!.conferenceRival, 0);
    expect(l.schoolById[1]!.font, '3');
    for (final s in l.schools) {
      final r = l.schoolById[s.conferenceRival]!;
      expect(r.conference, s.conference);
      expect(r.conferenceRival, s.id);
    }
    while (l.canSimWeek) {
      l.simWeek();
    }
    expect(l.nationalChampion, isNotNull);
  });

  test('a Division I-sized universe (~360 schools, 31 conferences of 8-18) plays a season and offseason', () {
    final base = readSchoolData(text, defaults: data.schoolsList);
    final rows = <Map<String, dynamic>>[];
    final sizes = [for (var c = 0; c < 31; c++) 8 + (c * 7) % 11]; // 8..18
    var id = 0;
    for (var c = 0; c < sizes.length; c++) {
      for (var k = 0; k < sizes[c]; k++) {
        final src = Map<String, dynamic>.from(base[id % base.length]);
        rows.add(
          src
            ..['id'] = id
            ..['school'] = 'School $id'
            ..['abbreviation'] = 'S$id'
            ..['conference'] = 'Conf $c'
            ..['icRival'] = null
            ..['oocRival'] = null,
        );
        id++;
      }
    }
    expect(validateSchools(rows, data.states), isEmpty);
    final l = League.create(data.withSchools(rows), userSchoolId: 5, seed: 3);
    expect(l.schools.length, rows.length);
    // every school plays at most once a week and its whole conference once
    for (var w = 1; w <= 30; w++) {
      final ids = [
        for (final m in l.weekGames(w)) ...[m.home.id, m.away.id],
      ];
      expect(ids.toSet().length, ids.length, reason: 'week $w');
    }
    for (final s in l.schools.take(40)) {
      final confOpp = <int>{};
      for (var w = 1; w <= 30; w++) {
        final m = l.scheduledGame(s.id, w);
        if (m == null) continue;
        final o = m.home.id == s.id ? m.away : m.home;
        if (o.conference == s.conference) confOpp.add(o.id);
      }
      expect(confOpp.length, l.schools.where((x) => x.conference == s.conference).length - 1, reason: s.school);
    }
    while (l.canSimWeek) {
      l.simWeek();
    }
    expect(l.nationalChampion, isNotNull);
    for (final c in l.conferences) {
      expect(l.conferenceChampion(c.name), isNotNull, reason: c.name);
    }
    expect(l.rankScale, rows.length);
    // the offseason on the big universe: class of 3 per school, carousel, draft, recruiting, new season
    expect(l.recruits.length, rows.length * 3);
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l
      ..coachRecruitingUpdate()
      ..newSeason();
    expect(l.userSeason, 2);
    expect(l.recruits.length, rows.length * 3);
    for (final s in l.schools) {
      expect(l.coaches.where((c) => c.schoolid == s.id), hasLength(1), reason: s.school);
      expect(l.rosters[s.id]!.where((p) => p.onScholarship == 1).length, lessThanOrEqualTo(13), reason: s.school);
    }
  });
}
