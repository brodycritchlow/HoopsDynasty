import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// The app's log (not in the original): errors with their stack traces and a trail of what the player
/// did before them (sims, offseason steps, saves). Kept in memory for Settings > Logs and appended to
/// `<Documents>/logs/campus_dynasty.log` (visible in the iOS Files app); the file is rotated to `.1` past
/// [maxBytes].
class AppLog {
  AppLog._();
  static final instance = AppLog._();

  static const maxBytes = 1024 * 1024;
  static const maxLines = 2000;

  final List<String> _lines = [];
  File? _file;
  RandomAccessFile? _out;

  /// Written as the last line when the app goes to the background; if the previous session's log doesn't
  /// end with it, that session ended unexpectedly (killed or crashed).
  static const pausedMarker = 'App in background';

  /// The log, oldest first (this run plus the previous runs read from the file).
  List<String> get lines => List.unmodifiable(_lines);

  File? get file => _file;

  /// Opens the log file and loads its tail. Safe to call more than once; failures only disable the file.
  Future<void> init() async {
    if (_file != null) return;
    try {
      final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/logs');
      await dir.create(recursive: true);
      final f = File('${dir.path}/campus_dynasty.log');
      String? lastLine;
      if (await f.exists()) {
        if (await f.length() > maxBytes) await f.rename('${f.path}.1');
      }
      if (await f.exists()) {
        final old = await f.readAsLines();
        _lines.insertAll(0, old.length > maxLines ? old.sublist(old.length - maxLines) : old);
        lastLine = old.where((l) => l.trim().isNotEmpty).lastOrNull;
      }
      _file = f;
      _out = f.openSync(mode: FileMode.append);
      if (lastLine != null && !lastLine.contains(pausedMarker) && !lastLine.contains('App started')) {
        warn(
          'Previous session ended unexpectedly (killed or crashed) after: ${lastLine.length > 300 ? lastLine.substring(0, 300) : lastLine}',
        );
      }
    } catch (_) {
      // no file: the in-memory log still works
    }
  }

  void info(String message) => _add('INFO ', message);

  /// Something that happened in the game to the user (a player leaving, a move, a firing): the trail to
  /// check a "it did X silently" report against.
  void game(String message) => _add('GAME ', message);

  void warn(String message) => _add('WARN ', message);

  /// Memory in use now and at most this run (resident set), e.g. "mem 412/530 MB".
  static String memory() {
    try {
      return 'mem ${ProcessInfo.currentRss >> 20}/${ProcessInfo.maxRss >> 20} MB';
    } catch (_) {
      return 'mem ?';
    }
  }

  /// A step with the memory use (the trail to read after a crash).
  void step(String message) => _add('INFO ', '$message (${memory()})');

  void error(Object error, StackTrace? stack, {String? context}) {
    final b = StringBuffer(context == null ? '$error' : '$context: $error');
    if (stack != null) b.write('\n${stack.toString().trimRight()}');
    _add('ERROR', b.toString());
  }

  void _add(String level, String message) {
    final line = '${DateTime.now().toIso8601String()} $level $message';
    _lines.add(line);
    if (_lines.length > maxLines) _lines.removeRange(0, _lines.length - maxLines);
    if (kDebugMode) debugPrint(line);
    // written at once (synchronously, flushed) so the last line before a crash is on disk
    final out = _out;
    if (out == null) return;
    try {
      out.writeStringSync('$line\n');
      out.flushSync();
    } catch (_) {}
  }

  /// Everything as one text (for Copy).
  String get text => _lines.join('\n');

  /// Describes the open game for [bugReport] (set by the app: school, slot, season, week).
  String? Function()? describeState;

