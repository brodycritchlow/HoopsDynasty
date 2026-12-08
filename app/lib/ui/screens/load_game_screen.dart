import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../league/save_store.dart';
import '../app_state.dart';
import '../style.dart';
import 'loading_sim_screen.dart';

/// LoadGame: one card per save, showing the school letter avatar, school name, mascot and overall
/// coach career record. Tap to load; long-press for "Delete `School Mascot` Save?". With no saves
/// it shows "No Saved Games".
class LoadGameScreen extends StatefulWidget {
  const LoadGameScreen({super.key});

  @override
  State<LoadGameScreen> createState() => _LoadGameScreenState();
}

class _LoadGameScreenState extends State<LoadGameScreen> {
  late Future<List<SaveMeta>> _saves;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _saves = context.app.saves?.list() ?? Future.value(const []);
  }

  void _refresh() {
    final next = context.app.saves!.list();
    setState(() {
      _saves = next;
    });
  }

  Future<void> _open(SaveMeta m) async {
    final app = context.app;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    Object? error;
    // LoadingLoadGame: spinner while the save is read
    await nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Loading Game...',
          minimumDisplay: const Duration(milliseconds: 400),
          work: () async {
            try {
              await app.loadSave(m.id);
            } on Object catch (e) {
              error = e;
            }
          },
        ),
      ),
    );
    if (!mounted) return;
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text("Couldn't load this save: $error")));
      return;
    }
    nav.popUntil((r) => r.isFirst);
  }

  Future<void> _confirmDelete(SaveMeta m) async {
    final style = context.style;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text(
          'Delete ${m.userschoolname} ${m.userschoolmascot} Save?',
          textAlign: TextAlign.center,
          style: style.plain(color: style.textColor, size: 18),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: style.plain()),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: style.bold(color: Colors.white)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await context.app.saves!.delete(m.id);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final original = style.mode == UiMode.original;
    return Scaffold(
      backgroundColor: style.backColor,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: style.backColor,
        foregroundColor: style.greyText,
        centerTitle: true,
        title: Text('Load Game', style: style.plain(color: style.textColor, size: 22)),
      ),
      body: FutureBuilder<List<SaveMeta>>(
        future: _saves,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: OriginalStyle.cdPrimary));
          final saves = snap.data!;
          if (saves.isEmpty) {
            return Center(
              child: Text('No Saved Games', style: style.plain(color: style.greyText, size: 18)),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(8),
            children: [
              for (final m in saves)
                Card(
                  color: style.frontColor,
                  elevation: original ? 6 : 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(original ? 8 : 14)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    leading: SchoolAvatar.letterAvatar(
                      letter: m.userschoolname.isEmpty ? '?' : m.userschoolname[0],
                      font: m.font,
                      color: Colors.white,
                      background: hexToColor(m.color),
                      size: 44,
                    ),
                    title: Text(m.userschoolname, style: style.bold(color: style.textColor, size: 18)),
                    subtitle: Text(
                      '${m.userschoolmascot}\n${weekName(m.week)} - ${m.seasonYear}',
                      style: style.plain(color: Colors.grey, size: 14).copyWith(letterSpacing: 1.5),
                    ),
                    isThreeLine: true,
                    trailing: Text('${m.coachw}-${m.coachl}', style: style.bold(color: style.textColor, size: 18)),
                    onTap: () => _open(m),
                    onLongPress: () => _confirmDelete(m),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Press and hold a save to delete it',
                  textAlign: TextAlign.center,
                  style: style.plain(color: style.greyText, size: 13),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
