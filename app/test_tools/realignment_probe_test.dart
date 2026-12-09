// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/realignment.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/rivalry_heat.dart';
import 'package:campus_dynasty/model/school.dart';
import 'package:flutter_test/flutter_test.dart';

/// How often conference realignment happens over a long dynasty, and who moves.
void main() {
  test('realignment over 30 seasons', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final seed = int.tryParse(Platform.environment['SEED'] ?? '') ?? 77;
    final l = League.create(data, userSchoolId: 40, seed: seed);
    final conf = {for (final c in l.conferences) c.name: c.prestige};
    for (var year = 1; year <= 30; year++) {
      final newsBefore = l.news.length;
      while (l.canSimWeek) {
        l.simWeek();
      }
      final before = l.realignments.length;
      final cands = l.realignmentCandidates();
      l.offseasonRecords();
      if (cands.isNotEmpty) {
        print(
          'year $year candidates: ${cands.map((p) => '${p.$1.school}(${p.$1.prestige}, ${p.$1.conference} ${conf[p.$1.conference]}) <-> ${p.$2.school}(${p.$2.prestige}, ${p.$2.conference} ${conf[p.$2.conference]})').join('; ')}',
        );
      }
      for (final r in l.realignments.skip(before)) {
        print(
          'year $year ANNOUNCED ${l.schoolById[r.school]!.school}: ${r.from} -> ${r.to} (effective ${r.effective})',
        );
      }
      for (final n in l.news.skip(newsBefore)) {
        if (n.story.contains('national rivals') || n.story.contains('rivalry')) {
          print('year $year w${n.week} ${n.story}');
        }
      }
      for (final c in l.conferences) {
        final n = l.schools.where((s) => s.conference == c.name).length;
        expect(n, 16, reason: c.name);
      }
      for (final s in l.schools) {
        final r = l.schoolById[s.conferenceRival]!;
        expect(r.conference, s.conference, reason: '${s.school} rival');
        expect(r.conferenceRival, s.id);
        if (s.nationalRival >= 0) expect(l.schoolById[s.nationalRival]!.conference, isNot(s.conference));
      }
      if (year % 10 == 0) {
        final top =
            l.rivalryHeat.entries.where((e) => l.schoolById[e.key ~/ 100000]!.nationalRival != e.key % 100000).toList()
              ..sort((a, b) => b.value.compareTo(a.value));
        for (final e in top.take(10)) {
          final a = l.schoolById[e.key ~/ 100000]!, b = l.schoolById[e.key % 100000]!;
          String inc(School s) => s.nationalRival < 0 ? '-' : l.heat(s.id, s.nationalRival).toStringAsFixed(1);
          print(
            '  ${e.value.toStringAsFixed(1)} ${a.school}(${a.homeState}) - ${b.school}(${b.homeState})'
            '${a.nationalRival == b.id ? ' [rivals]' : ' inc ${inc(a)}/${inc(b)}'}',
          );
        }
        // the backfill from history alone lands near the live heat
        final live = Map.of(l.rivalryHeat);
        l
          ..rivalryHeat.clear()
          ..rivalryHeatSeeded = false
          ..ensureRivalryHeat();
        final keys = (live.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(10);
        print(
          '  backfill vs live (top 10): ${keys.map((e) => '${l.heat(e.key ~/ 100000, e.key % 100000).toStringAsFixed(1)}/${e.value.toStringAsFixed(1)}').join(' ')}',
        );
        l.rivalryHeat
          ..clear()
          ..addAll(live);
      }
      if (year == 30) break;
      l
        ..offseasonCoaches()
        ..finishCarousel()
        ..offseasonPlayers();
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      l
        ..coachRecruitingUpdate()
        ..newSeason();
      // conference weeks only pair conference mates
      for (var w = 15; w < 30; w++) {
        for (final m in l.schedule[w]) {
          expect(m.home.conference, m.away.conference);
        }
      }
    }
    final hot = l.rivalryHeat.values.toList()..sort();
    print('heat entries ${hot.length}, top ${hot.reversed.take(8).map((v) => v.toStringAsFixed(1)).join(' ')}');
    print('national rivals: ${l.schools.where((s) => s.nationalRival >= 0).length}');
    print('total moves: ${l.realignments.length}, done ${l.realignments.where((r) => r.done).length}');
  }, timeout: const Timeout(Duration(hours: 2)));
}
