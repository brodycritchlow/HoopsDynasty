import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/model/school.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle, waitFor;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League toWeek(int week, {int seed = 8, int user = 0}) {
    final l = League.create(data, userSchoolId: user, seed: seed);
    while (l.userWeek < week) {
      l.simWeek();
    }
    return l;
  }

  test('region titles match the original tournamentGameTitle table', () {
    const north = [0, 7, 8, 15, 16, 23, 24, 31], east = [1, 6, 9, 14, 17, 22, 25, 30];
    const south = [2, 5, 10, 13, 18, 21, 26, 29], west = [3, 4, 11, 12, 19, 20, 27, 28];
    for (final (name, ids) in [('North', north), ('East', east), ('South', south), ('West', west)]) {
      for (final i in ids) {
        expect(League.nationalGameTitle(1, i), '$name Round 1');
      }
    }
    // round 2 ids 32-47, Super Sixteen 48-55, Excellent Eight 56-59 (index within the round)
    expect(
      [for (var i = 0; i < 16; i++) League.nationalGameTitle(2, i).split(' ').first],
      [
        'North',
        'East',
        'South',
        'West',
        'West',
        'South',
        'East',
        'North',
        'North',
        'East',
        'South',
        'West',
        'West',
        'South',
        'East',
        'North',
      ],
    );
    expect(
      [for (var i = 0; i < 8; i++) League.nationalGameTitle(3, i)],
      [
        'North Super Sixteen',
        'East Super Sixteen',
        'South Super Sixteen',
        'West Super Sixteen',
        'West Super Sixteen',
        'South Super Sixteen',
        'East Super Sixteen',
        'North Super Sixteen',
      ],
    );
    expect(
      [for (var i = 0; i < 4; i++) League.nationalGameTitle(4, i)],
      ['North Excellent Eight', 'East Excellent Eight', 'South Excellent Eight', 'West Excellent Eight'],
    );
    expect(League.nationalGameTitle(5, 0), 'North vs. West Finishing Four');
    expect(League.nationalGameTitle(5, 1), 'South vs. East Finishing Four');
    expect(League.nationalGameTitle(6, 0), 'Terrific Two');
  });

  test('the field: top 64 plus every conference champion, seeded by position', () {
    final l = toWeek(35);
    final r1 = l.nationalTournament.single;
    expect(r1.length, 32);
    final field = <School>[for (var i = 0; i < 32; i++) r1[i].home, for (var i = 31; i >= 0; i--) r1[i].away];
    expect(field.toSet().length, 64);
    final champs = [for (final c in l.conferences) l.conferenceChampion(c.name)!];
    expect(field.toSet().containsAll(champs), isTrue);
    // at-large bids go by ranking: everyone better-ranked than the worst at-large team is in
    final atLarge = field.where((s) => !champs.contains(s)).toList();
    final worst = atLarge.map((s) => s.nationalRanking).reduce((a, b) => a > b ? a : b);
    expect(l.schools.where((s) => s.nationalRanking < worst).every(field.contains), isTrue);
    expect(atLarge.length, 64 - champs.length);
    // seeds by field position, 0 outside the field
    for (var i = 0; i < 64; i++) {
      expect(field[i].seed, i ~/ 4 + 1);
    }
    expect(l.schools.where((s) => !field.contains(s)).every((s) => s.seed == 0), isTrue);
    expect(
      field.every((s) => s.tournamentAppearances == 1 && l.coachBySchool[s.id]!.tournamentAppearances == 1),
      isTrue,
    );
    final me = l.userSchool;
    // (the week's awards follow the bid story, as in the original)
    expect(
      l.news.lastWhere((n) => n.story.contains('National Tournament.')).story,
      field.contains(me)
          ? 'You are a ${me.seed} seed in the National Tournament.'
          : 'You have not received a bid to the National Tournament.',
    );
  });

  test('six rounds, regions stay together, one champion, rankings unfreeze at the end', () {
    final l = toWeek(35);
    final frozen = {for (final s in l.schools) s.id: s.nationalRanking};
    l.simWeek();
    expect({for (final s in l.schools) s.id: s.nationalRanking}, frozen); // frozen during the tournament
    l.simNationalTournamentToEnd();
    expect(l.userWeek, 41);
    expect(l.canSimWeek, isFalse);
    expect(l.nationalTournament.map((r) => r.length), [32, 16, 8, 4, 2, 1]);
    for (var r = 2; r <= 4; r++) {
      for (var i = 0; i < l.nationalTournament[r - 1].length; i++) {
        final m = l.nationalTournament[r - 1][i];
        // both schools came out of games with the same region title
        String regionOf(School s) {
          final prev = l.nationalTournament[r - 2];
          final j = prev.indexWhere((p) => p.home == s || p.away == s);
          return League.nationalGameTitle(r - 1, j).split(' ').first;
        }

        expect(regionOf(m.home), regionOf(m.away));
        expect(League.nationalGameTitle(r, i).split(' ').first, regionOf(m.home));
      }
    }
    final ff = l.nationalTournament[4].expand((m) => [m.home, m.away]).toList();
    expect(ff.every((s) => s.finalFours == 1 && l.coachBySchool[s.id]!.finalFours == 1), isTrue);
    expect(l.schools.where((s) => s.finalFours > 0).length, 4);

    final champ = l.nationalChampion!;
    expect(champ.nationalTitles, 1);
    expect(l.coachBySchool[champ.id]!.nationalTitles, 1);
    expect(l.news.last.story, '${champ.id == l.userSchoolId ? 'You' : champ.school} won the National Tournament.');
    // the title game bonus in schoolRating (+49 champion, +36 runner-up) moves rankings after week 40
    expect({for (final s in l.schools) s.id: s.nationalRanking}, isNot(frozen));
    expect(champ.nationalRanking, lessThanOrEqualTo(4));
    expect(l.isSchoolEliminated(champ.id), isTrue); // week 41+: the season is over for everyone
  });

  test('an at-large team that lost its conference tournament is not eliminated', () {
    for (var seed = 1; seed < 60; seed++) {
      final l = League.create(data, userSchoolId: 0, seed: seed);
      while (l.userWeek <= 34) {
        l.simWeek();
      }
      final atLarge = [
        for (final m in l.nationalTournament.single) ...[m.home, m.away],
      ].where((s) => l.lastGame(s.id)!.wonBy(s.id) == false);
      if (atLarge.isEmpty) continue;
      expect(atLarge.every((s) => !l.isSchoolEliminated(s.id)), isTrue);
      return;
    }
    fail('no at-large team found');
  });

  test('the national bracket survives save -> load', () {
    final l = toWeek(37);
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(jsonEncode(leagueToSave(back)), jsonEncode(leagueToSave(l)));
    back.simNationalTournamentToEnd();
    expect(back.nationalChampion, isNotNull);
  });

  testWidgets('National Tournament screen and Sim Tournament to the title', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late League l;
    await tester.runAsync(() async {
      for (var seed = 1; seed < 40; seed++) {
        l = toWeek(36, seed: seed, user: 15);
        if (l.userEliminated) break;
      }
    });
    expect(l.userEliminated, isTrue);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    expect(find.text('National Second Round - 2019'), findsOneWidget);
    expect(find.text('Sim Tournament'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    expect(find.text('Conference Tournament'), findsNothing); // pages(): replaced from week 35
    await tester.tap(find.text('National Tournament'));
    await settle(tester);
    // opens on the Second Round: region titles, nothing played yet
    expect(find.textContaining('Round 2'), findsWidgets);
    expect(find.byTooltip('View Box Score'), findsNothing);
    await tester.fling(find.byType(TabBarView), const Offset(-400, 0), 1000);
    await settle(tester);
    expect(find.text('North Super Sixteen'), findsWidgets); // future placeholders
    expect(find.text('--'), findsWidgets);
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.text('Sim Tournament'));
    await waitFor(tester, find.text('Championship Parade - 2019'));
    expect(find.text('Sim Tournament'), findsNothing);
    expect(find.text('Play Game'), findsNothing);
    expect(l.nationalChampion, isNotNull);
  });
}
