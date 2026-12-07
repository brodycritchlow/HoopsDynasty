import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays three seasons and prints a checksum of the save, to confirm a refactor changed nothing.
void main() {
  test('determinism checksum', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    for (var season = 1; season <= 3; season++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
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
    }
    final text = jsonEncode(leagueToSave(l));
    var h = 0;
    for (final c in text.codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    // ignore: avoid_print
    print('CHECKSUM ${text.length} $h');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
