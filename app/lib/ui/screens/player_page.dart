import 'package:material_ui/material_ui.dart';

import 'edit_screens.dart';
import '../../league/archive.dart';
import '../../league/awards.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import '../widgets.dart';
import 'dashboard_tabs.dart' show openGame, openSchool, scoreLine;
import 'page_sections.dart' show emptyNote;

/// PlayerPagev2: Overview, Ratings, Statistics, Schedule (game log) and History.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key, required this.player, required this.school});
  final Player player;
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final isUser = school.id == context.app.league?.userSchool.id;
    Widget headerStat(String label, String value) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: style.plain(color: style.greyText, size: 17)),
        Text(value, style: style.bold(size: 34)),
      ],
    );
    const tabBarHeight = 72.0, headerHeight = 170.0;
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: style.backColor,
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverAppBar(
              pinned: true,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: style.greyText,
              backgroundColor: style.frontColor,
              centerTitle: true,
              toolbarHeight: 64,
              expandedHeight: 64 + headerHeight + tabBarHeight,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(12))),
              title: Text(player.name, style: style.plain(color: style.textColor, size: 22)),
              actions: [
                // only the user's own players can be edited
                if (isUser)
                  IconButton(
                    tooltip: 'Edit Player',
                    icon: const Icon(Icons.edit),
                    onPressed: () async {
                      await editPlayer(context, player);
                      if (context.mounted) (context as Element).markNeedsBuild();
                    },
                  ),
              ],
              // Grade · the player's face · Position; collapses on scroll, the tabs stay pinned
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.pin,
                background: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 64, bottom: tabBarHeight),
                    child: Row(
                      children: [
                        Expanded(child: Center(child: headerStat('Grade', player.grade))),
                        PlayerAvatar(
                          appearance: player.appearance,
                          jersey: player.jersey,
                          school: school,
                          scale: 3.3,
                          background: style.dark ? Colors.white10 : Colors.black12,
                        ),
                        Expanded(child: Center(child: headerStat('Position', player.position))),
                      ],
                    ),
                  ),
                ),
              ),
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: style.textColor,
                unselectedLabelColor: style.greyText,
                indicatorColor: schoolColorSensitive(school, dark: style.dark),
                indicatorSize: TabBarIndicatorSize.tab,
                labelStyle: style.plain(size: 15),
                unselectedLabelStyle: style.plain(size: 15),
                tabs: const [
                  Tab(icon: Icon(Icons.list), text: 'Overview'),
                  Tab(icon: Icon(Icons.toggle_on), text: 'Ratings'),
                  Tab(icon: Icon(Icons.bar_chart), text: 'Statistics'),
                  Tab(icon: Icon(Icons.calendar_month), text: 'Games'),
                  Tab(icon: Icon(Icons.history), text: 'History'),
                ],
              ),
            ),
          ],
          body: TabBarView(
            children: [
              _Overview(p: player, school: school),
              _Ratings(p: player, school: school),
              _Statistics(p: player),
              _GameLog(p: player),
              _History(p: player),
            ],
          ),
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.p, required this.school});
  final Player p;
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final accent = schoolColorSensitive(school, dark: style.dark);
    final archetype = league.data.positionArchetypes[p.positionid]!.keys.elementAt(p.archetype);
    final awards = league.awardLabels(p.awards);
    // Projected Draft Position: rank by draftRating among this year's draft-eligible players
    final all = [for (final r in league.rosters.values) ...r];
    final byPro = [...all]..sort((a, b) => b.pro.compareTo(a.pro));
    final proRank = byPro.indexOf(p) + 1;
    final projected = proRank <= 60 ? '${proRank <= 30 ? 1 : 2}-${proRank <= 30 ? proRank : proRank - 30}' : 'N/A';
    // label left, value right (as on the coach page)
    Widget row(String t, String v) => ListTile(
      dense: true,
      title: Text(t, style: style.plain(color: style.textColor, size: 15)),
      trailing: Text(v, style: style.bold(size: 16)),
    );
    // career games against four full seasons (the player's xp is never advanced)
    final experience = (p.carg / (4 * 32)).clamp(0.0, 1.0);
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        style.section(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: SchoolAvatar(school, size: 50),
              title: SchoolName(
                school,
                size: 20,
                color: style.textColor,
                prefix: school.nationalRanking <= 25 ? '(${school.nationalRanking}) ' : null,
              ),
              subtitle: Text(school.mascot, style: style.plain(size: 15)),
              trailing: Text(school.record, style: style.plain(size: 16)),
              onTap: () => openSchool(context, school),
            ),
          ],
        ),
        style.section(
          title: 'Information',
          children: [
            row('Hometown', '${p.hometown}, ${p.homestate}'),
            row('Grade', p.grade),
            row('Position', p.position),
            row('Archetype', archetype),
            ListTile(
              dense: true,
              title: Text('Experience', style: style.plain(color: style.textColor, size: 15)),
              trailing: SizedBox(
                width: 56,
                child: LinearProgressIndicator(
                  value: experience,
                  minHeight: 6,
                  color: accent,
                  backgroundColor: style.dark ? Colors.black45 : Colors.black12,
                ),
              ),
            ),
          ],
        ),
        style.section(title: 'Measurements', children: [row('Height', heightDisplay(p)), row('Weight', p.weight)]),
        style.section(
          title: 'Ratings',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  RatingDonut(label: 'OVR', value: p.overall, color: accent),
                  RatingDonut(label: 'OFF', value: p.offense, color: accent),
                  RatingDonut(label: 'DEF', value: p.defense, color: accent),
                ],
              ),
            ),
          ],
        ),
        style.section(
          title: 'Recruiting Profile',
          children: [
            row('National Rank', p.natrank > 0 ? '${p.natrank}' : 'N/A'),
            row('Position Rank', p.posrank > 0 ? '${p.posrank}' : 'N/A'),
          ],
        ),
        style.section(title: 'Draft', children: [row('Projected Draft Position', projected)]),
        style.section(
          title: 'Awards',
          children: awards.isEmpty
              ? [emptyNote(context, 'No Awards')]
              : [
                  for (final a in awards.reversed)
                    ListTile(
                      dense: true,
                      title: Text(a, style: style.plain(color: style.textColor, size: 15)),
                    ),
                ],
        ),
      ],
    );
  }
}

