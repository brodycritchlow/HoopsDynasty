import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/carousel_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  testWidgets('Available Jobs: a job opens the comparison with the user\'s school; Apply from there', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final data = (await tester.runAsync(() => GameData.load((n) => File('assets/data/$n.json').readAsString())))!;
    // a mid-major coach, so the open jobs include ones he can get
    final l = League.create(data, userSchoolId: 40, seed: 8);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches();
    final week = l.carousel!;
    // make sure there is an open job besides the user's (a quiet carousel may have none)
    if (!week.vacancies.any((id) => id != l.userSchoolId)) {
      week.vacancies.add(l.schools.firstWhere((s) => s.id != l.userSchoolId && s.prestige < 70).id);
    }
    l.computeJobChances();
    final jobId = week.vacancies.firstWhere((id) => id != l.userSchoolId && week.chances.containsKey(id));
    final job = l.schoolById[jobId]!;
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'carousel'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const CarouselScreen()));
    await settle(tester);
    await tester.scrollUntilVisible(find.text(job.school), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text(job.school));
    await settle(tester);
    expect(find.text('Your School'), findsOneWidget);
    expect(find.text('Open Job'), findsOneWidget);
    for (final label in ['NET Rank', 'Prestige', 'NIL Fund', 'Returning Talent', 'Tourney Bids (5 yrs)']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text(l.userSchool.conference), findsWidgets);
    final apply = find.text('Apply · ${week.chances[jobId]}%');
    expect(apply, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(apply);
    await settle(tester);
    // either an offer or a refusal follows, as before
    expect(
      find.textContaining('offered you their head coaching job').evaluate().isNotEmpty ||
          find.textContaining('different direction').evaluate().isNotEmpty,
      isTrue,
    );
  });
}
