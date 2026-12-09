import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  testWidgets('the menu: grouped, no bottom-bar duplicates, one Tournaments page with the user\'s status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(() => GameData.load((n) => File('assets/data/$n.json').readAsString())))!;
    final l = League.create(data, userSchoolId: 0, seed: 3);
    for (var i = 0; i < 10; i++) {
      l.simWeek();
    }
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    final drawer = find.byType(Drawer);
    for (final item in [
      'School',
      'Strategy',
      'Rivalries',
      'Rankings',
      'Statistics',
      'Tournaments',
      'Awards',
      'History',
    ]) {
      expect(
        find.descendant(of: drawer, matching: find.text(item)),
        findsOneWidget,
        reason: item,
      );
    }
    expect(find.descendant(of: drawer, matching: find.text('YOUR PROGRAM')), findsOneWidget);
    expect(find.descendant(of: drawer, matching: find.text('LEAGUE')), findsOneWidget);
    for (final gone in ['Dashboard', 'News', 'National Tournament', 'Mid-Season Tournaments']) {
      expect(
        find.descendant(of: drawer, matching: find.text(gone)),
        findsNothing,
        reason: gone,
      );
    }
    await tester.tap(find.text('Tournaments'));
    await settle(tester);
    // mid-season: the event (or count); conference not set yet; a projected national seed; the NIT later
    expect(find.text('Mid-Season Tournaments'), findsOneWidget);
    expect(find.text('After the regular season'), findsOneWidget);
    expect(find.textContaining('Projected: '), findsOneWidget);
    expect(find.text('Selection after the conference tournaments'), findsOneWidget);
    // a tournament not set yet can't be opened
    await tester.tap(find.text('Conference Tournament'));
    await settle(tester);
    expect(find.text('Tournaments'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
