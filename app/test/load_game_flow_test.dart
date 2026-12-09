import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/realignment.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle, waitFor;

void main() {
  testWidgets('Load Game: list, open, keep playing, quit, delete', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final tmp = Directory.systemTemp.createTempSync('cd_flow');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = SaveStore(() async => tmp);

    // a game in progress from an earlier session: week 4
    late League saved;
    await tester.runAsync(() async {
      final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
      saved = League.create(data, userSchoolId: 3, seed: 5);
      for (var i = 0; i < 3; i++) {
        saved.simWeek();
      }
      // a coach with a career beyond this program: the list shows the coach's record
      saved.userCoach
        ..wins += 500
        ..losses += 318;
      await store.save(saved);
    });
    final school = saved.userSchool;

    final state = AppState(saves: store)..seenTutorials.addAll(['dashboard', 'newCoach', 'newGame', 'chooseSchool']);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await tester.tap(find.text('Load Game'));
    await waitFor(tester, find.text(school.school));
    final coach = saved.userCoach;
    expect(find.text('${coach.wins}-${coach.losses}'), findsOneWidget);
    expect(find.text('${school.progw}-${school.progl}'), findsNothing);
    expect(find.textContaining(school.mascot), findsOneWidget);

    await tester.tap(find.text(school.school));
    await waitFor(tester, find.text('Week 4 - 2019'));
    expect(state.league!.userSchool.school, school.school);
    expect(state.league!.games.length, saved.games.length);

    // play on: Sim Game autosaves behind the spinner
    await tester.tap(find.text('Sim Game'));
    await waitFor(tester, find.text('Week 5 - 2019'));
    await tester.runAsync(() => state.save());
    final rows = (await tester.runAsync(() => store.list()))!;
    expect(rows.single.week, 5);

    // quit to the main menu and the save is still listed, now at week 5
    await tester.runAsync(() => state.closeLeague());
    await tester.pump();
    expect(find.text('New Game'), findsOneWidget);
    expect(find.text('About Hoops Dynasty'), findsNothing); // the About link is gone from the home screen
    await tester.tap(find.text('Load Game'));
    await waitFor(tester, find.textContaining('Week 5 - 2019'));

    // long-press -> delete
    await tester.longPress(find.text(school.school));
    await settle(tester);
    expect(find.text('Delete ${school.school} ${school.mascot} Save?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await waitFor(tester, find.text('No Saved Games'));
    expect(await tester.runAsync(() => store.list()), isEmpty);
  });

  testWidgets('Load Game with a conference invitation waiting: the page opens and stays open', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final tmp = Directory.systemTemp.createTempSync('cd_flow');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = SaveStore(() async => tmp);
    late League saved;
    await tester.runAsync(() async {
      final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
      saved = League.create(data, userSchoolId: 3, seed: 5);
      final me = saved.userSchool;
      final up = saved.conferences.firstWhere((c) => c.name != me.conference);
      final out = saved.schools.firstWhere((s) => s.conference == up.name);
      saved.conferenceInvitation = ConferenceInvitation(
        season: saved.userSeason,
        offers: [InvitationOffer(conference: up.name, outgoing: out.id)],
      );
      await store.save(saved);
    });
    final state = AppState(saves: store)..seenTutorials.addAll(['dashboard', 'newCoach', 'newGame', 'chooseSchool']);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await tester.tap(find.text('Load Game'));
    await waitFor(tester, find.text(saved.userSchool.school));
    await tester.tap(find.text(saved.userSchool.school));
    await waitFor(tester, find.text('Conference Invitation'));
    // the loading screen closing (and a moment later) must not close the page
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Conference Invitation'), findsOneWidget);
    await tester.tap(find.textContaining('Stay in the'));
    await settle(tester);
    expect(find.text('Conference Invitation'), findsNothing);
    expect(state.league!.conferenceInvitation, isNull);
  });
}
