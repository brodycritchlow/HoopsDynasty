// App Store marketing screenshots: each panel is a headline over the brand gradient with a real screen in
// a tilted iPhone frame. The screens come from one simulated dynasty (the best of a few seeds for a blue
// blood), rendered with the iPhone's safe areas. 1320 x 2868 (6.9" iPhone). Run:
//   flutter test test_tools/store_marketing_test.dart --dart-define=OUT=<dir>
import 'dart:io';
import 'dart:math' as math;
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
import 'package:campus_dynasty/ui/screens/recruiting_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'screenshot_test.dart' show loadFonts;

const _out = String.fromEnvironment('OUT', defaultValue: 'build/store_marketing');
const _seed = int.fromEnvironment('SEED', defaultValue: 2027);
const _headlineFont = String.fromEnvironment('HEADLINE_FONT', defaultValue: '2');

const _appKey = ValueKey('app');
const _panelKey = ValueKey('panel');

/// --dart-define=ANDROID=true: Google Play images (a Pixel-style phone, 1080 x 1920, and the 1024 x 500
/// feature graphic) instead of the App Store's.
const _android = bool.fromEnvironment('ANDROID');

/// The phone's screen in points: iPhone 16 Pro Max (440 x 956), or a 412 x 915 Android phone.
const _phone = _android ? Size(412, 915) : Size(440, 956);
const _topInset = _android ? 40.0 : 62.0, _bottomInset = _android ? 24.0 : 34.0;

/// The panel in points, and its scale to pixels: 1320 x 2868 (App Store 6.9") or 1080 x 1920 (Play, 9:16).
const _canvas = _android ? Size(440, 440 * 16 / 9) : Size(440, 956);
const _canvasScale = _android ? 1080 / 440 : 3.0;

class _Panel {
  const _Panel(this.file, this.headline, this.subline, this.tilt);
  final String file, headline, subline;

  /// -1 leans left, 1 leans right, 0 stands upright.
  final double tilt;
}

