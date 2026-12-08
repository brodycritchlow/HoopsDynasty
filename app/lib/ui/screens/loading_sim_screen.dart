import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../style.dart';
import '../../util/app_log.dart';

/// LoadingSimWeek (the original "loadingWeek" route): a spinner and "Simulating Game..." while the
/// week is simulated, then back to the dashboard.
///
/// The simulation itself takes ~0.1 s (128 games); the original spent its time writing every result
/// to SQLite. [minimumDisplay] keeps the screen up long enough to read instead of flashing.
class LoadingSimScreen extends StatefulWidget {
  const LoadingSimScreen({
    super.key,
    required this.work,
    this.title = 'Simulating Game...',
    this.minimumDisplay = const Duration(milliseconds: 700),
  });
  final FutureOr<void> Function() work;
  final String title;
  final Duration minimumDisplay;

  @override
  State<LoadingSimScreen> createState() => _LoadingSimScreenState();
}

class _LoadingSimScreenState extends State<LoadingSimScreen> {
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final started = DateTime.now();
    // let the spinner paint before the (synchronous) simulation runs
    await Future<void>.delayed(const Duration(milliseconds: 50));
    appLog.step(widget.title);
    try {
      await widget.work();
    } on Object catch (e, st) {
      appLog.error(e, st, context: widget.title);
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (mounted) context.app.checkLeague(widget.title);
    final left = widget.minimumDisplay - DateTime.now().difference(started);
    if (left > Duration.zero) await Future<void>.delayed(left);
    if (!mounted) return;
    // close this screen only: something may have opened on top meanwhile (e.g. a page the new
    // dashboard opens on its own), and a plain pop would close that instead
    final route = ModalRoute.of(context);
    final nav = Navigator.of(context);
    if (route == null || route.isCurrent) {
      nav.pop(true);
    } else {
      nav.removeRoute(route, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: style.backColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_failed)
                const SizedBox(width: 44, height: 44, child: CircularProgressIndicator(color: OriginalStyle.cdPrimary)),
              const SizedBox(height: 20),
              Text(
                _failed ? 'Unable to finish this step. Details are available in Settings > Logs.' : widget.title,
                textAlign: TextAlign.center,
                style: style.plain(size: 17),
              ),
              if (_failed)
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text('Back', style: style.bold()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
