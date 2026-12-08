import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_log.dart';
import '../app_state.dart';

void openLogs(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LogsScreen()));

/// Settings > Logs (not in the original): the app's log, newest at the bottom, errors in red and warnings
/// in orange. Copy puts a bug report on the clipboard (version, device, the open game, then the recent
/// log) to paste into a message; the whole log is in the Files app (Campus Dynasty > logs).
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  bool _problemsOnly = false;

  static bool _isProblem(String line) => line.contains(' ERROR ') || line.contains(' WARN ');

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final all = appLog.lines;
    final errorCount = all.where((l) => l.contains(' ERROR ')).length;
    final warnCount = all.where((l) => l.contains(' WARN ')).length;
    // an error's stack trace follows it on the same entry, so filter whole entries
    final lines = _problemsOnly ? all.where(_isProblem).toList() : all;
    return Scaffold(
      backgroundColor: style.backColor,
      appBar: AppBar(
        backgroundColor: style.backColor,
        foregroundColor: style.greyText,
        centerTitle: true,
        title: Text('Logs', style: style.plain(color: style.textColor, size: 22)),
        actions: [
          IconButton(
            tooltip: 'Copy Bug Report',
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: appLog.bugReport()));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Bug report copied: paste it into a message')));
            },
          ),
          IconButton(
            tooltip: 'Clear Logs',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await appLog.clear();
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${all.length} entries · $errorCount error${errorCount == 1 ? '' : 's'} · '
                    '$warnCount warning${warnCount == 1 ? '' : 's'}\n'
                    'Also in Files: Campus Dynasty › logs',
                    style: style.plain(size: 13),
                  ),
                ),
                FilterChip(
                  label: const Text('Problems only'),
                  selected: _problemsOnly,
                  onSelected: (v) => setState(() => _problemsOnly = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: lines.isEmpty
                ? Center(
                    child: Text('Nothing logged yet', style: style.plain(color: style.greyText, size: 17)),
                  )
                : ListView.builder(
                    reverse: true, // newest at the bottom, scrolled into view
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    itemCount: lines.length,
                    itemBuilder: (context, i) {
                      final line = lines[lines.length - 1 - i];
                      final error = line.contains(' ERROR ');
                      final warning = line.contains(' WARN ');
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: SelectableText(
                          line,
                          style: TextStyle(
                            fontFamily: 'Menlo',
                            fontFamilyFallback: const ['Courier', 'monospace'],
                            fontSize: 11,
                            color: error ? Colors.red : (warning ? Colors.orange.shade800 : style.textColor),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
