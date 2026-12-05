import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../league/legacy.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../app_state.dart';
import 'dashboard_tabs.dart' show openPlayer, openSchool;
import 'page_sections.dart';

/// History (HistoryState): Champions, POTY, Hall of Fame (by position), GOAT List and Records.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text('History', style: style.plain(color: style.textColor, size: 22)),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            labelStyle: style.bold(size: 15),
            unselectedLabelStyle: style.plain(size: 15),
            tabs: const [
              Tab(text: 'Champions'),
              Tab(text: 'POTY'),
              Tab(text: 'Hall of Fame'),
              Tab(text: 'GOAT List'),
              Tab(text: 'Records'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Champions(), _Poty(), _HallOfFame(), _GoatList(), _Records()]),
      ),
    );
  }
}

Widget _empty(BuildContext context, String text) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: context.style.plain(color: context.style.greyText),
    ),
  ),
);

/// _buildLeagueHistory: each season's national champion, its coach and record.
class _Champions extends StatelessWidget {
  const _Champions();

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final seasons = [...league.leagueHistory]..sort((a, b) => b.season.compareTo(a.season));
    if (seasons.isEmpty) return _empty(context, 'No Champions Crowned');
    final coaches = {for (final c in league.coaches) c.id: c};
    return ListView(
      children: [
        style.section(
          children: [
            for (final h in seasons)
              Builder(
                builder: (context) {
                  final s = league.schoolById[h.champion]!;
                  final row = league.schoolHistory
                      .where((r) => r.season == h.season && r.school == h.champion)
                      .firstOrNull;
                  final coach = row == null ? null : coaches[row.coach];
                  return ListTile(
                    leading: Text('${h.season + 2018}', style: style.bold(size: 17)),
                    title: Text(s.school, style: style.bold(size: 17)),
                    subtitle: Text(coach?.name ?? '', style: style.plain(size: 13)),
                    trailing: Text(row == null ? '' : '${row.wins}-${row.losses}', style: style.plain(size: 15)),
                    onTap: () => openSchool(context, s),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// _buildYaismith: the National Player of the Year by season.
class _Poty extends StatelessWidget {
  const _Poty();

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final national = league.seasonAwards.where((a) => a.conference == null).toList()
      ..sort((a, b) => b.season.compareTo(a.season));
    if (national.isEmpty) return _empty(context, 'No Players of the Year Named');
    final players = _allPlayers(league);
    return ListView(
      children: [
        style.section(
          children: [
            for (final a in national)
              Builder(
                builder: (context) {
                  final p = players[a.poy];
                  final hof = league.hallOfFame[a.poy];
                  final school = league.schoolById[p?.schoolid ?? hof?.schoolid ?? -1];
                  return ListTile(
                    leading: Text('${a.season + 2018}', style: style.bold(size: 17)),
                    title: Text(p?.name ?? hof?.name ?? '', style: style.bold(size: 17)),
                    subtitle: Text(
                      '${p?.position ?? hof?.position ?? ''} · ${school?.school ?? ''}',
                      style: style.plain(size: 13),
                    ),
                    onTap: p == null ? null : () => openPlayer(context, p),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

Map<int, Player> _allPlayers(League league) => {
  ...league.formerPlayers,
  for (final r in league.rosters.values)
    for (final p in r) p.id: p,
};

const _positions = ['All', 'PG', 'SG', 'SF', 'PF', 'C'];

/// _buildHallOfFame: inductees by position, newest first.
class _HallOfFame extends StatefulWidget {
  const _HallOfFame();

  @override
  State<_HallOfFame> createState() => _HallOfFameState();
}

class _HallOfFameState extends State<_HallOfFame> {
  String _position = 'All';

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    final list = league.hallOfFame.values.where((h) => _position == 'All' || h.position == _position).toList()
      ..sort(
        (a, b) => b.lastSeason != a.lastSeason
            ? b.lastSeason.compareTo(a.lastSeason)
            : b.nationalLegacy.compareTo(a.nationalLegacy),
      );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final p in _positions) ButtonSegment(value: p, label: Text(p))],
            selected: {_position},
            onSelectionChanged: (s) => setState(() => _position = s.first),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? _empty(context, 'No Hall of Famers Inducted')
              : ListView(
                  children: [
                    context.style.section(children: [for (final h in list) HallOfFameRow(h)]),
                  ],
                ),
        ),
      ],
    );
  }
}

/// _buildGOATList: every Hall of Famer by national legacy.
class _GoatList extends StatelessWidget {
  const _GoatList();

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    final list = league.hallOfFame.values.toList()..sort((a, b) => b.nationalLegacy.compareTo(a.nationalLegacy));
    if (list.isEmpty) return _empty(context, 'No Hall of Famers Inducted');
    return ListView(
      children: [
        context.style.section(children: [for (var i = 0; i < list.length; i++) HallOfFameRow(list[i], rank: i + 1)]),
      ],
    );
  }
}

/// _buildNationalRecords: Game / Season / Career player records, Program Records and Program
/// Achievements across the nation.
class _Records extends StatefulWidget {
  const _Records();

  @override
  State<_Records> createState() => _RecordsState();
}

class _RecordsState extends State<_Records> {
  String _scope = 'g';

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    if (league.schoolRecords.isEmpty) return _empty(context, 'No Records Recorded');

    Widget record(String stat) {
      final top = league.nationalRecords('$_scope$stat', limit: 1).firstOrNull;
      if (top == null) return const SizedBox.shrink();
      final (school, r) = top;
      return ListTile(
        dense: true,
        title: Text(Legacy.recordNames[stat]!, style: style.bold(size: 16)),
        subtitle: Text(
          '${r.name} · ${league.schoolById[school]!.school}${_scope == 'c' ? '' : ' · ${r.season + 2018}'}',
          style: style.plain(size: 13),
        ),
        trailing: Text('${r.value}', style: style.bold(size: 18)),
      );
    }

    Widget program(String title, int Function(School s) value, {String Function(int)? format}) {
      final list = [...league.schools]..sort((a, b) => value(b).compareTo(value(a)));
      final s = list.first;
      return ListTile(
        dense: true,
        title: Text(title, style: style.bold(size: 16)),
        subtitle: Text(s.school, style: style.plain(size: 13)),
        trailing: Text(format?.call(value(s)) ?? '${value(s)}', style: style.bold(size: 18)),
        onTap: () => openSchool(context, s),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'g', label: Text('Game')),
              ButtonSegment(value: 's', label: Text('Season')),
              ButtonSegment(value: 'c', label: Text('Career')),
            ],
            selected: {_scope},
            onSelectionChanged: (s) => setState(() => _scope = s.first),
          ),
        ),
        style.section(title: 'Player Records', children: [for (final k in Legacy.recordStats) record(k)]),
        style.section(
          title: 'Program Records',
          children: [
            program('Wins', (s) => s.progw),
            program('Losses', (s) => s.progl),
            program(
              'Win Percentage',
              (s) => s.progw + s.progl == 0 ? 0 : (s.progw * 1000 ~/ (s.progw + s.progl)),
              format: (v) => (v / 1000).toStringAsFixed(3),
            ),
          ],
        ),
        style.section(
          title: 'Program Achievements',
          children: [
            program('National Titles', (s) => s.nationalTitles),
            program('Final Fours', (s) => s.finalFours),
            program('Conference Titles', (s) => s.conferenceTitles),
            program('Tournament Appearances', (s) => s.tournamentAppearances),
          ],
        ),
      ],
    );
  }
}
