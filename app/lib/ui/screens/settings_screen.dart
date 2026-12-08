import 'package:material_ui/material_ui.dart';

import 'logs_screen.dart';

import '../../news/news_ai.dart';
import '../app_state.dart';
import '../style.dart';

/// Settings (SettingsState.build): "Global Settings" (Dark Mode), "Save Settings" (Auto Upgrade,
/// Unlimited Age) and the Sim Season / Sim Regular Season buttons, as in the original. This rebuild's
/// own settings (interface style, Enhanced News, tutorials, quitting) follow underneath.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final app = context.app;
    final league = app.league;
    final original = style.mode == UiMode.original;

    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
      child: Center(
        child: Text(text, style: style.plain(color: style.greyText, size: 19)),
      ),
    );
    Widget toggle(String label, String? detail, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
      title: Text(label, style: style.bold(size: 19)),
      subtitle: detail == null ? null : Text(detail, style: style.plain(size: 16)),
      value: value,
      activeThumbColor: OriginalStyle.cdPrimary,
      activeTrackColor: OriginalStyle.cdPrimary.withValues(alpha: 0.5),
      onChanged: onChanged,
    );
    final originalPart = <Widget>[
      title('Global Settings'),
      toggle('Dark Mode', null, app.dark, app.setDark),
      Divider(indent: 12, endIndent: 12, color: style.greyText.withValues(alpha: 0.5)),
      if (league != null) ...[
        title('Save Settings'),
        toggle(
          'Auto Upgrade',
          'Your players will be automatically upgraded as they gain experience.',
          league.options.autoUpgrade,
          (v) {
            league.options = league.options.copyWith(autoUpgrade: v);
            app.leagueChanged();
          },
        ),
        toggle(
          'Unlimited Age',
          'Your coach will not retire when turning 75. If disabled, option will be given to start as new coach in '
              'same universe.',
          league.options.unlimitedAge,
          (v) {
            league.options = league.options.copyWith(unlimitedAge: v);
            app.leagueChanged();
          },
        ),
      ],
    ];

    final rebuildPart = <Widget>[
      title('App Settings'),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: SegmentedButton<UiMode>(
          segments: const [
            ButtonSegment(value: UiMode.original, label: Text('Original'), icon: Icon(Icons.history)),
            ButtonSegment(value: UiMode.modern, label: Text('Modern'), icon: Icon(Icons.auto_awesome)),
          ],
          selected: {app.mode},
          onSelectionChanged: (s) => app.setMode(s.first),
        ),
      ),
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
        title: Text('Enhanced News', style: style.bold(size: 19)),
        subtitle: FutureBuilder(
          future: app.newsAi.availability(),
          builder: (context, snap) => Text(
            snap.hasData ? 'Stories written on-device. ${snap.data!.message}.' : 'Stories written on-device.',
            style: style.plain(size: 16),
          ),
        ),
        value: app.enhancedNews,
        activeThumbColor: OriginalStyle.cdPrimary,
        activeTrackColor: OriginalStyle.cdPrimary.withValues(alpha: 0.5),
        onChanged: app.setEnhancedNews,
      ),
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        title: Text('Logs', style: style.bold(size: 19)),
        subtitle: Text('Errors and recent actions, to copy and send', style: style.plain(size: 16)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openLogs(context),
      ),
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        title: Text('Reset Tutorials', style: style.bold(size: 19)),
        subtitle: Text('Show the "It\'s time to..." guides again', style: style.plain(size: 16)),
        onTap: app.resetTutorials,
      ),
      if (league != null)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          title: Text('Quit to Main Menu', style: style.bold(size: 19)),
          subtitle: Text('Your game is saved automatically', style: style.plain(size: 16)),
          onTap: () async {
            Navigator.of(context).popUntil((r) => r.isFirst);
            await app.closeLeague();
          },
        ),
      Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text('Version 0.9.0 (rebuild of 0.8.33)', style: style.plain(size: 13))),
      ),
    ];

    if (original) {
      return ListView(
        children: [
          ...originalPart,
          const SizedBox(height: 12),
          Divider(indent: 12, endIndent: 12, color: style.greyText.withValues(alpha: 0.5)),
          ...rebuildPart,
        ],
      );
    }
    // Modern: the same settings in cards
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        style.section(children: originalPart),
        style.section(children: rebuildPart),
      ],
    );
  }
}
