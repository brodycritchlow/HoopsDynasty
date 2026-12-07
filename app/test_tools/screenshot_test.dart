// Renders the main screens in both interface styles to PNG files for visual review.
// Run: flutter test test_tools/screenshot_test.dart --dart-define=OUT=/some/dir
import 'dart:io';
import 'dart:ui' as ui;

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/box_score_screen.dart';
import 'package:campus_dynasty/ui/screens/choose_school_screen.dart';
import 'package:campus_dynasty/ui/screens/new_coach_screen.dart';
import 'package:campus_dynasty/ui/screens/roster_screen.dart';
import 'package:campus_dynasty/ui/style.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _root = ValueKey('screenshot-root');
const out = String.fromEnvironment('OUT', defaultValue: 'build/screenshots');

Future<void> loadFonts() async {
  final manifest = {
    'Ciutadella': 'fonts/Ciutadella-Regular.otf',
    '0': 'fonts/Cal.otf',
    '1': 'fonts/FSU.otf',
    '2': 'fonts/Georgia.ttf',
    '3': 'fonts/Illinois.otf',
    '4': 'fonts/Kansas.otf',
    '5': 'fonts/Marquette.ttf',
    '6': 'fonts/Miami.otf',
    '7': 'fonts/MSU.otf',
    '8': 'fonts/TCU.otf',
    '9': 'fonts/Uconn.otf',
    '10': 'fonts/Villanova.otf',
    '11': 'fonts/Washington.ttf',
  };
  for (final e in manifest.entries) {
    final l = FontLoader(e.key)..addFont(Future.value(ByteData.sublistView(File(e.value).readAsBytesSync())));
    await l.load();
  }
  // Material icons for the drawer / nav bar
  final icons = FontLoader('MaterialIcons');
  final sdk = Platform.environment['FLUTTER_ROOT'];
  final iconFile = sdk == null ? null : File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconFile != null && iconFile.existsSync()) {
    icons.addFont(Future.value(ByteData.sublistView(iconFile.readAsBytesSync())));
    await icons.load();
  }
}

Future<void> shot(WidgetTester tester, String name) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(_root));
  await tester.runAsync(() async {
    final img = await ro.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(out).createSync(recursive: true);
    File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  late GameData data;
  setUpAll(() async {
    await loadFonts();
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  for (final mode in UiMode.values) {
    for (final dark in [false, true]) {
      testWidgets('screens ${mode.name} ${dark ? 'dark' : 'light'}', (tester) async {
        debugDisableShadows = false; // flutter_test paints shadows as black outlines otherwise
        addTearDown(() => debugDisableShadows = true);
        tester.view.physicalSize = const Size(1170, 2532);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final tag = '${mode.name}_${dark ? 'dark' : 'light'}';

        final state = AppState()
          ..mode = mode
          ..dark = dark
          ..data = data;
        final league = League.create(
          data,
          userSchoolId: 1,
          seed: 5,
          coach: UserCoachSetup(firstname: 'Brody', lastname: 'Critchlow', appearance: '2_3_4_1'),
        );
        for (var w = 0; w < 6; w++) {
          league.simWeek();
        }
        state.league = league;
        state.seenTutorials.addAll(['dashboard', 'newCoach', 'newGame', 'newSettings']);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _root,
            child: CampusDynastyApp(state: state),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump();
        }
        await shot(tester, '${tag}_1_dashboard');
        for (final t in [(Icons.people, 'roster'), (Icons.calendar_month, 'schedule'), (Icons.new_releases, 'news')]) {
          await tester.tap(find.byIcon(t.$1).last);
          for (var i = 0; i < 10; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
            await tester.pump(const Duration(milliseconds: 100));
          }
          await shot(tester, '${tag}_1_${t.$2}');
        }
        await tester.tap(find.byIcon(Icons.dashboard).last);
        await tester.pump(const Duration(milliseconds: 400));

        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        final me = league.userSchool;
        nav.push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: league.playedGame(me.id, 6)!)));
        await shot(tester, '${tag}_2_boxscore');
        nav.pop();
        await tester.pump(const Duration(milliseconds: 400));
        nav.push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: league.playedGame(me.id, 6)!, live: true)));
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        await shot(tester, '${tag}_2_live');
        nav.pop();
        await tester.pump(const Duration(milliseconds: 400));
        nav.push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: league.playedGame(me.id, 6)!)));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Box Score').last);
        await shot(tester, '${tag}_3_boxscore_home');
        nav.pop();
        final star = league.rosters[me.id]!.reduce((a, b) => a.overall >= b.overall ? a : b);
        nav.push(
          MaterialPageRoute(
            builder: (_) => PlayerScreen(player: star, school: me),
          ),
        );
        await shot(tester, '${tag}_4_player');
        nav.pop();
        await shot(tester, '${tag}_5_back');
        state.seenTutorials.addAll(['newCoach', 'newGame']);
        nav.push(MaterialPageRoute(builder: (_) => const NewCoachScreen()));
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump();
        }
        await shot(tester, '${tag}_6_newcoach');
        nav.pop();
        nav.push(
          MaterialPageRoute(
            builder: (_) => ChooseSchoolScreen(
              coach: UserCoachSetup(appearance: '1_1_0_0'),
              options: const GameOptions(),
            ),
          ),
        );
        await shot(tester, '${tag}_7_choose');
      });
    }
  }
}
