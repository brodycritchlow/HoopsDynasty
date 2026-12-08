import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/rivalry_heat.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  testWidgets('the Rivalries page shows the user\'s heat and the nation\'s', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 7, seed: 3)..rivalryHeatSeeded = true;
    final me = l.userSchool;
    final other = l.schools.firstWhere(
      (s) => s.conference != me.conference && s.id != me.nationalRival && s.nationalRival < 0,
    );
    l.rivalryHeat[RivalryHeat.heatKey(me.id, other.id)] = 3.4;
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Rivalries'));
    await settle(tester);
    expect(find.text('Heating Up'), findsOneWidget);
    expect(find.text(other.school), findsOneWidget);
    expect(find.text('Brewing'), findsWidgets);
    expect(find.text('3.4'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Nation'));
    await settle(tester);
    expect(find.text('Hottest Pairs'), findsOneWidget);
    expect(
      find.text('${me.school} - ${other.school}').evaluate().length +
          find.text('${other.school} - ${me.school}').evaluate().length,
      1,
    );
    await tester.tap(find.byTooltip('How heat works'));
    await settle(tester);
    expect(find.text('Rivalry Heat'), findsOneWidget);
  });
}
