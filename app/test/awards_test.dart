import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/awards.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League throughWeek34() {
    final l = League.create(data, userSchoolId: 0, seed: 21);
    while (l.userWeek <= Awards.awardsWeek) {
      l.simWeek();
    }
    return l;
  }

  test('awards are handed out once, after week 34', () {
    final l = League.create(data, userSchoolId: 0, seed: 21);
    while (l.userWeek < Awards.awardsWeek) {
      l.simWeek();
    }
    expect(l.seasonAwards, isEmpty);
    l.simWeek();
    final national = l.seasonAwards.where((a) => a.conference == null).toList();
    expect(national, hasLength(1));
    expect(l.seasonAwards.where((a) => a.conference != null), hasLength(l.conferences.length));
  });

  test('national awards: two per position, freshmen only on the freshman awards, codes and counters', () {
    final l = throughWeek34();
    final a = l.seasonAwards.firstWhere((a) => a.conference == null);
    final byId = {
      for (final r in l.rosters.values)
        for (final p in r) p.id: p,
    };
    expect(a.team, hasLength(10));
    for (var i = 0; i < 10; i++) {
      expect(byId[a.team[i]]!.positionid, i ~/ 2 + 1);
    }
    expect(byId[a.foy]!.gradeid, 1);
    expect(a.freshmanTeam.every((id) => byId[id]!.gradeid == 1), isTrue);
    expect(byId[a.poy]!.awards, contains('yaismith ${l.userSeason},'));
    expect(l.schools.fold<int>(0, (s, x) => s + x.allNational), 10);
    expect(l.schools.fold<int>(0, (s, x) => s + x.yaismith), 1);
    expect(l.schools.fold<int>(0, (s, x) => s + x.allConference), 10 * l.conferences.length);
    expect(l.news.any((n) => n.story.contains('takes home National Player of the Year award')), isTrue);
    final poy = byId[a.poy]!;
    // ignore: avoid_print
    print(
      'POY ${poy.name} ${poy.position} ovr ${poy.overall} '
      '${(poy.ssnp / poy.ssng).toStringAsFixed(1)} ppg, school #${l.schoolById[poy.schoolid]!.nationalRanking}; '
      'labels ${l.awardLabels(poy.awards)}',
    );
  });

  test('award ratings: better stats and a better team rate higher', () {
    final l = throughWeek34();
    final p = l.rosters[l.userSchoolId]!.first;
    final before = l.awardRating(p);
    p.ssnp += 200;
    expect(l.awardRating(p), greaterThan(before));
    expect(l.coachAwardRating(l.userCoach), greaterThanOrEqualTo(0));
  });

  test('awards survive a save', () {
    final l = throughWeek34();
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(
      jsonEncode(back.seasonAwards.map((a) => a.toJson()).toList()),
      jsonEncode(l.seasonAwards.map((a) => a.toJson()).toList()),
    );
  });

  testWidgets('the Awards page lists the national and conference awards', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = throughWeek34();
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Awards'));
    await settle(tester);
    expect(find.text('National Awards'), findsOneWidget);
    expect(find.textContaining('Player of the Year'), findsWidgets);
    await tester.dragUntilVisible(
      find.text('All-National First Team'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    expect(find.text('All-National First Team'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Freshman'));
    await settle(tester);
    expect(find.text('All-Freshman Team'), findsOneWidget);
  });
}
