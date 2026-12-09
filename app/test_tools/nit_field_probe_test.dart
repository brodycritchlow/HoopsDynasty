import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

/// Where the NIT field comes from by NET: best/worst NET in the field, the power-conference picks
/// below the line they would otherwise miss, and the 1 seeds' NET.
void main() {
  test('nit field', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    for (final seed in [31, 32, 33, 34]) {
      final l = League.create(data, userSchoolId: 0, seed: seed);
      while (l.userWeek <= conferenceChampionshipWeek) {
        l.simWeek();
      }
      final ranks = [for (final id in l.nitSeeds.keys) l.schoolById[id]!.nationalRanking]..sort();
      final ones = [
        for (final e in l.nitSeeds.entries)
          if (e.value == 1) l.schoolById[e.key]!.nationalRanking,
      ]..sort();
      final ncaaAtLargeWorst = [
        for (final m in l.nationalTournament.first) ...[m.home, m.away],
      ].map((s) => s.nationalRanking).reduce((a, b) => a > b ? a : b);
      // ignore: avoid_print
      print(
        'NIT seed $seed: NET ${ranks.first}-${ranks.last}, median ${ranks[16]}, 1 seeds $ones, '
        'last 5 ${ranks.skip(27).toList()}, NCAA lowest $ncaaAtLargeWorst',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
