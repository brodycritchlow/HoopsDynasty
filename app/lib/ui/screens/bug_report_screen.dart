import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_log.dart';
import '../../util/bug_report.dart';
import '../app_state.dart';
import '../style.dart';

void openBugReport(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BugReportScreen()));

/// Settings > Submit a Bug Report, and the 🐞 on the home screen (not in the original; replaced the Logs
/// screen): the player says what happened and Send posts it with the app's recent log (version, device,
/// game, log: [AppLog.bugReport]) to the developers' Discord. When it can't be sent (no connection, or a
/// build without a webhook) the report is copied to paste into a message instead.
class BugReportScreen extends StatefulWidget {
  const BugReportScreen({super.key, this.send = sendBugReport, this.canSend});

  /// The upload (tests pass a fake).
  final Future<void> Function(String description) send;

  /// Overrides [canSendBugReports] (tests).
  final bool? canSend;

  @override
  State<BugReportScreen> createState() => _BugReportScreenState();
}

class _BugReportScreenState extends State<BugReportScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _copy(String message) async {
    await Clipboard.setData(ClipboardData(text: bugReportText(_text.text)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    if (!(widget.canSend ?? canSendBugReports)) {
      await _copy('Bug report copied: paste it into a message to the developer');
      return;
    }
    setState(() => _sending = true);
    try {
      await widget.send(_text.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bug report sent. Thank you!')));
      Navigator.of(context).pop();
    } catch (e, st) {
      appLog.error(e, st, context: 'sending a bug report');
      if (!mounted) return;
      setState(() => _sending = false);
      await _copy("Couldn't send the report, so it was copied: paste it into a message to the developer");
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    // the app's form look (Edit School / Edit Player): flat bar on the background, a card, the centered
    // floating button of Continue / Advance
    return Scaffold(
      backgroundColor: style.backColor,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: style.backColor,
        foregroundColor: style.greyText,
        centerTitle: true,
        title: Text('Report a Bug', style: style.plain(color: style.textColor, size: 22)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
        children: [
          style.section(
            title: 'What happened?',
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              TextField(
                controller: _text,
                minLines: 4,
                maxLines: 10,
                textCapitalization: TextCapitalization.sentences,
                style: style.plain(color: style.textColor, size: 17),
                decoration: InputDecoration(
                  hintText: 'What you were doing and what went wrong',
                  hintStyle: style.plain(color: style.greyText.withValues(alpha: 0.6), size: 17),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your game version, device and recent activity are sent with it.',
                textAlign: TextAlign.center,
                style: style.plain(size: 14),
              ),
            ],
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: OriginalStyle.cdSecondary,
        foregroundColor: Colors.white,
        onPressed: _sending ? null : _submit,
        icon: _sending
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.send),
        label: Text(_sending ? 'Sending...' : 'Send', style: style.bold(size: 18, color: Colors.white)),
      ),
    );
  }
}
