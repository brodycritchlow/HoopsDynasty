import 'package:material_ui/material_ui.dart';

import '../../model/player.dart';
import '../app_state.dart';
import '../style.dart';
import '../widgets.dart';
import 'player_page.dart';

export 'player_page.dart' show PlayerScreen;

class RosterScreen extends StatelessWidget {
  const RosterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchool;
    final roster = [...league.rosters[me.id]!];
    List<Player> depth(int lineup) =>
        roster.where((p) => p.lineup == lineup).toList()..sort((a, b) => a.role.compareTo(b.role));
    Widget tile(Player p) => ListTile(
      dense: style.mode == UiMode.original,
      leading: JerseyAvatar(p, me),
      title: Text(p.name, style: style.bold(size: 16)),
      subtitle: Text(
        '${p.position} · ${p.grade} · ${heightDisplay(p)}${p.onScholarship == 0 ? ' · Walk-on' : ''}',
        style: style.plain(size: 13),
      ),
      trailing: Text('${p.overall}', style: style.bold(size: 20)),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlayerScreen(player: p, school: me),
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        style.section(title: 'Starters', children: depth(1).map(tile).toList()),
        style.section(title: 'Bench', children: depth(2).map(tile).toList()),
        style.section(title: 'Reserves', children: depth(3).map(tile).toList()),
      ],
    );
  }
}
