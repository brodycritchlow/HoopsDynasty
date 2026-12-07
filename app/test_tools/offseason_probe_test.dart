// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 0, seed: 8);
    for (var season = 1; season <= 3; season++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
      final champ = l.nationalChampion!;
      final ovrBefore = {for (final s in l.schools) s.id: s.overall};
      l.offseasonRecords();
      final changes =
          l.schoolHistory.where((h) => h.season == season).map((h) => h.prestigeAfter - h.prestigeBefore).toList()
            ..sort();
      final up = l.userUpgradePoints;
      l.offseasonCoaches();
      final picks = l.draft.length;
      final seniors = l.schools.fold<int>(0, (a, s) => a + l.rosters[s.id]!.where((p) => p.gradeid == 4).length);
      final dep = l.offseasonPlayers();
      l.newSeason();
      final sizes = [for (final s in l.schools) l.rosters[s.id]!.length]..sort();
      final ovrAfter = [for (final s in l.schools) s.overall - ovrBefore[s.id]!]..sort();
      print(
        'season $season: champ ${champ.school} (prestige now ${champ.prestige}); prestige change min ${changes.first} median ${changes[changes.length ~/ 2]} max ${changes.last}; '
        'user pts $up; draft $picks picks (${dep.where((d) => d.reason == "Drafted").length} drafted, ${dep.where((d) => d.reason == "Graduated").length} graduated, seniors $seniors); '
        'roster sizes ${sizes.first}..${sizes.last}; team ovr change ${ovrAfter.first}..${ovrAfter.last} median ${ovrAfter[ovrAfter.length ~/ 2]}',
      );
      final cs = l.coaches.map((c) => c.off).toList()..sort();
      print(
        '   coach off ${cs.first}..${cs.last}; week ${l.userWeek} season ${l.userSeason}; top5 ${l.schools.where((s) => s.nationalRanking <= 5).map((s) => '${s.nationalRanking}.${s.school}(${s.prestige})').join(', ')}',
      );
    }
  });
}
