import 'package:campus_dynasty/ui/screens/page_sections.dart';
import 'package:campus_dynasty/league/offseason.dart';

import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/selection.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/model/school.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/conference_tournament_screen.dart';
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

  test('the field: 68 - every conference champion plus the best NET rest; the First Four', () {
    final l = toWeek(35);
    // the First Four is its own round at the start of week 35: four games still to play, each pair's
    // first school holding its bracket slot
    expect(l.firstFourPending, isTrue);
    expect(l.firstFour.length, 4);
    expect(l.thisWeek.take(4), l.firstFour);
    for (final m in l.firstFour) {
      expect(m.away.seed, m.home.seed);
      expect(l.seedLabel(m.away), '${m.home.seed} (First Four)');
    }
    l.simWeek();
    expect(l.userWeek, 35, reason: 'the First Four does not end the week');
    expect(l.firstFourPending, isFalse);
    final r1 = l.nationalTournament.single;
    expect(r1.length, 32);
    final field = <School>[for (var i = 0; i < 32; i++) r1[i].home, for (var i = 31; i >= 0; i--) r1[i].away];
    expect(field.toSet().length, 64);
    // four First Four games, filed in week 35, each winner in the bracket and each loser out
    final ff = l.thisSeasonGames.where(l.isFirstFourGame).toList();
    expect(ff.length, 4);
    for (final g in ff) {
      expect(field.contains(g.result.winner), isTrue);
      expect(field.contains(g.result.loser), isFalse);
    }
    final ffLosers = {for (final g in ff) g.result.loser};
    // ...reported in Notifications
    final story = l.news.lastWhere((n) => n.story.startsWith('First Four: '));
    expect(l.notifications.contains(l.news.indexOf(story)), isTrue);
    for (final g in ff) {
      expect(story.story, contains(g.result.winner.school));
    }
    final entrants = {...field, ...ffLosers};
    expect(entrants.length, 68);
    final champs = [for (final c in l.conferences) l.conferenceChampion(c.name)!];
    expect(entrants.containsAll(champs), isTrue);
    // at-large bids go by the national ranking (the NET by then): everyone better-ranked than the worst
    // at-large team is in
    final atLarge = entrants.where((s) => !champs.contains(s)).toList();
    final worst = atLarge.map((s) => s.nationalRanking).reduce((a, b) => a > b ? a : b);
    expect(l.schools.where((s) => s.nationalRanking < worst).every(entrants.contains), isTrue);
    expect(atLarge.length, 68 - champs.length);
    // seeds by bracket position, 0 outside it
    for (var i = 0; i < 64; i++) {
      expect(field[i].seed, i ~/ 4 + 1);
    }
    // First Four losers keep the seed line they played for
    expect(l.schools.where((s) => !field.contains(s) && !ffLosers.contains(s)).every((s) => s.seed == 0), isTrue);
    expect(
      entrants.every((s) => s.tournamentAppearances == 1 && l.coachBySchool[s.id]!.tournamentAppearances == 1),
      isTrue,
    );
    final me = l.userSchool;
    if (field.contains(me)) {
      expect(
        l.news.lastWhere((n) => n.story.contains('National Tournament.')).story,
        'You are a ${me.seed} seed in the National Tournament.',
      );
    } else if (!ffLosers.contains(me)) {
      expect(l.news.any((n) => n.story == 'You have not received a bid to the National Tournament.'), isTrue);
    }
  });

  test('projected seeds before selection: the same rules with the conference leaders', () {
    final l = toWeek(20);
    final labels = {for (final s in l.schools) s.id: l.seedLabel(s)};
    final inField = labels.values.where((v) => RegExp(r'^\d+').hasMatch(v)).length;
    expect(inField, 68);
    expect(labels.values.where((v) => v.contains('First Four')).length, greaterThanOrEqualTo(8 + 4));
    // a team ranked inside the top 64 can still be out (automatic bids take places below it)
    for (final s in l.schools) {
      final p = l.projectedSeed(s);
      expect(p.seed == null, anyOf(labels[s.id] == 'Out', labels[s.id] == 'First Four Out'));
    }
  });

  test('six rounds, regions stay together, one champion, the NET moves through the tournament', () {
    final l = toWeek(35);
    // the NET keeps moving through the tournament (the original froze its poll)
    final before = {for (final s in l.schools) s.id: s.nationalRanking};
    l.simWeek(); // the First Four
    l.simWeek(); // the First Round
    expect({for (final s in l.schools) s.id: s.nationalRanking}, isNot(before));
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
    // six tournament wins lift the champion's NET
    expect(champ.nationalRanking, lessThanOrEqualTo(25));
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
    // the menu: one Tournaments entry (no separate tournament items), every tournament listed there
    expect(find.text('National Tournament'), findsNothing);
    await tester.tap(find.text('Tournaments'));
    await settle(tester);
    expect(find.text('Conference Tournament'), findsOneWidget);
    expect(find.text('NIT'), findsOneWidget);
    // the user's status in each: out of the conference tournament, and the national result or no bid
    expect(find.textContaining(RegExp(r'^(Out in the|Won in the|Champions|No bid|\d+ seed · )')), findsWidgets);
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
    await tester.pageBack(); // and Tournaments
    await settle(tester);

    await tester.tap(find.text('Sim Tournament'));
    await waitFor(tester, find.text('Championship Parade - 2019'));
    expect(find.text('Sim Tournament'), findsNothing);
    expect(find.text('Play Game'), findsNothing);
    expect(l.nationalChampion, isNotNull);
  });

  testWidgets('the bracket opens on the First Four while it is still to play', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    late League l;
    await tester.runAsync(() async => l = toWeek(35));
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const NationalTournamentScreen()));
    await settle(tester);
    expect(find.textContaining('First Four · '), findsNWidgets(4));
    expect(find.byTooltip('Watch Game Live'), findsWidgets);
  });

  test('the user\'s own First Four: its own game, saved while still to play, and in the season history', () {
    final l = toWeek(35);
    // take over a First Four school
    final m = l.firstFour.last;
    l.userCoach.userCoach = 0;
    l.userSchoolId = m.home.id;
    l.coachBySchool[m.home.id]!.userCoach = 1;
    expect(l.scheduledGame(l.userSchoolId, 35), m, reason: 'the next game is the First Four game');
    expect(l.currentWeekName, 'First Four');
    expect(l.userEliminated, isFalse);

    // a save made now keeps the First Four still to play
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.firstFourPending, isTrue);
    expect(
      [for (final x in back.firstFour) (x.home.id, x.away.id)],
      [for (final x in l.firstFour) (x.home.id, x.away.id)],
    );

    l.simWeek();
    final g = l.firstFourGame(m)!;
    final won = g.wonBy(l.userSchoolId);
    expect(
      l.news.any(
        (n) => n.story.startsWith(won ? 'You beat ' : 'You lost to ') && n.story.endsWith('in the First Four.'),
      ),
      isTrue,
    );
    expect(l.userEliminated, !won);
    l.simNationalTournamentToEnd();
    l.offseasonRecords();
    final row = l.schoolHistory.lastWhere((h) => h.school == l.userSchoolId);
    expect(row.firstFour, won ? 1 : 2);
    if (!won) expect(row.resultName, 'First Four');
    final (tw, _) = tournamentRecord([row]);
    expect(tw, won ? row.round : 0, reason: 'a First Four win counts as a tournament win');
  });

  testWidgets('a school in the First Four plays it live: Play Game opens the Gamecast of that game', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 7, seed: 21);
    while (!l.firstFourPending) {
      l.simWeek();
    }
    // make a First Four school the user's (its coach becomes the user's coach)
    final m = l.firstFour.first;
    final me = m.away;
    for (final c in l.coaches) {
      c.userCoach = 0;
    }
    l.coachBySchool[me.id]!.userCoach = 1;
    l.userSchoolId = me.id;
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    expect(find.text('Play Game'), findsOneWidget);
    expect(find.text('Sim First Four'), findsNothing);
    await tester.tap(find.text('Play Game'));
    await waitFor(tester, find.text('Gamecast'));
    final g = l.firstFourGame(m)!;
    expect(g.involves(me.id), isTrue);
    expect(find.byTooltip('Pause'), findsOneWidget); // played back live
    expect(l.firstFourPending, isFalse); // the First Four is done; the First Round is next
    expect(l.userWeek, conferenceChampionshipWeek + 1);
  });
}
