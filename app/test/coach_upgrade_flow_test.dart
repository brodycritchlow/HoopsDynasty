import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/loading_sim_screen.dart';
import 'package:campus_dynasty/ui/screens/offseason_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle, waitFor;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  testWidgets('spending all coach points and double-tapping Continue advances once', (tester) async {
    final l = League.create(data, userSchoolId: 7, seed: 77)
      ..userWeek = coachProgressWeek
      ..userUpgradePoints = 1;
    l.userCoach.off = 70;
    final state = AppState()
      ..league = l
      ..seenTutorials.addAll(['coachProgress', 'carousel']);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: CoachProgressScreen()),
      ),
    );
    await settle(tester);
    await tester.tap(find.byTooltip('Upgrade Offense'));
    await tester.pump();
    expect(l.userUpgradePoints, 0);
    final continueAction = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton)).onPressed!;
    await tester.tap(find.text('Continue'));
    continueAction(); // a second queued tap must not run the offseason step again
    await waitFor(tester, find.text('Available Jobs'));
    expect(find.text('Available Jobs'), findsOneWidget);
    expect(l.userWeek, coachProgressWeek + 1);
    expect(l.userCoach.off, 71);
    expect(find.text('Upgrade Coach'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading failures stay visible and return failure to the caller', (tester) async {
    bool? completed;
    await tester.pumpWidget(
      AppScope(
        state: AppState(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  completed = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => LoadingSimScreen(work: () => throw StateError('test failure')),
                    ),
                  );
                },
                child: const Text('Start'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await settle(tester);
    expect(find.textContaining('Unable to finish this step'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(completed, isNull);
    await tester.tap(find.text('Back'));
    await settle(tester);
    expect(completed, isFalse);
    expect(find.text('Start'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
