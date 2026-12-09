import 'dart:io';

import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/bug_report_screen.dart';
import 'package:campus_dynasty/util/app_log.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('the home screen bug opens Report a Bug; Send posts what happened', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CampusDynastyApp(state: AppState()..seenTutorials.add('opens')));
    await settle(tester);
    await tester.tap(find.byTooltip('Report a Bug'));
    await settle(tester);
    expect(find.text('What happened?'), findsOneWidget);
    // the real screen, with a fake upload
    String? sent;
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushReplacement(
          MaterialPageRoute<void>(builder: (_) => BugReportScreen(canSend: true, send: (d) async => sent = d)),
        );
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'My recruits vanished');
    await tester.tap(find.text('Send'));
    await settle(tester);
    expect(sent, 'My recruits vanished');
    expect(find.text('Bug report sent. Thank you!'), findsOneWidget);
  });

  testWidgets('without a webhook (or when sending fails) the report is copied instead', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(CampusDynastyApp(state: AppState()..seenTutorials.add('opens')));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => BugReportScreen(canSend: true, send: (_) async => throw const SocketException('offline')),
          ),
        );
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Crash on sim');
    await tester.tap(find.text('Send'));
    await settle(tester);
    expect(copied, startsWith('What happened:\nCrash on sim'));
    expect(find.textContaining("Couldn't send the report"), findsOneWidget);
  });

  test('a bug report has the version, the game and the recent log; game events are logged', () {
    appLog.describeState = () => 'UC Davis (slot 2), season 53';
    appLog.game('PG Test Player entered the transfer portal.');
    final report = appLog.bugReport();
    expect(report, startsWith('Hoops Dynasty $appVersion'));
    expect(report, contains('Game: UC Davis (slot 2), season 53'));
    expect(report, contains('GAME  PG Test Player entered the transfer portal.'));
    appLog.describeState = null;
  });

  test('consistency issues are logged once while they last', () {
    int warnings() => appLog.lines.where((l) => l.contains('Consistency check after')).length;
    final before = warnings();
    appLog.checkState(['x on two rosters'], where: 'Sim');
    appLog.checkState(['x on two rosters'], where: 'Sim');
    expect(warnings(), before + 1);
    appLog.checkState([], where: 'Sim');
    appLog.checkState(['x on two rosters'], where: 'Sim');
    expect(warnings(), before + 2);
    appLog.checkState([], where: 'Sim');
  });

  test('appVersion matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':')[1].trim(), appVersion);
  });
}