void main() {
  testWidgets('store marketing', (tester) async {
    await loadFonts();
    final data = await tester.runAsync(() => GameData.load((n) => File('assets/data/$n.json').readAsString()));
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = Size(_phone.width * 3, _phone.height * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: _topInset * 3, bottom: _bottomInset * 3);
    tester.view.viewPadding = const FakeViewPadding(top: _topInset * 3, bottom: _bottomInset * 3);
    addTearDown(tester.view.reset);

    // ------------------------------------------------------------------ the dynasty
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
    // ignore: avoid_print
    print('schools: ${l.schools.length}, seed $seed');
    final state = AppState()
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
        key: _appKey,
        child: CampusDynastyApp(state: state),
      ),
    );

    Future<void> settle([int frames = 12]) async {
      for (var i = 0; i < frames; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    final shots = <String, ui.Image>{};
    Future<void> grab(String name) async {
      await settle();
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(_appKey));
      shots[name] = (await tester.runAsync(() => ro.toImage(pixelRatio: 3)))!;
    }

    NavigatorState nav() => tester.state<NavigatorState>(find.byType(Navigator).first);
    Future<void> page(String name, Widget w, {Future<void> Function()? before}) async {
      nav().push(MaterialPageRoute<void>(builder: (_) => w));
      await settle();
      if (before != null) await before();
      await grab(name);
      nav().pop();
      await settle(4);
    }

    void simTo(int week) {
      while (l.userWeek < week && l.canSimWeek) {
        l.simWeek();
      }
      state.leagueChanged(save: false);
    }

    simTo(16);
    await grab('dashboard');
    final me = l.userSchool;
    nav().push(MaterialPageRoute<void>(builder: (_) => BoxScoreScreen(game: l.seasonGames(me.id).last, live: true)));
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await grab('gamecast');
    nav().pop();
    await settle(4);
    final star = l.rosters[me.id]!.reduce((a, b) => a.overall >= b.overall ? a : b);
    await page('player', PlayerScreen(player: star, school: me));
    await page('rankings', const RankingsScreen());
    simTo(41);
    await page(
      'bracket',
      const NationalTournamentScreen(),
      before: () async {
        await tester.tap(find.text('Excellent Eight').last);
        await settle();
      },
    );
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches();
    state.leagueChanged(save: false);
    await page('coach', CoachPage(coach: l.userCoach));
    l
      ..finishCarousel()
      ..offseasonPlayers()
      ..transferSummaryPending = false;
    final best = (l.uncommittedRecruits.toList()..sort((a, b) => a.natrank.compareTo(b.natrank))).take(4).toList();
    for (final r in best) {
      l.setUserQuota(r, 30);
    }
    state.leagueChanged(save: false);
    await page('recruiting', const RecruitingScreen());

    // dark status bar text on light screens, light on dark / colored ones
    final darkText = <String, bool>{};
    for (final e in shots.entries) {
      final bytes = (await tester.runAsync(() => e.value.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
      var lum = 0.0;
      for (var x = 40; x < e.value.width - 40; x += 40) {
        final i = (30 * e.value.width + x) * 4;
        lum += 0.299 * bytes.getUint8(i) + 0.587 * bytes.getUint8(i + 1) + 0.114 * bytes.getUint8(i + 2);
      }
      darkText[e.key] = lum / ((e.value.width - 80) / 40) > 150;
    }

    // ------------------------------------------------------------------ the panels
    const panels = [
      _Panel('dashboard', 'BUILD YOUR\nDYNASTY', 'Turn any program into a powerhouse', 1),
      _Panel('gamecast', 'PLAY', 'Watch every possession live', -1),
      _Panel('recruiting', 'RECRUIT', 'Points, NIL and the transfer portal', 1),
      _Panel('rankings', 'COMPETE', 'Climb the NET and earn your seed', -1),
      _Panel('bracket', 'DANCE', '68 teams. One champion.', 1),
      _Panel('player', 'DEVELOP', 'Turn four-stars into pros', -1),
      _Panel('coach', 'LEGACY', 'Win it all. Then do it again.', 0),
    ];
    tester.view.physicalSize = Size(_canvas.width * 3, _canvas.height * 3);
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewPadding = FakeViewPadding.zero;
    for (final (i, p) in panels.indexed) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: _panelKey,
            child: _PanelView(panel: p, shot: shots[p.file]!, darkStatus: darkText[p.file]!),
          ),
        ),
      );
      await tester.pump();
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(_panelKey));
      await tester.runAsync(() async {
        final img = await ro.toImage(pixelRatio: _canvasScale);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(_out).createSync(recursive: true);
        File('$_out/${i + 1}_${p.headline.split('\n').first.toLowerCase().replaceAll(' ', '_')}.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    // Google Play's feature graphic: 1024 x 500
    if (_android) {
      tester.view.physicalSize = const Size(512 * 3, 250 * 3);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: _panelKey,
            child: _FeatureGraphic(shot: shots['dashboard']!, darkStatus: darkText['dashboard']!),
          ),
        ),
      );
      await tester.pump();
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(_panelKey));
      await tester.runAsync(() async {
        final img = await ro.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/feature_graphic.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}

const _navy = Color(0xFF0A2A66);
const _blue = Color(0xFF1565C0);
const _sky = Color(0xFF2196F3); // OriginalStyle.cdPrimary
const _orange = Color(0xFFFF8A3D);

class _PanelView extends StatelessWidget {
  const _PanelView({required this.panel, required this.shot, required this.darkStatus});
  final _Panel panel;
  final ui.Image shot;
  final bool darkStatus;

  @override
  Widget build(BuildContext context) {
    final twoLines = panel.headline.contains('\n');
    // the phone: 84% of the panel's width, its top below the headline
    const phoneW = 372.0;
    final phoneTop = twoLines ? 360.0 : 290.0;
    final t = panel.tilt;
    final transform = Matrix4.identity()
      ..setEntry(3, 2, 0.0011)
      ..rotateX(t == 0 ? 0.0 : 0.16)
      ..rotateY(-0.30 * t)
      ..rotateZ(0.07 * t);
    return SizedBox(
      width: _canvas.width,
      height: _canvas.height,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_navy, _blue, _sky],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
          // soft shapes: a court circle and a glow behind the phone
          Positioned(
            left: -120 + 60 * t,
            top: twoLines ? 230 : 170,
            child: _ring(560, Colors.white.withValues(alpha: 0.07), 26),
          ),
          Positioned(right: -160 - 40 * t, bottom: -120, child: _glow(520, _sky.withValues(alpha: 0.55))),
          // headline
          Positioned(
            left: 28,
            right: 28,
            top: 66,
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    panel.headline,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: twoLines ? '3' : _headlineFont,
                      fontSize: twoLines ? 64 : 78,
                      height: 0.98,
                      color: Colors.white,
                      letterSpacing: 1,
                      shadows: const [Shadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 6))],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: 56,
                  height: 5,
                  decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(height: 14),
                Text(
                  panel.subline,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'Ciutadella', fontSize: 23, color: Colors.white.withValues(alpha: 0.88)),
                ),
              ],
            ),
          ),
          // the phone
          Positioned(
            left: (_canvas.width - phoneW) / 2,
            top: phoneTop,
            child: Transform(
              alignment: Alignment.center,
              transform: transform,
              child: _PhoneFrame(width: phoneW, shot: shot, darkStatus: darkStatus),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _ring(double size, Color color, double width) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: width),
    ),
  );

  static Widget _glow(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );
}

