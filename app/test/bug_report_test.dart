import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/util/app_log.dart';
import 'package:campus_dynasty/util/bug_report.dart';
import 'package:flutter_test/flutter_test.dart';

// Plain tests only: a file with widget tests fakes every HTTP request (status 400).
void main() {
  test('a report goes to the webhook as a message with the full report attached', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    late String body, type;
    server.listen((req) async {
      type = req.headers.contentType.toString();
      body = await utf8.decoder.bind(req).join();
      req.response.statusCode = 200;
      await req.response.close();
    });
    appLog.game('a game event');
    await sendBugReport('The bracket was empty', webhook: Uri.parse('http://127.0.0.1:${server.port}/hook'));
    expect(type, startsWith('multipart/form-data'));
    expect(body, contains('name="payload_json"'));
    expect(body, contains('Bug report'));
    expect(body, contains('filename="bug-report.txt"'));
    expect(body, contains('What happened:\nThe bracket was empty'));
    expect(body, contains('a game event'));
  });

  test('a webhook error is an error', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      await req.drain<void>();
      req.response.statusCode = 400;
      await req.response.close();
    });
    expect(
      () => sendBugReport('x', webhook: Uri.parse('http://127.0.0.1:${server.port}/hook')),
      throwsA(isA<HttpException>()),
    );
  });
}
