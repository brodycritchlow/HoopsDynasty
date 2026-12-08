import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/transfers.dart';
import 'package:campus_dynasty/data/custom_schools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recruiting timing', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final text = await File('assets/data/schools_default.txt').readAsString();
    final base = readSchoolData(text, defaults: data.schoolsList);
    final rows = <Map<String, dynamic>>[];
    final sizes = [for (var c = 0; c < 31; c++) 8 + (c * 7) % 11];
    var id = 0;
    for (var c = 0; c < sizes.length; c++) {
      for (var k = 0; k < sizes[c]; k++) {
        rows.add(
          Map<String, dynamic>.from(base[id % base.length])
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
    final big = Platform.environment['BIG'] == '1';
    final l = big
        ? League.create(data.withSchools(rows), userSchoolId: 5, seed: 3)
        : League.create(data, userSchoolId: 7, seed: 77);
    for (var season = 1; season <= 3; season++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
      l
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel();
      final sw = Stopwatch()..start();
      int lap() {
        final t = sw.elapsedMilliseconds;
        sw.reset();
        return t;
      }

      l.offseasonPlayers(interactive: true);
      final a = lap();
      l.startRecruiting();
      final d = lap();
      final weeks = <int>[];
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
        weeks.add(lap());
      }
      l.coachRecruitingUpdate();
      final e = lap();
      final fp = Object.hashAll([for (final r in l.recruits) Object.hash(r.id, r.committed)]);
      // ignore: avoid_print
      print('season $season fingerprint $fp');
      // ignore: avoid_print
      print(
        'season $season recruits ${l.recruits.length} history ${l.playerHistory.length}: departures+retention $a, '
        'portal+targets $d, weeks $weeks, signing $e (ms)',
      );
      l.newSeason();
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
