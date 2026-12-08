import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/custom_schools.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:flutter_test/flutter_test.dart';

/// Memory and save size by season in a Division I-sized universe.
void main() {
  test('memory probe', () async {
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
    final l = League.create(data.withSchools(rows), userSchoolId: 5, seed: 3);
    for (var season = 1; season <= 4; season++) {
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
      l.coachRecruitingUpdate();
      final parts = leagueSaveParts(l);
      final save = spliceSave(jsonEncode(parts.rest), parts.games, parts.formerPlayers);
      final gz = gzip.encode(utf8.encode(save));
      // ignore: avoid_print
      print(
        'season $season: games ${l.games.length}, rss ${ProcessInfo.currentRss >> 20} MB (max ${ProcessInfo.maxRss >> 20}), '
        'save ${save.length >> 20} MB raw / ${gz.length >> 20} MB gz',
      );
      l.newSeason();
    }
  }, timeout: const Timeout(Duration(minutes: 30)));
}