class _Ratings extends StatelessWidget {
  const _Ratings({required this.p, required this.school});
  final Player p;
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final accent = schoolColorSensitive(school, dark: style.dark);
    Widget bar(String label, int v) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(label, style: style.plain(size: 14))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(0),
              child: LinearProgressIndicator(
                value: ((v - 40) / 59).clamp(0, 1).toDouble(),
                minHeight: 4,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.18),
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text('$v', textAlign: TextAlign.right, style: style.bold(size: 14)),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        style.section(
          title: 'Attributes',
          children: [
            bar('Shooting', p.sho),
            bar('Inside Shooting', p.ins),
            bar('Mid-Range Shooting', p.mid),
            bar('Outside Shooting', p.tpt),
            bar('Handling', p.drb),
            bar('Passing', p.pas),
            bar('Rebounding', p.reb),
            bar('Perimeter Defense', p.ped),
            bar('Interior Defense', p.ind),
            bar('Stealing', p.stl),
            bar('Blocking', p.blk),
            const SizedBox(height: 8),
          ],
        ),
      ],
    );
  }
}

/// Season / career averages and totals.
class _Statistics extends StatelessWidget {
  const _Statistics({required this.p});
  final Player p;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    if (p.ssng == 0 && p.carg == 0) return emptyNote(context, 'No Stats Recorded');
    String pct(int m, int a) => a == 0 ? '-' : '${(100 * m / a).toStringAsFixed(1)}%';
    List<Widget> averages(
      int g,
      int m,
      int pts,
      int r,
      int a,
      int s,
      int b,
      int t,
      int fgm,
      int fga,
      int tpm,
      int tpa,
      int ftm,
      int fta,
    ) => [
      style.statRow('Games', '$g'),
      style.statRow('MPG', perGame(m, g)),
      style.statRow('PPG', perGame(pts, g)),
      style.statRow('RPG', perGame(r, g)),
      style.statRow('APG', perGame(a, g)),
      style.statRow('SPG', perGame(s, g)),
      style.statRow('BPG', perGame(b, g)),
      style.statRow('TOPG', perGame(t, g)),
      style.statRow('FG%', pct(fgm, fga)),
      style.statRow('3P%', pct(tpm, tpa)),
      style.statRow('FT%', pct(ftm, fta)),
    ];
    List<Widget> totals(int pts, int r, int a, int s, int b, int t, int fgm, int fga, int ftm, int fta) => [
      style.statRow('Points', '$pts'),
      style.statRow('Rebounds', '$r'),
      style.statRow('Assists', '$a'),
      style.statRow('Steals', '$s'),
      style.statRow('Blocks', '$b'),
      style.statRow('Turnovers', '$t'),
      style.statRow('FGM / FGA', '$fgm / $fga'),
      style.statRow('FTM / FTA', '$ftm / $fta'),
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        style.section(
          title: 'Season Averages',
          children: averages(
            p.ssng,
            p.ssnm,
            p.ssnp,
            p.ssnr,
            p.ssna,
            p.ssns,
            p.ssnb,
            p.ssnt,
            p.ssnfgm,
            p.ssnfga,
            p.ssntpm,
            p.ssntpa,
            p.ssnftm,
            p.ssnfta,
          ),
        ),
        style.section(
          title: 'Season Totals',
          children: totals(p.ssnp, p.ssnr, p.ssna, p.ssns, p.ssnb, p.ssnt, p.ssnfgm, p.ssnfga, p.ssnftm, p.ssnfta),
        ),
        style.section(
          title: 'Career Averages',
          children: averages(
            p.carg,
            p.carm,
            p.carp,
            p.carr,
            p.cara,
            p.cars,
            p.carb,
            p.cart,
            p.carfgm,
            p.carfga,
            p.cartpm,
            p.cartpa,
            p.carftm,
            p.carfta,
          ),
        ),
        style.section(
          title: 'Career Totals',
          children: totals(p.carp, p.carr, p.cara, p.cars, p.carb, p.cart, p.carfgm, p.carfga, p.carftm, p.carfta),
        ),
      ],
    );
  }
}

