import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/style.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Section titles are upper-cased in the modern style.
Finder title(String s) => find.textContaining(RegExp('^${RegExp.escape(s)}\$', caseSensitive: false));

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Pump (with real async time for asset loads) until [f] finds something, or give up after ~5s.
Future<void> waitFor(WidgetTester tester, Finder f) async {
  for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await settle(tester);
}

Future<void> dismissTutorial(WidgetTester tester) async {
  await tester.ensureVisible(find.text('OK'));
  await tester.pump();
  await tester.tap(find.text('OK'));
}

void main() {
  test('preferences persist across launches', () async {
    SharedPreferences.setMockInitialValues({});
    final first = await AppState.load();
    first.setMode(UiMode.modern);
    first.setDark(true);
    first.markTutorialSeen('newCoach');
    first.markTutorialSeen('dashboard');
    final second = await AppState.load();
    expect(second.mode, UiMode.modern);
    expect(second.dark, isTrue);
    expect(second.tutorialSeen('newCoach'), isTrue);
    expect(second.tutorialSeen('dashboard'), isTrue);
    expect(second.tutorialSeen('newGame'), isFalse);
    second.resetTutorials();
    expect((await AppState.load()).seenTutorials, isEmpty);
  });

  for (final mode in UiMode.values) {
    testWidgets('new game -> sim week -> box score (${mode.name})', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final state = AppState()..mode = mode;
      await tester.pumpWidget(CampusDynastyApp(state: state));
      expect(find.text('Campus Dynasty'), findsOneWidget);

      await tester.tap(find.text('New Game'));
      await waitFor(tester, find.text('Create Coach'));
      expect(find.text("It's time to create your coach!"), findsOneWidget);
      await dismissTutorial(tester);
      await settle(tester);

      // page 1: names are required
      await tester.tap(find.text('Continue'));
      await settle(tester);
      expect(find.text('Empty First Name'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'Brody');
      await tester.enterText(find.byType(TextFormField).at(1), 'Critchlow');
      await tester.tap(find.text('Continue'));
      await settle(tester);
      // page 2: strategy
      expect(title('Offensive Scheme'), findsOneWidget);
      await tester.tap(find.text('Motion'));
      await tester.tap(find.text('Continue'));
      await waitFor(tester, find.text('Game Options'));
      await dismissTutorial(tester);
      await settle(tester);
      expect(find.text('Lite Mode'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await waitFor(tester, find.text('Choose School'));
      await dismissTutorial(tester);
      await settle(tester);

      // job offers only: Radnor (prestige 90) is locked away until the lock is opened
      expect(find.text('Radnor'), findsNothing);
      await tester.tap(find.byTooltip('Choose Any School'));
      await settle(tester);
      await tester.tap(find.text('Radnor'));
      await settle(tester);
      expect(find.text('Pipeline States'), findsOneWidget);
      await tester.tap(find.text('Apply for Job').last);
      await waitFor(tester, find.text('Welcome to your dashboard!'));
      await dismissTutorial(tester);
      await settle(tester);

      final league = state.league!;
      expect(league.userSchool.school, 'Radnor');
      expect(league.userCoach.name, 'Brody Critchlow');
      expect(league.userCoach.offensiveScheme, 2);
      expect(find.text('Week 1 - 2019'), findsOneWidget);
      expect(find.text('Season Expectations'), findsOneWidget);
      expect(state.tutorialSeen('dashboard'), isTrue);

      await tester.tap(find.text('Sim Game'));
      await tester.pump(const Duration(milliseconds: 40)); // _sim's pre-delay
      await tester.pump(const Duration(milliseconds: 100)); // route transition starts
      expect(find.text('Simulating Game...'), findsOneWidget); // the original's loading screen
      await waitFor(tester, find.text('Week 2 - 2019'));
      expect(league.userWeek, 2);

      // last game card -> box score
      final badge = find.byWidgetPredicate(
        (w) => w is CircleAvatar && w.child is Text && ['W', 'L'].contains((w.child as Text).data),
      );
      expect(badge, findsOneWidget);
      await tester.tap(badge);
      await waitFor(tester, find.text('Gamecast'));
      final first = league.playedGame(league.userSchoolId, 1)!;
      expect(find.text('${first.home.abbr} vs. ${first.away.abbr}'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^F')), findsWidgets); // final status
      expect(find.textContaining('End of'), findsWidgets); // newest plays first
      await tester.tap(find.text('Team Stats'));
      await settle(tester);
      expect(find.text('Matchup'), findsOneWidget);
      expect(find.text('FG%'), findsOneWidget);
      await tester.tap(find.text('Box Score'));
      await settle(tester);
      expect(find.text('P:'), findsWidgets);
      expect(find.text('Sim Game'), findsNothing); // not live
      await tester.pageBack();
      await settle(tester);

      // Play Game: the live Gamecast replays the user's game play by play
      await tester.tap(find.text('Play Game'));
      await waitFor(tester, find.text('Gamecast'));
      expect(league.userWeek, 3);
      expect(find.text('Sim Game'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(find.textContaining('Jump Ball won by'), findsOneWidget);
      expect(find.textContaining('End of Half'), findsNothing);
      // a few plays tick in on their own
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.textContaining(RegExp(r'^\d+-\d+$')), findsWidgets);
      await tester.tap(find.text('Sim Game'));
      await settle(tester);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.textContaining('End of'), findsWidgets);
      await tester.tap(find.text('Continue'));
      await settle(tester);
      expect(find.text('Week 3 - 2019'), findsOneWidget);

      // bottom navigation: schedule, roster, news, search
      await tester.tap(find.byIcon(Icons.calendar_month));
      await settle(tester);
      expect(title('Non-Conference'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is CircleAvatar && w.child is Text && ['W', 'L'].contains((w.child as Text).data),
        ),
        findsNWidgets(2),
      );
      await tester.tap(find.byIcon(Icons.people));
      await settle(tester);
      expect(title('Starters'), findsOneWidget);
      expect(title('Bench Warmers'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.search));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'Radn');
      await settle(tester);
      expect(find.text('Wildcats'), findsWidgets);

      // drawer -> strategy
      await tester.tap(find.byTooltip('Open navigation menu'));
      await settle(tester);
      await tester.tap(find.text('Strategy'));
      await settle(tester);
      expect(title('Defensive Scheme'), findsOneWidget);
    });
  }
}
