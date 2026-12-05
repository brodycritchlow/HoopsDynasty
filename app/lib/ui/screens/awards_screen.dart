import 'package:material_ui/material_ui.dart';

import '../../league/awards.dart';
import '../../league/league.dart';
import '../../model/player.dart';
import '../app_state.dart';
import '../style.dart';
import 'coach_page.dart';
import 'dashboard_tabs.dart' show openPlayer;
import 'page_sections.dart' show emptyNote;

/// Awards (AwardsState): tabs National, Freshman and one per conference. National / conference cards:
/// Coach, Player, Offensive, Defensive and Freshman of the Year, then the All-… First Team (pg1 … c1)
/// and Second Team (pg2 … c2). Freshman: Freshman of the Year and the All-Freshman team.
class AwardsScreen extends StatefulWidget {
  const AwardsScreen({super.key});

  @override
  State<AwardsScreen> createState() => _AwardsScreenState();
}

class _AwardsScreenState extends State<AwardsScreen> {
  int? _season;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final seasons = {for (final a in league.seasonAwards) a.season}.toList()..sort((a, b) => b.compareTo(a));
    final season = _season ?? (seasons.isEmpty ? null : seasons.first);
    final conferences = league.conferences;
    SeasonAwards? awardsFor(int? conference) =>
        league.seasonAwards.where((a) => a.season == season && a.conference == conference).firstOrNull;

    return DefaultTabController(
      length: conferences.length + 2,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text('Awards', style: style.plain(color: style.textColor, size: 22)),
          actions: [
            if (seasons.length > 1)
              PopupMenuButton<int>(
                tooltip: 'Season',
                icon: const Icon(Icons.calendar_today),
                onSelected: (s) => setState(() => _season = s),
                itemBuilder: (_) => [for (final s in seasons) PopupMenuItem(value: s, child: Text('${s + 2018}'))],
              ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: style.bold(size: 15),
            unselectedLabelStyle: style.plain(size: 15),
            tabs: [
              const Tab(text: 'National'),
              const Tab(text: 'Freshman'),
              for (final c in conferences) Tab(text: c.name),
            ],
          ),
        ),
        body: season == null
            ? emptyNote(context, 'Awards are announced after the conference tournaments.')
            : TabBarView(
                children: [
                  _Cards(awards: awardsFor(null), title: 'National'),
                  _Freshman(awards: awardsFor(null)),
                  for (final c in conferences) _Cards(awards: awardsFor(c.id), title: c.name),
                ],
              ),
      ),
    );
  }
}

Map<int, Player> _players(League league) => {
  ...league.formerPlayers,
  for (final r in league.rosters.values)
    for (final p in r) p.id: p,
};

Widget _playerRow(BuildContext context, String label, int? id) {
  final style = context.style;
  final league = context.app.league!;
  final p = id == null ? null : _players(league)[id];
  if (p == null) return const SizedBox.shrink();
  final school = league.schoolById[p.schoolid];
  return ListTile(
    dense: true,
    leading: school == null ? null : PlayerAvatar(appearance: p.appearance, jersey: p.jersey, school: school),
    title: Text(p.name, style: style.bold(size: 16)),
    subtitle: Text('$label · ${p.position} · ${school?.school ?? ''}', style: style.plain(size: 13)),
    trailing: Text('${p.overall}', style: style.bold(size: 16)),
    onTap: () => openPlayer(context, p),
  );
}

/// _buildAwardsCards.
class _Cards extends StatelessWidget {
  const _Cards({required this.awards, required this.title});
  final SeasonAwards? awards;
  final String title;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final a = awards;
    if (a == null) return emptyNote(context, 'No Awards');
    final coach = league.coaches.where((c) => c.id == a.coy).firstOrNull;
    Widget team(String name, int slot) => style.section(
      title: name,
      children: [
        for (var i = slot; i < a.team.length; i += 2)
          _playerRow(context, Awards.slotName(i).substring(0, Awards.slotName(i).length - 1), a.team[i]),
      ],
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        style.section(
          title: '$title Awards',
          children: [
            if (coach != null)
              ListTile(
                dense: true,
                leading: CoachAvatar(coach.appearance, radius: 20, age: coach.age),
                title: Text(coach.name, style: style.bold(size: 16)),
                subtitle: Text(
                  'Coach of the Year · ${coach.schoolid >= 0 ? league.schoolById[coach.schoolid]!.school : ''}',
                  style: style.plain(size: 13),
                ),
                onTap: () => openCoach(context, coach),
              ),
            _playerRow(context, 'Player of the Year', a.poy),
            _playerRow(context, 'Offensive Player of the Year', a.opoy),
            _playerRow(context, 'Defensive Player of the Year', a.dpoy),
            _playerRow(context, 'Freshman of the Year', a.foy),
          ],
        ),
        team('All-$title First Team', 0),
        team('All-$title Second Team', 1),
      ],
    );
  }
}

class _Freshman extends StatelessWidget {
  const _Freshman({required this.awards});
  final SeasonAwards? awards;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final a = awards;
    if (a == null) return emptyNote(context, 'No Awards');
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        style.section(title: 'Freshman Awards', children: [_playerRow(context, 'Freshman of the Year', a.foy)]),
        style.section(
          title: 'All-Freshman Team',
          children: [for (final id in a.freshmanTeam) _playerRow(context, 'All-Freshman', id)],
        ),
      ],
    );
  }
}
