import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/conference_page.dart';
import 'package:campus_dynasty/ui/screens/roster_screen.dart';
import 'package:campus_dynasty/ui/screens/school_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  Future<League> show(WidgetTester tester, Widget Function(League) page) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 0, seed: 1);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => page(l)));
    await settle(tester);
    return l;
  }

  Future<void> field(WidgetTester tester, String label, String text) async {
    await tester.enterText(find.widgetWithText(TextFormField, label), text);
    await tester.pump();
  }

  testWidgets('Edit School: validation, then the new name, mascot and colours', (tester) async {
    late League l;
    l = await show(tester, (l) => SchoolPage(school: l.userSchool));
    await tester.tap(find.byTooltip('Edit School'));
    await settle(tester);
    await field(tester, 'Abbr.', 'X');
    await tester.tap(find.byTooltip('Save'));
    await settle(tester);
    expect(find.text('(2-6)'), findsOneWidget);
    await field(tester, 'Abbr.', 'gtm');
    await field(tester, 'School', 'Gotham');
    await field(tester, 'Mascot', 'Knights');
    await field(tester, 'Primary Color', '#112233');
    await tester.tap(find.byTooltip('Save'));
    await settle(tester);
    expect(l.userSchool.school, 'Gotham');
    expect(l.userSchool.abbr, 'GTM');
    expect(l.userSchool.primaryColor, '112233');
    expect(find.text('Gotham'), findsWidgets);
  });

  testWidgets('Edit Conference: rename moves the schools; limits validated', (tester) async {
    late League l;
    l = await show(tester, (l) => ConferencePage(conference: l.userSchool.conference));
    final members = l.schools.where((s) => s.conference == l.userSchool.conference).length;
    await tester.tap(find.byTooltip('Edit Conference'));
    await settle(tester);
    await field(tester, 'Upper Limit', '40');
    await tester.tap(find.byTooltip('Save'));
    await settle(tester);
    expect(find.text('60-95'), findsOneWidget);
    await field(tester, 'Upper Limit', '90');
    await field(tester, 'Name', 'Metro');
    await tester.tap(find.byTooltip('Save'));
    await settle(tester);
    expect(l.schools.where((s) => s.conference == 'Metro'), hasLength(members));
    expect(find.text('Metro'), findsWidgets);
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.conferences.any((c) => c.name == 'Metro' && c.upper == 90), isTrue);
  });

  testWidgets('Edit Player: name and a position change re-rates him', (tester) async {
    late League l;
    l = await show(tester, (l) {
      final p = l.rosters[l.userSchoolId]!.firstWhere((p) => p.position == 'C');
      return PlayerScreen(player: p, school: l.userSchool);
    });
    final p = l.rosters[l.userSchoolId]!.firstWhere((p) => p.position == 'C');
    await tester.tap(find.byTooltip('Edit Player'));
    await settle(tester);
    await field(tester, 'First Name', 'Test');
    expect(find.text('Jersey Number'), findsOneWidget);
    await tester.tap(find.widgetWithText(DropdownButton<String>, 'C'));
    await settle(tester);
    await tester.tap(find.text('PG').last);
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(p.firstname, 'Test');
    expect(p.name, startsWith('Test '));
    expect(p.position, 'PG');
    expect(p.positionid, 1);
  });

  testWidgets('Edit Player: only the user\'s own players can be edited', (tester) async {
    await show(tester, (l) {
      final other = l.schools.firstWhere((s) => s.id != l.userSchoolId && (l.rosters[s.id]?.isNotEmpty ?? false));
      return PlayerScreen(player: l.rosters[other.id]!.first, school: other);
    });
    expect(find.byTooltip('Edit Player'), findsNothing);
  });
}
