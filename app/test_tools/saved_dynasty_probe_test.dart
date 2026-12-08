// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Read-only check of an exported save; progression runs in memory and never overwrites the source.
void main() {
  const directory = String.fromEnvironment('SAVE_BACKUP');
  const slot = int.fromEnvironment('SAVE_SLOT', defaultValue: 2);
  test('exported dynasty continues from coach upgrades through the draft', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = await SaveStore(() async => Directory(directory)).load(data, slot);
    expect(l.userWeek, coachProgressWeek);
    final timer = Stopwatch()..start();
    l.offseasonCoaches();
    print(
      'season ${l.userSeason}, ${l.schools.length} schools, ${l.games.length} games: '
      'coach update ${timer.elapsedMilliseconds}ms',
    );
    expect(l.carousel, isNotNull);
    expect(l.userWeek, coachProgressWeek + 1);
    l.finishCarousel();
    expect(l.userWeek, coachProgressWeek + 2);
    expect(l.coachBySchool.length, l.schools.length);
    print('Draft reached in ${timer.elapsedMilliseconds}ms');
  }, skip: directory.isEmpty ? 'Pass --dart-define=SAVE_BACKUP=<exported Documents directory>' : false);
}
