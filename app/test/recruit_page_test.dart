import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/nil.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/transfers.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/recruit_filter.dart';
import 'package:campus_dynasty/create/recruit_create.dart';
import 'package:campus_dynasty/ui/screens/recruit_page.dart';
import 'package:campus_dynasty/ui/screens/recruiting_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late League l;
  setUpAll(() async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    l = League.create(data, userSchoolId: 0, seed: 8);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers()
      ..transferSummaryPending = false; // the widget tests below aren't about the summary dialog
  });

  test('ratingDisplay: the two grade scales', () {
    expect(ratingDisplay(97), 'A+');
    expect(ratingDisplay(96), 'A');
    expect(ratingDisplay(60), 'D-');
    expect(ratingDisplay(59), 'F');
    expect(ratingDisplay(93, overall: true), 'A+');
    expect(ratingDisplay(92, overall: true), 'A');
    expect(ratingDisplay(58, overall: true), 'F');
  });

  test('filter: each condition narrows the list', () {
    final all = l.recruits.length;
    int count(RecruitFilter f) => l.recruits.where((r) => (f..affordable = f.affordable).matches(l, r)).length;
    RecruitFilter all0() => RecruitFilter()..affordable = false;
    expect(count(all0()), all);
    expect(RecruitFilter().affordable, isTrue); // affordable is on by default
    expect(count(all0()..position = 'C'), l.recruits.where((r) => r.position == 'C').length);
    expect(count(all0()..potential = 'A'), lessThan(all));
    expect(count(all0()..pipeline = true), lessThan(all));
    final st = '${l.data.highSchoolList[l.recruits.first.highSchoolId]['state']}';
    expect(count(all0()..state = st), greaterThan(0));
    final affordable = count(RecruitFilter());
    expect(affordable, l.recruits.where((r) => l.recruitPrestigeThreshold(r) <= l.userSchool.prestige).length);
  });

  testWidgets('Recruit page: budget, ratings grades, stats, schools', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'recruiting'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    final r = l.uncommittedRecruits.first;
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => RecruitPage(recruit: r)));
    await settle(tester);
    expect(find.textContaining('Budget: ${l.userBudget}', findRichText: true), findsOneWidget);
    expect(find.byType(Slider), findsNWidgets(2)); // recruiting points and the NIL offer
    expect(find.textContaining('Value: ${nilMoney(l.nilValue(r))}', findRichText: true), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Ratings'));
    await settle(tester);
    expect(find.text(ratingDisplay(r.pot)), findsWidgets);
    await tester.tap(find.widgetWithText(Tab, 'Schools'));
    await settle(tester);
    expect(find.textContaining('%'), findsWidgets);
  });

  test('stars follow star1..star5 on the composite; minimum overall filters by grade', () {
    final top = (l.recruits.toList()..sort((a, b) => a.natrank.compareTo(b.natrank))).first;
    final c = RecruitFactory.recruitComposite(top);
    expect(starThresholds.where((t) => c >= t).length, greaterThanOrEqualTo(3));
    final f = RecruitFilter()..overall = 'B';
    expect(l.recruits.where((r) => f.matches(l, r)).every((r) => r.overall > 78), isTrue);
  });

  testWidgets('Recruiting: row tap opens the quick sheet; its arrow opens the page; the filter dialog counts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'recruiting'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const RecruitingScreen()));
    await settle(tester);
    expect(find.text('Scholarships'), findsOneWidget);
    final first = (l.uncommittedRecruits.toList()..sort((a, b) => a.natrank.compareTo(b.natrank))).first;
    await tester.tap(find.text(recruitName(first)).first);
    await settle(tester);
    expect(find.text(first.isTransfer ? 'Transfer From' : 'High School'), findsOneWidget);
    expect(find.text('1st'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_forward).last);
    await settle(tester);
    expect(find.text('Ranking'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.byTooltip('Filter'));
    await settle(tester);
    expect(find.textContaining('Matching Recruits: ', findRichText: true), findsOneWidget);
    // the dropdowns and checkboxes share one right-hand column (the stat picker sits beside its label)
    Rect rectOf(Element e) => tester.getRect(find.byWidget(e.widget));
    final drops = find.byType(DropdownButton<String>).evaluate().where((e) {
      return (e.widget as DropdownButton<String>).value != 'OFF';
    });
    final rights = {
      for (final e in drops) rectOf(e).right,
      for (final e in find.byType(Checkbox).evaluate()) rectOf(e).right,
    };
    expect(rights, hasLength(1));
    expect({for (final e in drops) rectOf(e).left}, hasLength(1));
    await tester.tap(find.text('Done'));
    await settle(tester);
  });

  testWidgets('Recruiting: Sort by interest, chance, overall, potential', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'recruiting'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const RecruitingScreen()));
    await settle(tester);
    Future<void> sortBy(String label) async {
      await tester.tap(find.byTooltip('Sort'));
      await settle(tester);
      await tester.tap(find.text(label).last);
      await settle(tester);
    }

    await sortBy('Interest in You');
    final values = [
      for (final w in tester.widgetList<Text>(find.textContaining(RegExp(r'^Int\. \d+$'))))
        int.parse(w.data!.substring(5)),
    ];
    expect(values.length, greaterThan(3));
    for (var i = 1; i < values.length; i++) {
      expect(values[i], lessThanOrEqualTo(values[i - 1]), reason: 'interest sorted high to low');
    }
    await sortBy('Your Chance');
    expect(find.textContaining('%'), findsWidgets);
    await sortBy('Overall');
    expect(find.textContaining('OVR '), findsWidgets);
    await sortBy('Potential');
    expect(find.textContaining('POT '), findsWidgets);
    await sortBy('Rank');
    expect(find.textContaining(RegExp(r'^\d+ \(\d+\)$')), findsWidgets);
  });

  testWidgets('Recruiting: the Commits tab lists the players who transferred out', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'recruiting'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const RecruitingScreen()));
    await settle(tester);
    expect(find.widgetWithText(Tab, 'Portal'), findsNothing);
    await tester.tap(find.widgetWithText(Tab, 'Commits'));
    await settle(tester);
    if (l.userTransfersOut.isNotEmpty) {
      await tester.scrollUntilVisible(find.text('Transferred Out'), 300, scrollable: find.byType(Scrollable).last);
      expect(find.text('Transferred Out'), findsOneWidget);
      expect(find.text(l.transferOutStatus(l.userTransfersOut.first)), findsWidgets);
    } else {
      expect(find.text('Transferred Out'), findsNothing);
    }
  });

  testWidgets('Recruiting: the Commits tab lists the players who want to follow the user', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final follower = l.uncommittedRecruits.firstWhere((r) => r.isTransfer);
    l.coachFollowers.add(follower.id);
    addTearDown(l.coachFollowers.clear);
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'recruiting'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const RecruitingScreen()));
    await settle(tester);
    await tester.tap(find.widgetWithText(Tab, 'Commits'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Wants to Follow'), 300, scrollable: find.byType(Scrollable).last);
    expect(find.text('Wants to Follow'), findsOneWidget);
    expect(find.text(recruitName(follower)), findsWidgets);
  });

  testWidgets('Recruiting opens with the transfer summary once (also after a relaunch)', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    l.transferSummaryPending = true; // retention finished, the app closed before the dialog showed
    final state = AppState()
      ..seenTutorials.addAll(['dashboard', 'recruiting'])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const RecruitingScreen()));
    await settle(tester);
    expect(find.text(l.userTransfersOut.isEmpty ? 'Everyone Stayed' : 'Transfer Portal'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(l.transferSummaryPending, isFalse);
    nav.pop();
    await settle(tester);
    nav.push(MaterialPageRoute<void>(builder: (_) => const RecruitingScreen()));
    await settle(tester);
    expect(find.text('Transfer Portal'), findsNothing);
    expect(find.text('Everyone Stayed'), findsNothing);
  });
}
