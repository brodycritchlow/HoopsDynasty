import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/app_state.dart';
import 'util/app_log.dart';
import 'ui/screens/dev_gallery.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/shell.dart';

Future<void> main() => runLogged(() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appLog.init();
  WidgetsBinding.instance.addObserver(AppLogObserver());
  appLog.step(
    'App started ($appVersion ${kReleaseMode ? 'release' : 'debug'}, ${Platform.operatingSystem} '
    '${Platform.operatingSystemVersion})',
  );
  // in release a broken widget shows this instead of a blank grey box
  if (kReleaseMode) ErrorWidget.builder = (details) => _BrokenWidget(details);
  final state = await AppState.load();
  appLog.describeState = state.describeGame;
  runApp(CampusDynastyApp(state: state));
});

/// What a widget that failed to build shows in release: a short notice pointing at Settings > Logs.
class _BrokenWidget extends StatelessWidget {
  const _BrokenWidget(this.details);
  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Container(
      color: const Color(0xFFFFF3E0),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Text(
        'Something went wrong here. The details are in Settings > Logs.\n${details.exceptionAsString()}',
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFF8A3A00), fontSize: 13),
      ),
    ),
  );
}

/// One observer for the app's lifetime (the MaterialApp is rebuilt on every league change).
final _navigatorLog = AppLogNavigatorObserver();

class CampusDynastyApp extends StatelessWidget {
  const CampusDynastyApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final league = state.league;
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            navigatorObservers: [_navigatorLog],
            title: 'Campus Dynasty',
            debugShowCheckedModeBanner: false,
            theme: state.style.theme(league?.userSchool),
            home: league == null ? const HomeScreen() : const Shell(),
            // dev Screen Gallery: a way back from every screen, even those that block Back
            builder: (context, child) => state.sandbox ? DevGalleryReturn(child: child!) : child!,
          );
        },
      ),
    );
  }
}
