import 'package:material_ui/material_ui.dart';

import 'ui/app_state.dart';
import 'ui/screens/dev_gallery.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CampusDynastyApp(state: await AppState.load()));
}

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
