import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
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

  Future<(AppState, League)> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 4, seed: 3);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    return (state, l);
  }

  testWidgets('the original layout: global and save settings', (tester) async {
    final (state, l) = await open(tester);
    expect(find.text('Global Settings'), findsOneWidget);
    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Save Settings'), findsOneWidget);
    expect(find.text('Your players will be automatically upgraded as they gain experience.'), findsOneWidget);
    expect(find.textContaining('Your coach will not retire when turning 75.'), findsOneWidget);
    expect(find.text('Sim Season'), findsOneWidget);
    expect(find.text('Sim Regular Season'), findsOneWidget);

    await tester.tap(find.text('Auto Upgrade'));
    await settle(tester);
    expect(l.options.autoUpgrade, isTrue);
    await tester.tap(find.text('Unlimited Age'));
    await settle(tester);
    expect(l.options.unlimitedAge, isTrue);
    await tester.tap(find.text('Dark Mode'));
    await settle(tester);
    expect(state.dark, isTrue);
  });

  testWidgets('Sim Regular Season stops after week 30 and returns to the dashboard', (tester) async {
    final (_, l) = await open(tester);
    await tester.tap(find.text('Sim Regular Season'));
    await waitFor(tester, find.text('Conference First Round - 2019'));
    expect(l.userWeek, 31);
    expect(find.text('Play Game'), findsOneWidget); // back on the dashboard
  });

  testWidgets('Sim Season plays through the national title; cancel stops it early', (tester) async {
    final (state, l) = await open(tester);
    await tester.tap(find.text('Sim Season'));
    // let the route finish sliding in (weeks are being simulated meanwhile)
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Simulating Season...'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel Simulation'));
    await tester.pump();
    expect(find.text('Cancelling Simulation...'), findsOneWidget);
    await waitFor(tester, find.text('Play Game'));
    final stoppedAt = l.userWeek;
    expect(stoppedAt, lessThan(41));

    // run it again to the end
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    await tester.tap(find.text('Sim Season'));
    await waitFor(tester, find.text('Championship Parade - 2019'));
    expect(l.userWeek, 41);
    expect(l.nationalChampion, isNotNull);
    expect(state.league, same(l));
  });
}
