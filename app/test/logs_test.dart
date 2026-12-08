import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/util/app_log.dart';
import 'package:flutter_test/flutter_test.dart';

import 'flow_test.dart' show settle;

void main() {
  test('the log keeps info and errors with their stack traces', () {
    appLog.info('Sim Week 3');
    try {
      throw StateError('boom');
    } catch (e, st) {
      appLog.error(e, st, context: 'Simulating Game...');
    }
    final text = appLog.text;
    expect(text, contains('INFO  Sim Week 3'));
    expect(text, contains('ERROR Simulating Game...: Bad state: boom'));
    expect(text, contains('logs_test.dart')); // the stack trace
  });

  testWidgets('the home screen opens the Logs screen', (tester) async {
    appLog.error(StateError('shown'), null, context: 'Test');
    await tester.pumpWidget(CampusDynastyApp(state: AppState()..seenTutorials.add('opens')));
    await settle(tester);
    await tester.tap(find.byTooltip('Logs'));
    await settle(tester);
    expect(find.text('Logs'), findsOneWidget);
    expect(find.textContaining('Bad state: shown'), findsOneWidget);
    await tester.tap(find.text('Errors only'));
    await settle(tester);
    expect(find.textContaining('Bad state: shown'), findsOneWidget);
  });
}
