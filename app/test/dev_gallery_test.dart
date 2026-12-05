import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/dev_gallery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle, waitFor;

void main() {
  testWidgets('dev gallery: opens screens on throwaway leagues, saves nothing', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    expect(DevGalleryScreen.available, isTrue); // tests run in debug mode
    final state = AppState()..seenTutorials.addAll(['opens', 'carousel', 'dashboard']);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.text('Screen Gallery (dev)'));
    await settle(tester);
    await tester.ensureVisible(find.text('Statistics'));
    await settle(tester);
    await tester.tap(find.text('Statistics'));
    await waitFor(tester, find.text('PPG'));
    expect(state.sandbox, isTrue);
    expect(state.league!.userWeek, 11);
    await tester.pageBack();
    await settle(tester);
    await tester.dragUntilVisible(
      find.text('Available Jobs (carousel)'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    await settle(tester);
    await tester.tap(find.text('Available Jobs (carousel)'));
    for (var i = 0; i < 40 && find.text('Sort By:').evaluate().isEmpty; i++) {
      await settle(tester);
    }
    expect(find.text('Sort By:'), findsOneWidget);
    expect(state.league!.carousel, isNotNull);
    expect(state.league!.saveId, isNull);
    // offseason screens block Back: the Gallery button still returns to the gallery
    await tester.tap(find.text('Gallery'));
    await settle(tester);
    expect(find.text('Screen Gallery (dev)'), findsOneWidget);
  });
}
