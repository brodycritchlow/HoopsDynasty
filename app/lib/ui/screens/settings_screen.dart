import 'package:material_ui/material_ui.dart';

import 'bug_report_screen.dart';

import '../../news/news_ai.dart';
import '../../util/app_log.dart';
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
        title: Text('Submit a Bug Report', style: style.bold(size: 19)),
        subtitle: Text('Tell us what went wrong', style: style.plain(size: 16)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openBugReport(context),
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
        child: Center(child: Text('Version ${appVersion.split('+').first}', style: style.plain(size: 13))),
      ),
    ];

    return ListView(
      children: [
        ...originalPart,
        const SizedBox(height: 12),
        Divider(indent: 12, endIndent: 12, color: style.greyText.withValues(alpha: 0.5)),
        ...rebuildPart,
      ],
    );
  }
}
