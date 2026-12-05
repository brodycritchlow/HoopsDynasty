import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('three-season health check', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    final problems = <String>[];
    void check(bool ok, String what) {
      if (!ok) problems.add('season ${l.userSeason} week ${l.userWeek}: $what');
    }

    for (var season = 1; season <= 3; season++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
      check(l.nationalChampion != null, 'no national champion');
      check(l.seasonAwards.any((a) => a.season == l.userSeason && a.conference == null), 'no national awards');
      for (final s in l.schools) {
        check(s.ssnw + s.ssnl >= 30, '${s.school} played ${s.ssnw + s.ssnl}');
      }
      l
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel();
      for (final s in l.schools) {
        check(l.coaches.where((c) => c.schoolid == s.id).length == 1, '${s.school} coaches');
      }
      check(l.coaches.where((c) => c.userCoach == 1).length == 1, 'user coaches');
      check(l.draft.length <= 60, 'draft ${l.draft.length}');
      l.offseasonPlayers();
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      // scholarships before signing: grade 2+ on scholarship + commits
      final over = [
        for (final s in l.schools)
          if (l.scholarshipsUsed(s) > 13) '${s.abbr}:${l.scholarshipsUsed(s)}',
      ];
      check(over.isEmpty, 'over 13 scholarships at review: ${over.take(8).join(' ')} (${over.length})');
      l
        ..coachRecruitingUpdate()
        ..newSeason();
      final sizes = [for (final s in l.schools) l.rosters[s.id]!.length];
      check(sizes.reduce(math.min) >= 10, 'smallest roster ${sizes.reduce(math.min)}');
      final schol = {for (final s in l.schools) s.abbr: l.rosters[s.id]!.where((p) => p.onScholarship == 1).length};
      final big = schol.entries.where((e) => e.value > 13).map((e) => '${e.key}:${e.value}').toList();
      check(big.isEmpty, 'over 13 on scholarship after signing: ${big.take(8).join(' ')} (${big.length})');
      final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
      check(jsonEncode(leagueToSave(back)) == jsonEncode(leagueToSave(l)), 'save round trip differs');
    }
    // ignore: avoid_print
    expect(problems, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 20)));
}
