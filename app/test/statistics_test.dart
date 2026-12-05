import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/statistics_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  testWidgets('Statistics: player scoring leaders, then schools', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 0, seed: 2);
    for (var i = 0; i < 5; i++) {
      l.simWeek();
    }
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Statistics'));
    await settle(tester);
    final players = [for (final r in l.rosters.values) ...r]
      ..sort((a, b) => playerPerGame(b, 0).compareTo(playerPerGame(a, 0)));
    expect(find.text(players.first.name), findsOneWidget);
    expect(find.textContaining('(1)'), findsOneWidget);
    await tester.tap(find.byTooltip('Type'));
    await settle(tester);
    final best = ([
      ...l.schools,
    ]..sort((a, b) => schoolPerGame(l, b)['points']!.compareTo(schoolPerGame(l, a)['points']!))).first;
    expect(find.text(best.school), findsOneWidget);
  });
}