/// _buildSchedule: this season's games with the player's line (P / R / A / S / B / TO).
class _GameLog extends StatelessWidget {
  const _GameLog({required this.p});
  final Player p;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final games = league.games.where((g) => g.season == league.userSeason && g.result.playerBox[p.id] != null).toList()
      ..sort((a, b) => a.week.compareTo(b.week));
    if (games.isEmpty) return emptyNote(context, 'No Stats Recorded');
    return ListView(
      children: [
        style.section(
          children: [
            for (final g in games)
              Builder(
                builder: (context) {
                  final box = g.result.playerBox[p.id]!;
                  final home = g.home.id == p.schoolid;
                  final opp = home ? g.away : g.home;
                  final won = g.wonBy(p.schoolid);
                  int v(String k) => (box[k] ?? 0).toInt();
                  return ListTile(
                    dense: true,
                    leading: SchoolAvatar(opp, size: 34),
                    title: Text('${home ? 'vs' : '@'} ${opp.school}', style: style.bold(size: 15)),
                    subtitle: Text(
                      'P: ${v('points')}  R: ${v('rebounds')}  A: ${v('assists')}  S: ${v('steals')}  B: ${v('blocks')}  '
                      'TO: ${v('turnovers')}',
                      style: style.plain(size: 13),
                    ),
                    trailing: Text(
                      '${won ? 'W' : 'L'} ${scoreLine(g, p.schoolid)}',
                      style: style.bold(size: 14, color: won ? Colors.green : Colors.red),
                    ),
                    onTap: () => openGame(context, g),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// _buildPlayerHistory: one row per past season.
class _History extends StatelessWidget {
  const _History({required this.p});
  final Player p;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final rows = league.historyRows(p.id)..sort((a, b) => b.season.compareTo(a.season));
    if (rows.isEmpty) return emptyNote(context, 'No History Recorded');
    return ListView(
      children: [
        style.section(
          title: 'History',
          children: [
            for (final h in rows)
              ListTile(
                dense: true,
                leading: Text('${h.season + 2018}', style: style.bold(size: 15)),
                title: Text('${h.grade} · ${league.schoolById[h.school]?.school ?? ''}', style: style.bold(size: 15)),
                subtitle: Text(
                  '${h['g']} G · ${h.perGame('p').toStringAsFixed(1)} PPG · ${h.perGame('r').toStringAsFixed(1)} RPG · '
                  '${h.perGame('a').toStringAsFixed(1)} APG',
                  style: style.plain(size: 13),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
