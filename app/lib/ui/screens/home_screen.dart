import 'package:material_ui/material_ui.dart';

import 'logs_screen.dart';

import '../app_state.dart';
import '../style.dart';
import 'about_screen.dart';
import 'dev_gallery.dart';
import 'load_game_screen.dart';
import 'new_coach_screen.dart';

/// SplashPage: logo, New Game, Load Game and About Campus Dynasty on the blue background; on the first
/// launch the "Welcome to Campus Dynasty!" note.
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
          title: Text('Welcome to Campus Dynasty!', style: style.bold(size: 20)),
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
    final original = style.mode == UiMode.original;
    final bg = original ? OriginalStyle.cdPrimary : style.backColor;
    final fg = original ? Colors.white : style.textColor;
    return Scaffold(
      backgroundColor: bg,
      // the log, even when no game can be opened
      floatingActionButtonLocation: FloatingActionButtonLocation.endTop,
      floatingActionButton: IconButton(
        tooltip: 'Logs',
        icon: Icon(Icons.bug_report_outlined, color: fg.withValues(alpha: 0.6)),
        onPressed: () => openLogs(context),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Image.asset(
                original ? 'assets/images/icon_white.png' : 'assets/images/icon_color.png',
                height: 120,
                errorBuilder: (_, _, _) => const SizedBox(height: 120),
              ),
              const SizedBox(height: 24),
              Text(
                'Campus Dynasty',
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
                  backgroundColor: original ? Colors.white : null,
                  foregroundColor: original ? OriginalStyle.cdPrimary : null,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(original ? 8 : 14)),
                ),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewCoachScreen())),
                child: Text('New Game', style: style.bold(size: 18, color: original ? OriginalStyle.cdPrimary : null)),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: original ? Colors.white : null,
                  side: original ? const BorderSide(color: Colors.white, width: 1.5) : null,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(original ? 8 : 14)),
                ),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoadGameScreen())),
                child: Text('Load Game', style: style.bold(size: 18, color: original ? Colors.white : null)),
              ),
              const SizedBox(height: 4),
              if (DevGalleryScreen.available)
                TextButton(
                  onPressed: () => openDevGallery(context),
                  child: Text('Screen Gallery (dev)', style: style.plain(color: fg.withValues(alpha: 0.7), size: 14)),
                ),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutScreen())),
                child: Text('About Campus Dynasty', style: style.plain(color: fg, size: 16)),
              ),
              Center(
                child: SegmentedButton<UiMode>(
                  segments: const [
                    ButtonSegment(value: UiMode.original, label: Text('Original')),
                    ButtonSegment(value: UiMode.modern, label: Text('Modern')),
                  ],
                  selected: {style.mode},
                  onSelectionChanged: (s) => context.app.setMode(s.first),
                  style: original
                      ? SegmentedButton.styleFrom(
                          foregroundColor: Colors.white,
                          selectedForegroundColor: OriginalStyle.cdPrimary,
                          selectedBackgroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white70),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
