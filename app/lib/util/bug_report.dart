import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'app_log.dart';

/// Where bug reports go: a Discord webhook, given at build time so it stays out of the repository:
///   flutter build ios --dart-define=BUG_WEBHOOK=https://discord.com/api/webhooks/...
/// Empty: reports can't be sent (the screen copies them instead).
const bugWebhook = String.fromEnvironment('BUG_WEBHOOK');

bool get canSendBugReports => bugWebhook.isNotEmpty;

/// The text of a report: what the player wrote, then [AppLog.bugReport] (version, device, game, log).
String bugReportText(String description) {
  final what = description.trim().isEmpty ? '(no description)' : description.trim();
  return 'What happened:\n$what\n\n${appLog.bugReport()}';
}

/// Sends a report to the webhook: a short message (what happened, version, game) with the whole report
/// attached as bug-report.txt. Throws on a network or HTTP failure.
Future<void> sendBugReport(String description, {Uri? webhook, HttpClient? client}) async {
  final url = webhook ?? Uri.parse(bugWebhook);
  final report = bugReportText(description);
  final header = report.split('\n---').first;
  final content = '🐞 **Bug report**\n${header.length > 1900 ? '${header.substring(0, 1900)}…' : header}';
  const boundary = '----CampusDynastyBugReport';
  final body = BytesBuilder()
    ..add(
      utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="payload_json"\r\n'
        'Content-Type: application/json\r\n\r\n'
        '${jsonEncode({
          'content': content,
          'allowed_mentions': {'parse': <String>[]},
        })}\r\n'
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="files[0]"; filename="bug-report.txt"\r\n'
        'Content-Type: text/plain; charset=utf-8\r\n\r\n',
      ),
    )
    ..add(utf8.encode(report))
    ..add(utf8.encode('\r\n--$boundary--\r\n'));
  final http = client ?? HttpClient();
  try {
    final req = await http.postUrl(url).timeout(const Duration(seconds: 15));
    req.headers.contentType = ContentType('multipart', 'form-data', parameters: {'boundary': boundary});
    req.add(body.takeBytes());
    final res = await req.close().timeout(const Duration(seconds: 20));
    await res.drain<void>();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Bug report upload failed: HTTP ${res.statusCode}');
    }
    appLog.info('Bug report sent');
  } finally {
    if (client == null) http.close();
  }
}
