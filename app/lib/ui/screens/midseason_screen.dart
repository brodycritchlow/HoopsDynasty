import 'package:material_ui/material_ui.dart';

import '../../league/midseason.dart';
import '../app_state.dart';
import '../style.dart';
import 'conference_tournament_screen.dart' show EventBracketScreen;
import 'shell.dart' show plainAppBar;

/// The event's bracket (EventBracketScreen, shared with the conference and national brackets).
void openEventBracket(BuildContext context, MidseasonEvent e) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => EventBracketScreen(event: e)));

/// Mid-Season Tournaments (not in the original): every event of the season by tier, with its champion
/// once decided; tap one for its bracket.
class MidseasonEventsScreen extends StatelessWidget {
  const MidseasonEventsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchoolId;
    Widget row(MidseasonEvent e) {
      final placing = league.eventPlacing(e);
      final champ = placing == null ? null : league.schoolById[placing.first]!;
      final mine = e.field.contains(me);
      final top = league.schoolById[e.field.first]!;
      return ListTile(
        leading: SchoolAvatar(champ ?? top, size: 40),
        title: Text(e.name, style: style.bold(size: 17)),
        subtitle: Text(
          champ != null ? 'Champion: ${champ.school}' : 'Top seed: ${top.school} · Weeks 5-7',
          style: style.plain(size: 14),
        ),
        trailing: mine ? Icon(Icons.star, color: schoolColorSensitive(league.userSchool, dark: style.dark)) : null,
        onTap: () => openEventBracket(context, e),
      );
    }

    return Scaffold(
      backgroundColor: style.backColor,
      appBar: plainAppBar(context, 'Mid-Season Tournaments'),
      body: league.events.isEmpty
          ? Center(
              child: Text('No tournaments this season', style: style.plain(color: style.greyText, size: 18)),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                for (var tier = 1; tier <= MidseasonEvents.tierLabels.length; tier++)
                  if (league.events.any((e) => e.tier == tier))
                    style.section(
                      title: MidseasonEvents.tierLabels[tier - 1],
                      children: [
                        for (final e in league.events)
                          if (e.tier == tier) row(e),
                      ],
                    ),
              ],
            ),
    );
  }
}