/// The phone for the platform: [_IPhoneFrame] or [_AndroidFrame].
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.width, required this.shot, required this.darkStatus});
  final double width;
  final ui.Image shot;
  final bool darkStatus;

  @override
  Widget build(BuildContext context) => _android
      ? _AndroidFrame(width: width, shot: shot, darkStatus: darkStatus)
      : _IPhoneFrame(width: width, shot: shot, darkStatus: darkStatus);
}

/// An iPhone: titanium rim, black bezel, Dynamic Island, side buttons, and the iOS status bar over the
/// screen (9:41, signal, Wi-Fi, battery).
class _IPhoneFrame extends StatelessWidget {
  const _IPhoneFrame({required this.width, required this.shot, required this.darkStatus});
  final double width;
  final ui.Image shot;
  final bool darkStatus;

  @override
  Widget build(BuildContext context) {
    final k = width / (_phone.width + 24); // the screen's points -> this frame's
    final rim = 4.0 * k, bezel = 8.0 * k;
    final screenW = _phone.width * k, screenH = _phone.height * k;
    final h = screenH + 2 * (rim + bezel);
    final statusColor = darkStatus ? Colors.black : Colors.white;
    Widget button(double top, double height, {bool left = true}) => Positioned(
      left: left ? -2.6 * k : null,
      right: left ? null : -2.6 * k,
      top: top * k,
      child: Container(
        width: 4 * k,
        height: height * k,
        decoration: BoxDecoration(color: const Color(0xFF3A3D42), borderRadius: BorderRadius.circular(2 * k)),
      ),
    );
    return SizedBox(
      width: width,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          button(190, 34),
          button(250, 64),
          button(330, 64),
          button(270, 100, left: false),
          Container(
            width: width,
            height: h,
            padding: EdgeInsets.all(rim),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(70 * k),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF8E9299), Color(0xFF45484D), Color(0xFF9DA1A8), Color(0xFF3B3E43)],
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 30)),
                BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 6)),
              ],
            ),
            child: Container(
              padding: EdgeInsets.all(bezel),
              decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(66 * k)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(58 * k),
                child: SizedBox(
                  width: screenW,
                  height: screenH,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RawImage(image: shot, fit: BoxFit.fill),
                      ),
                      // status bar
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 54 * k,
                        child: Padding(
                          padding: EdgeInsets.only(left: 46 * k, right: 34 * k, top: 4 * k),
                          child: Row(
                            children: [
                              Text(
                                '9:41',
                                style: TextStyle(
                                  fontFamily: 'Ciutadella',
                                  fontSize: 19 * k,
                                  color: statusColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Icon(Icons.signal_cellular_alt, size: 20 * k, color: statusColor),
                              SizedBox(width: 5 * k),
                              Icon(Icons.wifi, size: 20 * k, color: statusColor),
                              SizedBox(width: 5 * k),
                              _Battery(scale: k, color: statusColor),
                            ],
                          ),
                        ),
                      ),
                      // Dynamic Island
                      Positioned(
                        top: 12 * k,
                        left: (screenW - 124 * k) / 2,
                        child: Container(
                          width: 124 * k,
                          height: 36 * k,
                          decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(18 * k)),
                        ),
                      ),
                      // home indicator
                      Positioned(
                        bottom: 8 * k,
                        left: (screenW - 140 * k) / 2,
                        child: Container(
                          width: 140 * k,
                          height: 5 * k,
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(3 * k),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An Android phone (Pixel-style): a thin dark frame, the punch-hole camera, buttons on the right, the
/// Android status bar (time left; Wi-Fi, signal, battery right) and the gesture bar.
class _AndroidFrame extends StatelessWidget {
  const _AndroidFrame({required this.width, required this.shot, required this.darkStatus});
  final double width;
  final ui.Image shot;
  final bool darkStatus;

  @override
  Widget build(BuildContext context) {
    final k = width / (_phone.width + 18);
    final rim = 3.0 * k, bezel = 6.0 * k;
    final screenW = _phone.width * k, screenH = _phone.height * k;
    final h = screenH + 2 * (rim + bezel);
    final statusColor = darkStatus ? const Color(0xFF1F1F1F) : Colors.white;
    Widget button(double top, double height) => Positioned(
      right: -2.4 * k,
      top: top * k,
      child: Container(
        width: 3.6 * k,
        height: height * k,
        decoration: BoxDecoration(color: const Color(0xFF2B2D31), borderRadius: BorderRadius.circular(2 * k)),
      ),
    );
    return SizedBox(
      width: width,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          button(170, 48),
          button(250, 96),
          Container(
            width: width,
            height: h,
            padding: EdgeInsets.all(rim),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(48 * k),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4A4D52), Color(0xFF202225), Color(0xFF3C3F44)],
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 30)),
                BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 6)),
              ],
            ),
            child: Container(
              padding: EdgeInsets.all(bezel),
              decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(45 * k)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(40 * k),
                child: SizedBox(
                  width: screenW,
                  height: screenH,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RawImage(image: shot, fit: BoxFit.fill),
                      ),
                      // status bar
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 40 * k,
                        child: Padding(
                          padding: EdgeInsets.only(left: 26 * k, right: 22 * k, top: 2 * k),
                          child: Row(
                            children: [
                              Text(
                                '12:30',
                                style: TextStyle(fontFamily: 'Ciutadella', fontSize: 16 * k, color: statusColor),
                              ),
                              const Spacer(),
                              Icon(Icons.wifi, size: 17 * k, color: statusColor),
                              SizedBox(width: 3 * k),
                              Icon(Icons.signal_cellular_4_bar, size: 16 * k, color: statusColor),
                              SizedBox(width: 2 * k),
                              Icon(Icons.battery_full, size: 17 * k, color: statusColor),
                            ],
                          ),
                        ),
                      ),
                      // punch-hole camera
                      Positioned(
                        top: 12 * k,
                        left: (screenW - 15 * k) / 2,
                        child: Container(
                          width: 15 * k,
                          height: 15 * k,
                          decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
                        ),
                      ),
                      // gesture bar
                      Positioned(
                        bottom: 8 * k,
                        left: (screenW - 108 * k) / 2,
                        child: Container(
                          width: 108 * k,
                          height: 4 * k,
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(2 * k),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Google Play's feature graphic (1024 x 500 at 2x): the name and line on the left, the dashboard in a
/// tilted phone on the right.
class _FeatureGraphic extends StatelessWidget {
  const _FeatureGraphic({required this.shot, required this.darkStatus});
  final ui.Image shot;
  final bool darkStatus;

  @override
  Widget build(BuildContext context) {
    final transform = Matrix4.identity()
      ..setEntry(3, 2, 0.0011)
      ..rotateX(0.16)
      ..rotateY(-0.30)
      ..rotateZ(0.09);
    return SizedBox(
      width: 512,
      height: 250,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_navy, _blue, _sky],
                  stops: [0, 0.6, 1],
                ),
              ),
            ),
          ),
          Positioned(left: 150, top: -150, child: _PanelView._ring(420, Colors.white.withValues(alpha: 0.07), 18)),
          Positioned(right: -120, bottom: -160, child: _PanelView._glow(380, _sky.withValues(alpha: 0.6))),
          Positioned(
            left: 34,
            top: 0,
            bottom: 0,
            width: 280,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: const Text(
                    'HOOPS\nDYNASTY',
                    style: TextStyle(
                      fontFamily: '2',
                      fontSize: 50,
                      height: 0.98,
                      color: Colors.white,
                      letterSpacing: 1,
                      shadows: [Shadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 5))],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(height: 12),
                Text(
                  'Build a college basketball dynasty',
                  style: TextStyle(fontFamily: 'Ciutadella', fontSize: 17, color: Colors.white.withValues(alpha: 0.9)),
                ),
              ],
            ),
          ),
          Positioned(
            right: 34,
            top: 26,
            child: Transform(
              alignment: Alignment.center,
              transform: transform,
              child: _PhoneFrame(width: 150, shot: shot, darkStatus: darkStatus),
            ),
          ),
        ],
      ),
    );
  }
}

class _Battery extends StatelessWidget {
  const _Battery({required this.scale, required this.color});
  final double scale;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Row(
      children: [
        Container(
          width: 26 * k,
          height: 13 * k,
          padding: EdgeInsets.all(1.6 * k),
          decoration: BoxDecoration(
            border: Border.all(color: color.withValues(alpha: 0.5), width: 1.2 * k),
            borderRadius: BorderRadius.circular(4 * k),
          ),
          child: Container(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2 * k)),
          ),
        ),
        SizedBox(width: 1.2 * k),
        Container(
          width: 1.8 * k,
          height: 5 * k,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.5),
            borderRadius: BorderRadius.horizontal(right: Radius.circular(math.max(1, 1.5 * k))),
          ),
        ),
      ],
    );
  }
}
