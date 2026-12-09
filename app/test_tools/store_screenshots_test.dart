// App Store screenshots: one simulated dynasty photographed at its best moments, at the 6.9" iPhone size
// (1320 x 2868). Run:
//   flutter test test_tools/store_screenshots_test.dart --dart-define=OUT=<dir> [--dart-define=DARK=true]
import 'dart:io';
import 'dart:ui' as ui;

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/box_score_screen.dart';
import 'package:campus_dynasty/ui/screens/coach_page.dart';
import 'package:campus_dynasty/ui/screens/conference_tournament_screen.dart';
import 'package:campus_dynasty/ui/screens/player_page.dart';
import 'package:campus_dynasty/ui/screens/rankings_screen.dart';
import 'package:campus_dynasty/ui/screens/recruit_page.dart';
import 'package:campus_dynasty/ui/screens/recruiting_screen.dart';
import 'package:campus_dynasty/ui/screens/school_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screenshot_test.dart' show loadFonts;

const _root = ValueKey('store-root');
const _out = String.fromEnvironment('OUT', defaultValue: 'build/store_screenshots');
const _dark = bool.fromEnvironment('DARK');
const _seed = int.fromEnvironment('SEED', defaultValue: 2027);

void main() {
  testWidgets('store screenshots', (tester) async {
    await loadFonts();
    final data = await tester.runAsync(() => GameData.load((n) => File('assets/data/$n.json').readAsString()));
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = const Size(1320, 2868);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    // a blue blood having a great year: of a few seeds, the one where it has the best record by week 16
    final probe = League.create(data!, userSchoolId: 0, seed: _seed);
    final top = probe.schools.reduce((a, b) => a.prestige >= b.prestige ? a : b);
    var seed = _seed, bestWins = -1;
    for (var s = _seed; s < _seed + 12; s++) {
      final t = League.create(data, userSchoolId: top.id, seed: s);
      while (t.userWeek < 16 && t.canSimWeek) {
        t.simWeek();
      }
      final wins = t.seasonGames(top.id).where((g) => g.wonBy(top.id)).length;
      if (wins > bestWins) (seed, bestWins) = (s, wins);
    }
    final l = League.create(
      data,
      userSchoolId: top.id,
      seed: seed,
      coach: UserCoachSetup(firstname: 'Jordan', lastname: 'Hayes', appearance: '2_3_4_1'),
    );
    final state = AppState()
      ..dark = _dark
      ..data = data
      ..league = l;
    state.seenTutorials.addAll([
      'carousel',
      'coachProgress',
      'customSchedule',
      'dashboard',
      'newCoach',
      'newGame',
      'newSettings',
      'opens',
      'playerProgress',
      'recruiting',
      'retention',
    ]);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _root,
        child: CampusDynastyApp(state: state),
      ),
    );
    final tag = _dark ? 'dark' : 'light';

    Future<void> settle([int frames = 12]) async {
      for (var i = 0; i < frames; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> shot(String name) async {
      await settle();
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(_root));
      await tester.runAsync(() async {
        final img = await ro.toImage(pixelRatio: 3);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(_out).createSync(recursive: true);
        File('$_out/${tag}_$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    NavigatorState nav() => tester.state<NavigatorState>(find.byType(Navigator).first);
    Future<void> page(String name, Widget w, {Future<void> Function()? before}) async {
      nav().push(MaterialPageRoute<void>(builder: (_) => w));
      await settle();
      if (before != null) await before();
      await shot(name);
      nav().pop();
      await settle(4);
    }

    void simTo(int week) {
      while (l.userWeek < week && l.canSimWeek) {
        l.simWeek();
      }
      state.leagueChanged(save: false);
    }

    // ---- mid-season
    simTo(16);
    await shot('01_dashboard');
    final me = l.userSchool;
    final last = l.seasonGames(me.id).last;
    nav().push(MaterialPageRoute<void>(builder: (_) => BoxScoreScreen(game: last, live: true)));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await shot('02_gamecast');
    nav().pop();
    await settle(4);
    await page(
      '03_boxscore',
      BoxScoreScreen(game: last),
      before: () async {
        await tester.tap(find.text('Box Score').last);
        await settle();
      },
    );
    final star = l.rosters[me.id]!.reduce((a, b) => a.overall >= b.overall ? a : b);
    await page('04_player', PlayerScreen(player: star, school: me));
    await page('05_rankings', const RankingsScreen());
    await page('06_school', SchoolPage(school: me));

    // ---- March
    simTo(41); // the tournament played out
    await page(
      '07_bracket',
      const NationalTournamentScreen(),
      before: () async {
        await tester.tap(find.text('Excellent Eight').last);
        await settle();
      },
    );

    // ---- offseason
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches();
    state.leagueChanged(save: false);
    await page('08_coach', CoachPage(coach: l.userCoach));
    l
      ..finishCarousel()
      ..offseasonPlayers()
      ..transferSummaryPending = false;
    // the user is after the top of the class
    final best = (l.uncommittedRecruits.toList()..sort((a, b) => a.natrank.compareTo(b.natrank))).take(4).toList();
    for (final r in best) {
      l.setUserQuota(r, 30);
    }
    state.leagueChanged(save: false);
    await page('09_recruiting', const RecruitingScreen());
    await page('10_recruit', RecruitPage(recruit: best.first));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
