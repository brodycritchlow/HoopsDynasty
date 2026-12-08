import 'dart:io';

import 'package:campus_dynasty/create/league_create.dart';
import 'package:campus_dynasty/create/player_create.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/engine/game_engine.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/model/player.dart';
import 'package:campus_dynasty/util/helpers.dart';
import 'package:flutter_test/flutter_test.dart';

Future<GameData> loadData() => GameData.load((n) => File('assets/data/$n.json').readAsString());

void main() {
  late GameData data;
  setUpAll(() async => data = await loadData());

  group('data', () {
    test('256 schools in 16 conferences of 16, symmetric rivals', () {
      expect(data.schoolsList.length, 256);
      final byConf = <String, int>{};
      for (final s in data.schoolsList) {
        byConf[s['conference'] as String] = (byConf[s['conference']] ?? 0) + 1;
      }
      expect(byConf.length, 16);
      expect(byConf.values.every((n) => n == 16), isTrue);
      data.inConferenceArchRivals.forEach((k, v) => expect(data.inConferenceArchRivals[v], k));
      data.outConferenceRivals.forEach((k, v) => expect(data.outConferenceRivals[v], k));
    });
  });

  group('player creation', () {
    test('ratings bounded, heights and positions sane', () {
      final f = LeagueFactory(data, Rng(1));
      final school = f.createSchools()[1];
      final pf = PlayerFactory(data, Rng(2));
      for (var pos = 1; pos <= 5; pos++) {
        for (var i = 0; i < 40; i++) {
          final p = pf.createPlayerInit(school, pos, 1 + i % 4, 10, i, i % 3);
          for (final r in [
            p.sho,
            p.ins,
            p.mid,
            p.tpt,
            p.drb,
            p.pas,
            p.reb,
            p.ped,
            p.ind,
            p.stl,
            p.blk,
            p.overall,
            p.offense,
            p.defense,
            p.pot,
            p.pro,
          ]) {
            expect(r, inInclusiveRange(40, 99));
          }
          expect(p.heightInches, inInclusiveRange(68 + pos, 77 + pos));
          expect(p.position, data.positionMap[pos]);
          expect(p.archetype, inInclusiveRange(0, 4));
          expect(p.appearance.split('_').length, 4);
          expect(p.name.length, greaterThan(2));
        }
      }
    });

    test('centers out-rebound point guards on average', () {
      final school = LeagueFactory(data, Rng(1)).createSchools()[0];
      final pf = PlayerFactory(data, Rng(3));
      double avg(int pos, int Function(Player) f) =>
          List.generate(200, (i) => f(pf.createPlayerInit(school, pos, 2, 1, i, 0))).reduce((a, b) => a + b) / 200;
      expect(avg(5, (p) => p.reb), greaterThan(avg(1, (p) => p.reb) + 10));
      expect(avg(1, (p) => p.drb), greaterThan(avg(5, (p) => p.drb) + 10));
    });
  });

  group('league creation', () {
    late League league;
    setUpAll(() => league = League.create(data, userSchoolId: 1, seed: 42));

    test('rosters: 15 players, depth chart, 40 minutes per position, 3 walk-ons', () {
      for (final s in league.schools) {
        final r = league.rosters[s.id]!;
        expect(r.length, 15);
        for (var pos = 1; pos <= 5; pos++) {
          final g = r.where((p) => p.role == pos).toList();
          expect(g.map((p) => p.lineup).toSet(), {1, 2, 3});
          expect(g.fold<int>(0, (a, p) => a + p.minutes), 40);
          final starter = g.firstWhere((p) => p.lineup == 1);
          expect(starter.minutes, inInclusiveRange(20, 35));
          expect(g.every((p) => p.overall <= starter.overall), isTrue);
        }
        expect(r.where((p) => p.onScholarship == 0).length, 3);
        expect(r.map((p) => int.parse(p.jersey)).toSet().length, 15);
        expect(s.overall, inInclusiveRange(40, 99));
      }
      expect(league.coaches.length, 256);
      expect(league.userCoach.userCoach, 1);
    });

    test('rankings are a permutation', () {
      expect(league.schools.map((s) => s.nationalRanking).toSet().length, 256);
      expect(league.top25.first.nationalRanking, 1);
    });

    test('schedule: 30 weeks, everyone plays once a week, structure by week type', () {
      final sch = league.schedule;
      expect(sch.length, 30);
      // weeks 6-7: mid-season tournament schools wait for their next round (set as results come in)
      final inEvents = league.events.length * 8;
      for (var w = 0; w < 30; w++) {
        final later = w == 5 || w == 6;
        expect(sch[w].length, later ? 128 - inEvents ~/ 2 : 128, reason: 'week $w');
        final ids = sch[w].expand((m) => [m.home.id, m.away.id]).toList();
        expect(ids.toSet().length, later ? 256 - inEvents : 256, reason: 'week $w');
      }
      for (var w = 15; w < 29; w++) {
        expect(sch[w].every((m) => m.home.conference == m.away.conference), isTrue, reason: 'week $w');
      }
      expect(sch[29].every((m) => m.home.conferenceRival == m.away.id), isTrue);
      expect(sch[14].where((m) => m.home.nationalRival == m.away.id).length, 52);
      for (final s in league.schools) {
        final conf = <int>[];
        for (var w = 15; w < 30; w++) {
          final m = sch[w].firstWhere((m) => m.home.id == s.id || m.away.id == s.id);
          conf.add(m.home.id == s.id ? m.away.id : m.home.id);
        }
        // The original greedy round-robin (5 retries, then any opponent) can repeat a foe late in
        // conference play; ~3% of conference slots in practice.
        expect(conf.toSet().length, greaterThanOrEqualTo(11), reason: '${s.school} conference foes');
        expect(conf.last, s.conferenceRival);
        // non-conference venues follow prestige (not in the original): big programs host ~20 of 30,
        // low-majors ~11 (schedule_hosting_test.dart checks the shares)
        final homes = sch.where((w) => w.any((m) => m.home.id == s.id)).length;
        expect(homes, inInclusiveRange(8, 22), reason: '${s.school} home games');
      }
    });
  });

  group('game engine', () {
    test('box score invariants over many games', () {
      final league = League.create(data, userSchoolId: 0, seed: 7);
      final rng = Rng(11);
      for (var i = 0; i < 60; i++) {
        final week = league.schedule[i % 30];
        final m = week[i % week.length];
        final r = GameEngine(rng, userWeek: 1 + i % 30, momentum: (_) => 0).play(
          m.home,
          m.away,
          league.coachBySchool[m.home.id]!,
          league.coachBySchool[m.away.id]!,
          league.rosters[m.home.id]!,
          league.rosters[m.away.id]!,
        );
        expect(r.homeScore, isNot(r.awayScore));
        for (final side in [(r.home, r.homeRoster, r.homeBox), (r.away, r.awayRoster, r.awayBox)]) {
          final box = side.$3;
          final players = side.$2.map((p) => r.playerBox[p.id]!).toList();
          num sum(String k) => players.fold<num>(0, (a, b) => a + b[k]!);
          expect(sum('points'), box['points']);
          expect(sum('rebounds'), box['rebounds']);
          expect(sum('assists'), box['assists']);
          expect(box['fgm']!, lessThanOrEqualTo(box['fga']!));
          expect(box['tpm']!, lessThanOrEqualTo(box['tpa']!));
          expect(box['offensiveRebounds']! + box['defensiveRebounds']!, box['rebounds']);
          final minutes = sum('minutes');
          expect(minutes, closeTo(200 + 25 * r.overtimes, 0.01));
          expect(box['points'], 2 * box['fgm']! + box['tpm']! + box['ftm']!);
        }
        expect(r.feed.first.event, startsWith('Jump Ball won by'));
      }
    });
  });

  group('season', () {
    test('full regular season: records add up, scoring is basketball-like', () {
      final league = League.create(data, userSchoolId: 3, seed: 99);
      var points = 0, teamGames = 0, possessions = 0;
      while (!league.regularSeasonOver) {
        for (final r in league.simWeek()) {
          points += r.homeScore + r.awayScore;
          teamGames += 2;
          possessions += (r.homeBox['fga']! + r.awayBox['fga']! + r.homeBox['turnovers']! + r.awayBox['turnovers']!)
              .toInt();
        }
      }
      expect(league.userWeek, 31);
      expect(league.games.length, 30 * 128);
      for (final s in league.schools) {
        expect(s.ssnw + s.ssnl, 30);
      }
      final ppg = points / teamGames;
      // ignore: avoid_print
      print(
        'avg points per team-game: ${ppg.toStringAsFixed(1)}, '
        'fga+tov per team-game: ${(possessions / teamGames).toStringAsFixed(1)}',
      );
      expect(ppg, inInclusiveRange(45, 110));
      final p = league.rosters[3]!.firstWhere((p) => p.lineup == 1);
      expect(p.ssng, greaterThan(20));
      expect(league.momentum(league.userSchool).isFinite, isTrue);
    });
  });
}