  /// What to paste into a bug report: the app version, the device, the open game, the errors and
  /// warnings count, then the last [tail] entries.
  String bugReport({int tail = 400}) {
    final b = StringBuffer()
      ..writeln('Campus Dynasty $appVersion (${kReleaseMode ? 'release' : 'debug'})')
      ..writeln('Device: ${_platform()}');
    try {
      final state = describeState?.call();
      if (state != null) b.writeln('Game: $state');
    } catch (e) {
      b.writeln('Game: ? ($e)');
    }
    final errors = _lines.where((l) => l.contains(' ERROR ')).length;
    final warnings = _lines.where((l) => l.contains(' WARN ')).length;
    b
      ..writeln('Log: ${_lines.length} entries, $errors errors, $warnings warnings (${memory()})')
      ..writeln('---');
    final from = _lines.length > tail ? _lines.length - tail : 0;
    for (var i = from; i < _lines.length; i++) {
      b.writeln(_lines[i]);
    }
    return b.toString();
  }

  static String _platform() {
    try {
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    } catch (_) {
      return '?';
    }
  }

  /// Issues the last [checkState] found, so each one is logged once while it lasts.
  Set<String> _knownIssues = {};

  /// Logs the [issues] a consistency check found that weren't already logged ([where]: what just ran).
  void checkState(Iterable<String> issues, {required String where}) {
    final now = issues.toSet();
    final fresh = now.difference(_knownIssues);
    _knownIssues = now;
    if (fresh.isEmpty) return;
    final shown = fresh.take(10).toList();
    warn(
      'Consistency check after $where: ${fresh.length} issue${fresh.length == 1 ? '' : 's'}\n'
      '${shown.map((i) => '  - $i').join('\n')}${fresh.length > shown.length ? '\n  ...' : ''}',
    );
  }

  Future<void> clear() async {
    _lines.clear();
    try {
      _out?.truncateSync(0);
      _out?.setPositionSync(0);
    } catch (_) {}
  }
}

AppLog get appLog => AppLog.instance;

/// The app version (pubspec.yaml's; a test keeps them equal).
const appVersion = '0.9.0+1';

/// Logs the screens the user opens and leaves (the steps to reproduce a bug). A route's screen is the
/// first widget in it named like `...Screen` / `...Page` (dialogs and sheets are logged by kind).
class AppLogNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _log('Open', route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _log('Replace with', newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      appLog.info('Close ${_names[route] ?? _kind(route)}');

  final _names = Expando<String>();

  void _log(String verb, Route<dynamic> route) {
    // the route's widgets are built in the next frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final name = _screenName(route);
      _names[route] = name;
      appLog.info('$verb $name');
    });
  }

  static String _kind(Route<dynamic> route) => switch (route) {
    PopupRoute() => 'popup',
    _ => route.settings.name ?? 'screen',
  };

  static String _screenName(Route<dynamic> route) {
    final root = route is ModalRoute ? route.subtreeContext : null;
    if (root == null) return _kind(route);
    String? found;
    var budget = 400;
    void visit(Element e) {
      if (found != null || --budget < 0) return;
      final type = e.widget.runtimeType.toString();
      if (!type.startsWith('_') && (type.endsWith('Screen') || type.endsWith('Page'))) {
        found = type;
        return;
      }
      e.visitChildElements(visit);
    }

    if (root is Element) {
      root.visitChildElements(visit);
    }
    return found ?? _kind(route);
  }
}

/// Logs the app going to the background and back, and iOS / Android low-memory warnings (the app is
/// often killed soon after one, with no error to catch).
class AppLogObserver with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) appLog.step(AppLog.pausedMarker);
    if (state == AppLifecycleState.resumed) appLog.step('App resumed');
  }

  @override
  void didHaveMemoryPressure() => appLog.warn('Low memory warning from the system (${AppLog.memory()})');
}

/// Routes every uncaught error to the log: framework errors (build / layout / gestures), errors from the
/// platform dispatcher, and anything escaping [body] (the zone around runApp).
Future<void> runLogged(Future<void> Function() body) async {
  await runZonedGuarded(() async {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      appLog.error(details.exception, details.stack, context: 'Flutter ${details.context ?? ''}'.trim());
      previous?.call(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      appLog.error(error, stack, context: 'Uncaught');
      return true;
    };
    await body();
  }, (error, stack) => appLog.error(error, stack, context: 'Uncaught (zone)'));
}
