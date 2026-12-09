import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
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

  test('week 30 builds 16-team brackets by conference standing: 1v16 ... 8v9', () {
    final l = toWeek(31);
    expect(l.conferenceTournament.keys.toSet(), l.conferences.map((c) => c.name).toSet());
    for (final rounds in l.conferenceTournament.values) {
      expect(rounds.length, 1);
      expect(
        [for (final m in rounds[0]) '${m.home.conferenceRanking}v${m.away.conferenceRanking}'],
        ['1v16', '2v15', '3v14', '4v13', '5v12', '6v11', '7v10', '8v9'],
      );
    }
    expect(l.thisWeek.length, l.conferences.length * 8);
    final me = l.userSchool;
    expect(
      l.news.any((n) => n.story == 'You are the ${me.conferenceRanking} seed in the ${me.conference} Tournament.'),
      isTrue,
    );
  });

  test('rounds advance outside-in, standings frozen, one champion per conference', () {
    final l = toWeek(31);
    final standings = {for (final s in l.schools) s.id: s.conferenceRanking};
    l.simConferenceTournamentToEnd();
    expect(l.userWeek, 35);
    expect(l.inConferenceTournament, isFalse);
    expect(l.nationalTournament, hasLength(1)); // nationalTournamentBuild ran after the finals
    // conference standings don't move during the tournament (simWeekUpdate(conference: true))
    expect({for (final s in l.schools) s.id: s.conferenceRanking}, standings);

    for (final c in l.conferences) {
      final rounds = l.conferenceTournament[c.name]!;
      expect(rounds.map((r) => r.length), [8, 4, 2, 1]);
      for (var r = 1; r < 4; r++) {
        final winners = [for (final m in rounds[r - 1]) l.playedGame(m.home.id, 30 + r)!.result.winner];
        final next = rounds[r];
        for (var i = 0; i < next.length; i++) {
          expect(next[i].home, winners[i]);
          expect(next[i].away, winners[winners.length - 1 - i]);
        }
      }
      final champ = l.conferenceChampion(c.name)!;
      expect(champ.conferenceTitles, 1);
      expect(l.coachBySchool[champ.id]!.conferenceTitles, 1);
      expect(l.schools.where((s) => s.conference == c.name && s.conferenceTitles > 0).length, 1);
    }
    final champ = l.conferenceChampion(l.userSchool.conference)!;
    final who = champ.id == l.userSchoolId ? 'You' : champ.school;
    expect(l.news.where((n) => n.story == '$who won the ${l.userSchool.conference} Tournament.').length, 1);
  });

  test('a user loss eliminates them, with the news line', () {
    // find a seed where the user loses before the final
    for (var seed = 1; seed < 40; seed++) {
      final l = toWeek(31, seed: seed, user: 15);
      while (l.inConferenceTournament && !l.userEliminated) {
        l.simWeek();
      }
      if (!l.userEliminated || l.userWeek > 34) continue;
      expect(l.news.last.story, 'You have been eliminated from the ${l.userSchool.conference} Tournament.');
      expect(l.scheduledGame(l.userSchoolId, l.userWeek), isNull);
      return;
    }
    fail('no early elimination found');
  });

  test('a bracket survives save -> load mid-tournament', () {
    final l = toWeek(33);
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(jsonEncode(leagueToSave(back)), jsonEncode(leagueToSave(l)));
    back.simConferenceTournamentToEnd();
    expect(back.conferences.every((c) => back.conferenceChampion(c.name) != null), isTrue);
  });

  testWidgets('dashboard: Sim Round / Sim Tournament once eliminated, bracket screen', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    late League l;
    await tester.runAsync(() async {
      for (var seed = 1; seed < 40; seed++) {
        l = toWeek(31, seed: seed, user: 15);
        l.simWeek();
        if (l.userEliminated) break;
      }
    });
    expect(l.userEliminated, isTrue);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    expect(find.text('Conference Quarterfinals - 2019'), findsOneWidget);
    expect(find.text('Sim Round'), findsOneWidget);
    expect(find.text('Sim Tournament'), findsOneWidget);
    expect(find.text('Play Game'), findsNothing);

    // drawer -> Tournaments -> Conference Tournament, opens on the Quarterfinals tab
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Tournaments'));
    await settle(tester);
    // the user is out: where it ended
    expect(find.textContaining('Out in the First Round'), findsOneWidget);
    await tester.tap(find.text('Conference Tournament'));
    await settle(tester);
    expect(find.text('Quarterfinal'), findsWidgets);
    expect(find.byTooltip('View Box Score'), findsNothing); // round 2 not played yet
    // the scrollable tab bar centres the current round, so swipe back to the First Round page
    await tester.fling(find.byType(TabBarView), const Offset(400, 0), 1000);
    await settle(tester);
    expect(find.byTooltip('View Box Score'), findsWidgets);
    expect(find.textContaining('F'), findsWidgets);
    await tester.pageBack();
    await settle(tester);
    await tester.pageBack(); // and Tournaments
    await settle(tester);

    // Sim Tournament plays it out
    await tester.tap(find.text('Sim Tournament'));
    await waitFor(tester, find.text('National First Round - 2019'));
    // national tournament: the First Four first (Sim First Four unless the user is in it), then still
    // Sim Round / Sim Tournament unless the user got a bid
    if (l.firstFourPending && l.firstFourOf(l.userSchoolId) == null) {
      expect(find.text('Sim First Four'), findsOneWidget);
      expect(find.text('Sim Tournament'), l.userEliminated ? findsOneWidget : findsNothing);
    } else {
      expect(find.text('Sim Round'), l.userEliminated ? findsOneWidget : findsNothing);
    }
    expect(l.conferences.every((c) => l.conferenceChampion(c.name) != null), isTrue);
  });
}
