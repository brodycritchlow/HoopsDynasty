import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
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

  test('a position change leaves the lineup out of order until Auto-Sort', () {
    final l = League.create(data, userSchoolId: 7, seed: 3);
    final me = l.userSchool;
    for (final s in l.schools) {
      expect(l.lineupNeedsSort(s), isFalse, reason: s.school);
    }
    // a season of play (no edits) doesn't ask for a sort
    for (var i = 0; i < 10 && l.canSimWeek; i++) {
      l.simWeek();
    }
    expect(l.lineupNeedsSort(me), isFalse);
    final roster = l.rosters[me.id]!;
    final c = roster.firstWhere((p) => p.positionid == 5 && p.lineup == 1);
    c
      ..position = 'PG'
      ..positionid = 1;
    expect(l.lineupNeedsSort(me), isTrue);
    l.resetLineup(me);
    expect(l.lineupNeedsSort(me), isFalse);
    // four PGs: every one has a depth slot, the best starts, and the C slot still has a starter
    final pgs = roster.where((p) => p.positionid == 1).toList()..sort((a, b) => a.lineup.compareTo(b.lineup));
    expect(pgs.map((p) => p.lineup), [1, 2, 3, 4]);
    expect(pgs.first.overall, pgs.map((p) => p.overall).reduce((a, b) => a > b ? a : b));
    expect(roster.where((p) => p.role == 5 && p.lineup == 1), hasLength(1));
    expect(roster.where((p) => p.lineup == 1), hasLength(5));
  });

  testWidgets('the Roster tab always offers Auto-Sort, flagged when the lineup is out of order', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 7, seed: 3);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.text('Roster').last);
    await settle(tester);
    expect(find.text('Auto-Sort Lineup'), findsOneWidget);
    expect(find.text('Lineup out of order'), findsNothing);
    l.rosters[l.userSchoolId]!.firstWhere((p) => p.positionid == 5 && p.lineup == 1)
      ..position = 'PG'
      ..positionid = 1;
    state.leagueChanged(save: false);
    await settle(tester);
    expect(find.text('Lineup out of order'), findsOneWidget);
    await tester.tap(find.text('Auto-Sort'));
    await settle(tester);
    expect(find.text('Lineup out of order'), findsNothing);
    expect(find.text('Auto-Sort Lineup'), findsOneWidget);
    expect(l.lineupNeedsSort(l.userSchool), isFalse);
  });
}
