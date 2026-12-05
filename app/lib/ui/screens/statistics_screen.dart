import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openPlayer, openSchool;

/// Statistics (StatisticsState): PPG / APG / RPG / SPG / BPG leaders, players (top 50) or schools,
/// switched with the Type button. Before any games (week 1) players are ordered by the matching
/// rating (sho / pas / reb / stl / blk) and schools by their roster's average.
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

const _tabs = ['PPG', 'APG', 'RPG', 'SPG', 'BPG'];
const _boxKeys = ['points', 'assists', 'rebounds', 'steals', 'blocks'];

int _seasonStat(Player p, int i) => switch (i) {
  0 => p.ssnp,
  1 => p.ssna,
  2 => p.ssnr,
  3 => p.ssns,
  _ => p.ssnb,
};

int _rating(Player p, int i) => switch (i) {
  0 => p.sho,
  1 => p.pas,
  2 => p.reb,
  3 => p.stl,
  _ => p.blk,
};

/// Players' per-game value (games below 1 count as 2, as the sort closures do).
double playerPerGame(Player p, int i) => _seasonStat(p, i) / (p.ssng > 1 ? p.ssng : (p.ssng < 1 ? 2 : p.ssng));

/// getSchoolStats: the school's per-game team totals this season.
Map<String, double> schoolPerGame(League league, School s) {
  final games = league.seasonGames(s.id);
  final out = {for (final k in _boxKeys) k: 0.0};
  if (games.isEmpty) return out;
  for (final g in games) {
    final box = g.home.id == s.id ? g.result.homeBox : g.result.awayBox;
    for (final k in _boxKeys) {
      out[k] = out[k]! + (box[k] ?? 0);
    }
  }
  return out.map((k, v) => MapEntry(k, v / games.length));
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  bool _schools = false;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text('Statistics', style: style.plain(color: style.textColor, size: 22)),
          actions: [
            IconButton(
              tooltip: 'Type',
              icon: Icon(_schools ? Icons.school : Icons.person),
              onPressed: () => setState(() => _schools = !_schools),
            ),
          ],
          bottom: TabBar(
            labelStyle: style.bold(size: 15),
            unselectedLabelStyle: style.plain(size: 15),
            tabs: [for (final t in _tabs) Tab(text: t)],
          ),
        ),
        body: TabBarView(
          children: [for (var i = 0; i < _tabs.length; i++) _schools ? _schoolList(league, i) : _playerList(league, i)],
        ),
      ),
    );
  }

  Widget _playerList(League league, int i) {
    final style = context.style;
    final preseason = league.userWeek == 1;
    final players = [for (final r in league.rosters.values) ...r]
      ..sort(
        (a, b) =>
            preseason ? _rating(b, i).compareTo(_rating(a, i)) : playerPerGame(b, i).compareTo(playerPerGame(a, i)),
      );
    final top = players.take(50).toList();
    return ListView.builder(
      itemCount: top.length,
      itemBuilder: (context, n) {
        final p = top[n];
        final s = league.schoolById[p.schoolid]!;
        final mine = s.id == league.userSchoolId;
        final value = p.ssng > 0 ? ((_seasonStat(p, i) / p.ssng) * 10).round() / 10 : 0.0;
        return Material(
          color: mine ? schoolPrimary(league.userSchool) : style.frontColor,
          child: ListTile(
            leading: PlayerAvatar(appearance: p.appearance, jersey: p.jersey, school: s),
            title: Text(p.name, style: style.bold(size: 16, color: mine ? Colors.white : null)),
            subtitle: Text(
              '${p.position} · ${s.school}',
              style: style.plain(size: 13, color: mine ? Colors.white : null),
            ),
            trailing: Text(
              '${value.toStringAsFixed(1)} (${n + 1})',
              style: style.plain(size: 15, color: mine ? Colors.white : style.textColor),
            ),
            onTap: () => openPlayer(context, p),
          ),
        );
      },
    );
  }

  Widget _schoolList(League league, int i) {
    final style = context.style;
    final preseason = league.userWeek == 1;
    double rosterAverage(School s) {
      final r = league.rosters[s.id]!;
      return r.isEmpty ? 0 : r.fold<int>(0, (a, p) => a + _rating(p, i)) / r.length;
    }

    final stats = {for (final s in league.schools) s.id: schoolPerGame(league, s)};
    final schools = [...league.schools]
      ..sort(
        (a, b) => preseason
            ? rosterAverage(b).compareTo(rosterAverage(a))
            : stats[b.id]![_boxKeys[i]]!.compareTo(stats[a.id]![_boxKeys[i]]!),
      );
    return ListView.builder(
      itemCount: schools.length,
      itemBuilder: (context, n) {
        final s = schools[n];
        final mine = s.id == league.userSchoolId;
        final fg = mine ? Colors.white : null;
        return Material(
          color: mine ? schoolPrimary(league.userSchool) : style.frontColor,
          child: ListTile(
            leading: SchoolAvatar(s, white: mine),
            title: Row(
              children: [
                if (s.nationalRanking < 26) ...[
                  Text('${s.nationalRanking}', style: style.plain(size: 13, color: fg ?? style.greyText)),
                  const SizedBox(width: 3),
                ],
                Flexible(
                  child: Text(s.school, style: style.bold(size: 16, color: fg)),
                ),
              ],
            ),
            subtitle: Text(s.mascot, style: style.plain(size: 13, color: fg)),
            trailing: Text(
              '${stats[s.id]![_boxKeys[i]]!.toStringAsFixed(1)} (${n + 1})',
              style: style.plain(size: 15, color: fg ?? style.textColor),
            ),
            onTap: () => openSchool(context, s),
          ),
        );
      },
    );
  }
}
