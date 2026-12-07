// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/rankings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 3);
    final sw = Stopwatch();
    for (final stop in [1, 10, 30]) {
      while (l.userWeek <= stop) {
        sw.start();
        l.simWeek();
        sw.stop();
      }
      final top = [...l.schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
      final idx = SeasonIndex(l);
      print('after week $stop:');
      for (final s in top.take(12)) {
        print(
          '  #${s.nationalRanking.toString().padLeft(2)} ${s.school.padRight(16)} ${s.record.padLeft(5)} ovr ${s.overall} pre #${s.initialNationalRanking} rating ${l.schoolRating(s, idx).toStringAsFixed(1)} rpi ${l.rpi(s, idx)}',
        );
      }
      final unranked = l.schools.where((s) => s.nationalRanking > 25 && s.ssnl == 0 && s.ssnw >= 5).length;
      print('  unbeaten (5+ wins) outside top 25: $unranked');
    }
    print('ranking time ${sw.elapsedMilliseconds / 30} ms/week incl. games');
    final conf = l.schools.where((s) => s.conference == l.userSchool.conference).toList()
      ..sort((a, b) => a.conferenceRanking.compareTo(b.conferenceRanking));
    final idx = SeasonIndex(l);
    for (final s in conf) {
      print(
        '  conf ${s.conferenceRanking} ${s.school} ${l.conferenceWinPercentage(s, idx)} ${s.record} #${s.nationalRanking}',
      );
    }
  });
}
