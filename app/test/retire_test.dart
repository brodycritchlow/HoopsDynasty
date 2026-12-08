import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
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

  League finished() {
    final l = League.create(data, userSchoolId: 0, seed: 8);
    while (l.canSimWeek) {
      l.simWeek();
    }
    return l;
  }

  test('retireUser: the old coach retires, the new coach takes a job, every school keeps one coach', () {
    final l = finished()
      ..offseasonRecords()
      ..offseasonCoaches();
    final old = l.userCoach;
    final oldSchool = l.userSchool;
    l.retireUser(UserCoachSetup(firstname: 'New', lastname: 'Guy', appearance: '1_1_1_0'));
    final me = l.userCoach;
    expect(me.id, isNot(old.id));
    expect(l.userCoachIds, containsAll([old.id, me.id])); // the User Record keeps the old coach's games
    expect(me.schoolid, -1);
    expect(me.age, 30);
    expect(old.userCoach, 0);
    final week = l.carousel!;
    expect(week.newCoach, isTrue);
    expect(week.vacancies, contains(oldSchool.id));
    expect(week.chances.containsKey(oldSchool.id), isTrue); // he may apply to his old school too
    final target = week.vacancies.firstWhere((id) => id != oldSchool.id, orElse: () => oldSchool.id);
    week.offer = target;
    l.acceptOffer();
    expect(l.userSchoolId, target);
    expect(l.userCoach.id, me.id);
    l.finishCarousel();
    expect(l.coaches.contains(old), isFalse);
    expect(l.coachBySchool[oldSchool.id]!.id, isNot(old.id));
    for (final s in l.schools) {
      expect(l.coaches.where((c) => c.schoolid == s.id), hasLength(1), reason: s.school);
    }
    expect(l.coaches.where((c) => c.userCoach == 1), hasLength(1));
  });

  testWidgets('Retire on Coach Progress: confirm, create the new coach, then the carousel', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    late League l;
    await tester.runAsync(() async => l = finished());
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'coachProgress', 'carousel', 'newCoach'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.text('Continue'));
    await waitFor(tester, find.text('Points Available'));
    final oldId = l.userCoach.id;
    await tester.tap(find.byTooltip('Retire'));
    await settle(tester);
    expect(find.text('Would you like to retire? Once you retire, no schools will hire you again.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Retire'));
    await waitFor(tester, find.text('Create Coach'));
    await tester.enterText(find.byType(TextFormField).at(0), 'Rookie');
    await tester.enterText(find.byType(TextFormField).at(1), 'Coach');
    await tester.tap(find.text('Continue').last);
    await settle(tester);
    await tester.tap(find.text('Continue').last);
    await waitFor(tester, find.text('Available Jobs'));
    expect(l.userCoach.id, isNot(oldId));
    expect(l.userCoach.name, 'Rookie Coach');
  });

  testWidgets('at 75 without Unlimited Age: Continue keeps the coach and turns Unlimited Age on', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    late League l;
    await tester.runAsync(() async => l = finished());
    l.userCoach.age = 75;
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'coachProgress', 'newCoach'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.text('Continue'));
    await waitFor(tester, find.textContaining('You have reached retirement age.'));
    await tester.tap(find.widgetWithText(TextButton, 'Continue'));
    await settle(tester);
    expect(l.options.unlimitedAge, isTrue);
    expect(find.text('Points Available'), findsOneWidget);
  });
}
