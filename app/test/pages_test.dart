import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/coach_page.dart';
import 'package:campus_dynasty/ui/screens/conference_page.dart';
import 'package:campus_dynasty/ui/screens/rankings_screen.dart';
import 'package:campus_dynasty/ui/screens/roster_screen.dart';
import 'package:campus_dynasty/ui/screens/school_page.dart';
import 'package:campus_dynasty/ui/style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late League l;
  setUpAll(() async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    l = League.create(data, userSchoolId: 0, seed: 9);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l
      ..coachRecruitingUpdate()
      ..newSeason();
    for (var i = 0; i < 4; i++) {
      l.simWeek();
    }
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => page));
    await settle(tester);
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.ensureVisible(find.widgetWithText(Tab, name));
    await settle(tester);
    await tester.tap(find.widgetWithText(Tab, name));
    await settle(tester);
  }

  testWidgets('School page: all eight tabs', (tester) async {
    final s = l.userSchool;
    await show(tester, SchoolPage(school: s));
    expect(find.text('Head Coach'), findsOneWidget);
    await tester.dragUntilVisible(find.text('Rankings Power Index'), find.byType(ListView).last, const Offset(0, -300));
    expect(find.text('Rankings Power Index'), findsOneWidget);
    await tab(tester, 'Statistics');
    expect(find.text('Season Stats'), findsOneWidget);
    await tab(tester, 'History');
    expect(find.text('${l.userSeason - 1 + 2018}'), findsOneWidget);
    await tab(tester, 'Records');
    expect(find.text('Program Records'), findsOneWidget);
    await tab(tester, 'Hall of Fame');
    await tab(tester, 'Draft');
    final drafted = l.draftHistory.any((d) => d.school == s.id);
    expect(find.text(drafted ? 'Drafted Players' : 'No Players Drafted'), findsOneWidget);
  });

  testWidgets('Coach page: overview, history, hall of fame', (tester) async {
    final c = l.coachBySchool[5]!;
    await show(tester, CoachPage(coach: c));
    expect(find.text('Information'), findsOneWidget);
    await tester.dragUntilVisible(find.text('Rating'), find.byType(ListView).first, const Offset(0, -300));
    expect(find.text('Recruiting'), findsOneWidget);
    await tab(tester, 'History');
    if (l.schoolHistory.any((h) => h.coach == c.id)) expect(find.text('History'), findsWidgets);
    await tab(tester, 'Hall of Fame');
  });

  testWidgets('Conference page: standings, history, records, hall of fame', (tester) async {
    final conf = l.userSchool.conference;
    await show(tester, ConferencePage(conference: conf));
    expect(find.text(l.standings(conf).first.school), findsOneWidget);
    await tab(tester, 'History');
    final champ = l.schoolHistory.where((h) => h.conferenceRound == 5 && l.schoolById[h.school]!.conference == conf);
    if (champ.isNotEmpty) expect(find.textContaining(l.schoolById[champ.first.school]!.school), findsWidgets);
    await tab(tester, 'Records');
    expect(find.text('Game Records'), findsOneWidget);
  });

  testWidgets('Player page: overview, ratings, statistics, game log, history', (tester) async {
    final p = l.rosters[l.userSchoolId]!.firstWhere((p) => l.playerHistory.any((h) => h.player == p.id));
    await show(tester, PlayerScreen(player: p, school: l.userSchool));
    // header: Grade · face · Position
    expect(find.text('Grade'), findsWidgets);
    expect(find.byType(PlayerAvatar), findsOneWidget);
    expect(find.text('Information'), findsOneWidget);
    await tab(tester, 'Ratings');
    expect(find.text('Interior Defense'), findsOneWidget);
    await tab(tester, 'Statistics');
    expect(find.text('Season Averages'), findsOneWidget);
    await tab(tester, 'Games');
    expect(find.textContaining('P: '), findsWidgets);
    await tab(tester, 'History');
    expect(find.text('${l.userSeason - 1 + 2018}'), findsOneWidget);
  });

  testWidgets('Rankings: National tab, then a conference tab with its page link', (tester) async {
    await show(tester, const RankingsScreen());
    final first = ([...l.schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking))).first;
    expect(find.text(first.school), findsOneWidget);
    await tab(tester, l.userSchool.conference);
    expect(find.text('${l.userSchool.conference} Conference'), findsOneWidget);
    await tester.tap(find.text('${l.userSchool.conference} Conference'));
    await settle(tester);
    expect(find.widgetWithText(Tab, 'Schools'), findsOneWidget);
  });
}
