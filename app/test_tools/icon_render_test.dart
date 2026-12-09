// Renders the app icon (a white basketball on the brand blue) and the home screen's white mark:
//   flutter test test_tools/icon_render_test.dart --dart-define=OUT=<dir>
// Writes icon_<px>.png (full square icon), fg_<px>.png (the Android adaptive foreground: the ball in the
// 66% safe zone on transparent) and mark.png (the white ball alone, for the home screen).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('OUT', defaultValue: 'build/icons');
const blueTop = Color(0xFF2196F3); // OriginalStyle.cdPrimary
const blueBottom = Color(0xFF1565C0);

/// A basketball in white lines: the ball's outline, the two straight seams and the two curved side seams.
class BallPainter extends CustomPainter {
  const BallPainter({this.color = Colors.white});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final stroke = r * 0.11;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final inner = r - stroke / 2;
    canvas.drawCircle(c, inner, p);
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: inner)));
    canvas.drawLine(Offset(c.dx, c.dy - r), Offset(c.dx, c.dy + r), p);
    canvas.drawLine(Offset(c.dx - r, c.dy), Offset(c.dx + r, c.dy), p);
    // side seams: arcs of a larger circle centred outside the ball, left and right
    final big = r * 1.15;
    for (final side in [-1.0, 1.0]) {
      final centre = Offset(c.dx + side * (r * 1.55), c.dy);
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: big),
        side < 0 ? -math.pi / 2.6 : math.pi - math.pi / 2.6,
        2 * math.pi / 2.6,
        false,
        p,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BallPainter old) => old.color != color;
}

Widget _icon(double size) => Container(
  width: size,
  height: size,
  decoration: const BoxDecoration(
    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [blueTop, blueBottom]),
  ),
  alignment: Alignment.center,
  child: SizedBox(
    width: size * 0.58,
    height: size * 0.58,
    child: const CustomPaint(painter: BallPainter()),
  ),
);

Widget _foreground(double size) => SizedBox(
  width: size,
  height: size,
  child: Center(
    child: SizedBox(
      width: size * 0.42,
      height: size * 0.42,
      child: const CustomPaint(painter: BallPainter()),
    ),
  ),
);

void main() {
  testWidgets('icons', (tester) async {
    Future<void> render(Widget w, double logical, String name) async {
      tester.view.physicalSize = Size(logical, logical);
      tester.view.devicePixelRatio = 1;
      const key = ValueKey('icon');
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(key: key, child: w),
          ),
        ),
      );
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final img = await ro.toImage();
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(_out).createSync(recursive: true);
        File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    addTearDown(tester.view.reset);
    await render(_icon(1024), 1024, 'icon_1024');
    for (final px in [108, 162, 216, 324, 432]) {
      await render(_foreground(px.toDouble()), px.toDouble(), 'fg_$px');
    }
    await render(const SizedBox(width: 512, height: 512, child: CustomPaint(painter: BallPainter())), 512, 'mark');
  });
}
