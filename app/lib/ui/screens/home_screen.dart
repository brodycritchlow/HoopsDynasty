import 'package:material_ui/material_ui.dart';

import 'bug_report_screen.dart';

import '../app_state.dart';
import '../style.dart';
import 'dev_gallery.dart';
import 'load_game_screen.dart';
import 'new_coach_screen.dart';

/// SplashPage: logo, New Game and Load Game on the blue background (no About link: removed); on the first
/// launch the "Welcome to Hoops Dynasty!" note.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.app;
      if (app.tutorialSeen('opens')) return;
      app.markTutorialSeen('opens');
      final style = context.style;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: style.frontColor,
          title: Text('Welcome to Hoops Dynasty!', style: style.bold(size: 20)),
          content: Text(
            'To get started, press the "New Game" button.',
            style: style.plain(color: style.textColor, size: 16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('OK', style: style.plain()),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final bg = OriginalStyle.cdPrimary;
    final fg = Colors.white;
    return Scaffold(
      backgroundColor: bg,
      // report a bug, even when no game can be opened
      floatingActionButtonLocation: FloatingActionButtonLocation.endTop,
      floatingActionButton: IconButton(
        tooltip: 'Report a Bug',
        icon: Icon(Icons.bug_report_outlined, color: fg.withValues(alpha: 0.6)),
        onPressed: () => openBugReport(context),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Image.asset(
                'assets/images/icon_white.png',
                height: 120,
                errorBuilder: (_, _, _) => const SizedBox(height: 120),
              ),
              const SizedBox(height: 24),
              Text(
                'Hoops Dynasty',
                textAlign: TextAlign.center,
                style: style.bold(color: fg, size: 34),
              ),
              const SizedBox(height: 6),
              Text(
                'College Basketball',
                textAlign: TextAlign.center,
                style: style.plain(color: fg.withValues(alpha: 0.7), size: 16),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: OriginalStyle.cdPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewCoachScreen())),
                child: Text('New Game', style: style.bold(size: 18, color: OriginalStyle.cdPrimary)),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white, width: 1.5),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoadGameScreen())),
                child: Text('Load Game', style: style.bold(size: 18, color: Colors.white)),
              ),
              const SizedBox(height: 4),
              if (DevGalleryScreen.available)
                TextButton(
                  onPressed: () => openDevGallery(context),
                  child: Text('Screen Gallery (dev)', style: style.plain(color: fg.withValues(alpha: 0.7), size: 14)),
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
