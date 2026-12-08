// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/offseason_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/flow_test.dart' show settle, waitFor;

/// Reproduces the reported year-23 upgrade flow with a real archive, including saving and loading.
void main() {
  testWidgets('23-year save can upgrade the coach and continue', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    late League league;
    late SaveStore store;
    await tester.runAsync(() async {
      final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
      final tmp = await Directory.systemTemp.createTemp('cd_long_dynasty');
      addTearDown(() => tmp.delete(recursive: true));
      store = SaveStore(() async => tmp);
      var l = League.create(data, userSchoolId: 7, seed: 77);
      for (var year = 1; year <= 23; year++) {
        while (l.canSimWeek) {
          l.simWeek();
        }
        l.offseasonRecords();
        if (year == 23) break;
        final timer = Stopwatch()..start();
        l.offseasonCoaches();
        final coachesMs = timer.elapsedMilliseconds;
        l
          ..finishCarousel()
          ..offseasonPlayers();
        while (l.inRecruiting) {
          l.advanceRecruitingWeek();
        }
        l
          ..coachRecruitingUpdate()
          ..newSeason();
        expect(l.coachBySchool.length, l.schools.length);
        print(
          'year $year: coach update ${coachesMs}ms, games ${l.games.length}, '
          'rss ${ProcessInfo.currentRss >> 20} MB',
        );
      }
      await store.save(l);
      l = await store.load(data, l.saveId!);
      expect(l.userSeason, 23);
      expect(l.userWeek, coachProgressWeek);
      expect(l.games.length, greaterThan(90000));
      league = l;
    });

    final state = AppState(saves: store)
      ..league = league
      ..seenTutorials.addAll(['coachProgress', 'carousel']);
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: CoachProgressScreen()),
      ),
    );
    await settle(tester);
    final before = league.userCoach.off;
    expect(before, lessThan(99));
    final points = league.userUpgradePoints;
    await tester.tap(find.byTooltip('Upgrade Offense'));
    await tester.pump();
    expect(league.userCoach.off, before + 1);
    expect(league.userUpgradePoints, points - 1);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    if (league.userUpgradePoints > 0) {
      await tester.tap(find.widgetWithText(TextButton, 'Continue'));
    }
    await waitFor(tester, find.text('Available Jobs'));
    expect(find.text('Available Jobs'), findsOneWidget);
    expect(league.userWeek, coachProgressWeek + 1);
    expect(state.lastSaveError, isNull);
    await tester.runAsync(() async {
      final back = await store.load(league.data, league.saveId!);
      expect(back.userCoach.off, before + 1);
      expect(back.userUpgradePoints, points - 1);
      expect(back.carousel, isNotNull);
      back.finishCarousel();
      expect(back.userWeek, coachProgressWeek + 2);
      expect(back.coachBySchool.length, back.schools.length);
    });
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
