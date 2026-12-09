import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a save at the Retention screen right after the user was hired away, with players from his old
/// school in the portal wanting to follow him (coach followers). Simulated through the real flow:
/// season, carousel (the user takes the best open job), draft, retention.
///   flutter test test_tools/follower_save_test.dart --dart-define=OUT=`<dir>` --dart-define=SLOT=4
void main() {
  test('follower save', () async {
    const out = String.fromEnvironment('OUT');
    const slot = int.fromEnvironment('SLOT', defaultValue: 4);
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    for (var seed = 1; seed < 40; seed++) {
      // a mid-major coach, so the best open job is a step up
      final probe = League.create(data, userSchoolId: 0, seed: seed);
      final mid = ([...probe.schools]..sort((a, b) => a.prestige.compareTo(b.prestige)))[probe.schools.length ~/ 3];
      final l = League.create(data, userSchoolId: mid.id, seed: seed);
      while (l.canSimWeek) {
        l.simWeek();
      }
      l
        ..offseasonRecords()
        ..offseasonCoaches();
      final week = l.carousel!;
      final old = l.userSchool;
      final open = week.vacancies.where((id) => id != old.id).map((id) => l.schoolById[id]!).toList()
        ..sort((a, b) => b.prestige.compareTo(a.prestige));
      if (open.isEmpty || open.first.prestige <= old.prestige) continue;
      week.offer = open.first.id;
      l.acceptOffer();
      l
        ..finishCarousel()
        ..offseasonPlayers(interactive: true);
      final followers = l.recruits.where((r) => l.coachFollowers.contains(r.id)).toList();
      if (followers.length < 2) continue;
      l.saveId = slot;
      await SaveStore(() async => Directory(out)).save(l);
      // ignore: avoid_print
      print(
        'seed $seed: ${old.school} (${old.prestige}) -> ${l.userSchool.school} (${l.userSchool.prestige}); '
        'followers: ${[for (final r in followers) '${r.position} ${r.name} ovr ${r.overall}'].join(', ')}',
      );
      return;
    }
    fail('no seed gave followers');
  });
}
