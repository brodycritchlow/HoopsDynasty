import 'package:material_ui/material_ui.dart';

import 'edit_screens.dart';
import '../../league/league.dart';
import '../../league/rankings.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import '../widgets.dart';
import 'coach_page.dart';
import 'conference_page.dart';
import 'dashboard_tabs.dart' show RosterTab, ScheduleTab, openPlayer;
import 'page_sections.dart';
import 'statistics_screen.dart' show schoolPerGame;

/// SchoolPagev2: Overview, Roster, Schedule, Statistics, History, Records, Hall of Fame, Draft.
class SchoolPage extends StatelessWidget {
  const SchoolPage({super.key, required this.school});
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final rows = league.schoolHistory.where((h) => h.school == school.id).toList();
    return DefaultTabController(
      length: 8,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: style.greyText,
          centerTitle: true,
          title: Text(school.school, style: style.plain(color: style.textColor, size: 22)),
          actions: [
            IconButton(
              tooltip: 'Edit School',
              icon: const Icon(Icons.edit),
              onPressed: () async {
                await Navigator.of(context)
                    .push(MaterialPageRoute<bool>(builder: (_) => EditSchoolScreen(school: school)));
                if (context.mounted) (context as Element).markNeedsBuild();
              },
            ),
          ],
          backgroundColor: style.frontColor,
          toolbarHeight: 64,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(12))),
          // SchoolPagev2 header: National · avatar · Conference, then the icon tabs
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(240),
            child: Column(
              children: [
                SizedBox(
                  height: 170,
                  child: Row(
                    children: [
                      Expanded(child: Center(child: _headerStat(style, 'National', '${school.nationalRanking}'))),
                      SchoolAvatar(school, size: 132),
                      Expanded(child: Center(child: _headerStat(style, 'Conference', '${school.conferenceRanking}'))),
                    ],
                  ),
                ),
                TabBar(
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
                    Tab(icon: Icon(Icons.people), text: 'Roster'),
                    Tab(icon: Icon(Icons.calendar_month), text: 'Schedule'),
                    Tab(icon: Icon(Icons.bar_chart), text: 'Statistics'),
                    Tab(icon: Icon(Icons.history), text: 'History'),
                    Tab(icon: Icon(Icons.emoji_events), text: 'Records'),
                    Tab(icon: Icon(Icons.star), text: 'Hall of Fame'),
                    Tab(icon: Icon(Icons.sports_basketball), text: 'Draft'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _Overview(school: school),
            RosterTab(school: school),
            ScheduleTab(school: school),
            _Statistics(school: school),
            ListView(children: [SeasonHistoryList(rows: rows)]),
            ListView(
              children: [
                ProgramSection(schools: [school]),
                RecordsSection(schools: [school]),
              ],
            ),
            ListView(
              children: [
                HallOfFameSection(
                  members: league.hallOfFame.values.where((h) => h.schoolid == school.id).toList(),
                  schoolLegacy: true,
                ),
              ],
            ),
            _Draft(school: school),
          ],
        ),
      ),
    );
  }
}

Widget _headerStat(AppStyle style, String label, String value) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(label, style: style.plain(color: style.greyText, size: 17)),
    Text(value, style: style.bold(size: 34)),
  ],
);

class _Overview extends StatelessWidget {
  const _Overview({required this.school});
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final s = school;
    final coach = league.coachBySchool[s.id];
    final idx = SeasonIndex(league);
    final games = idx.of(s);
    Widget row(String t, String v, {VoidCallback? onTap}) => ListTile(
      dense: true,
      title: Text(t, style: style.plain(color: style.textColor, size: 15)),
      trailing: Text(v, style: style.bold(size: 16)),
      onTap: onTap,
    );

    // Top 25 record (against schools ranked in the top 25 now) and the current streak
    var tw = 0, tl = 0;
    for (final g in games) {
      if (g.opponent.nationalRanking <= 25) g.win ? tw++ : tl++;
    }
    var streak = '';
    if (games.isNotEmpty) {
      final sorted = [...games]..sort((a, b) => a.week.compareTo(b.week));
      final last = sorted.last.win;
      var n = 0;
      for (final g in sorted.reversed) {
        if (g.win != last) break;
        n++;
      }
      streak = '${last ? 'W' : 'L'}$n';
    }
    final (cw, cl) = league.conferenceRecord(s);
    final prestige = [
      for (final h
          in league.schoolHistory.where((h) => h.school == s.id).toList()..sort((a, b) => a.season.compareTo(b.season)))
        h.prestigeAfter,
      if (league.schoolHistory.every((h) => h.school != s.id || h.season != league.userSeason)) s.prestige,
    ];
    final ranks = league.weeklyRanks[s.id] ?? const <int>[];
    final seed = league.schoolSeed(s);
    final mine = s.id == league.userSchoolId;

    Widget card(String? title, List<Widget> children) => Card(
      color: style.frontColor,
      elevation: style.mode == UiMode.original ? 6 : 0,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(title, style: style.plain(color: style.greyText, size: 20)),
              ),
            ...children,
          ],
        ),
      ),
    );
    Widget big(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(label, style: style.plain(color: style.greyText, size: 16)),
          Text(value, style: style.bold(size: 30)),
        ],
      ),
    );
    final rpi = league.rpi(s, idx);
    final (coachW, coachL) = coach == null ? (0, 0) : userRecordVersus(league, s.id, coachId: coach.id);
    final (schoolW, schoolL) = userRecordVersus(league, s.id);
    final userCoach = league.userCoach;
    final userW = userCoach.wins, userL = userCoach.losses;

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (coach != null)
          card(null, [
            ListTile(
              leading: Stack(
                clipBehavior: Clip.none,
                children: [
                  CoachAvatar(coach.appearance, radius: 26, age: coach.age),
                  if (coach.userCoach == 1)
                    const Positioned(
                      right: -8,
                      top: -6,
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: OriginalStyle.cdPrimary,
                        child: Icon(Icons.person, size: 14, color: Colors.white),
                      ),
                    ),
                ],
              ),
              title: Text(coach.name, style: style.bold(size: 18)),
              subtitle: Text('Head Coach', style: style.plain(size: 15)),
              trailing: Text('${coach.wins}-${coach.losses}', style: style.plain(color: style.greyText, size: 16)),
              onTap: () => openCoach(context, coach),
            ),
          ]),
        card('Information', [
          ListTile(
            title: Text('Conference', style: style.plain(color: style.greyText, size: 16)),
            trailing: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: OriginalStyle.cdPrimary),
              onPressed: () => openConference(context, s.conference),
              child: Text(s.conference, style: style.bold(size: 16, color: Colors.white)),
            ),
          ),
          ListTile(
            title: Text('Prestige', style: style.plain(color: style.greyText, size: 16)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (prestige.length > 1)
                  SizedBox(
                    width: 80,
                    child: MiniLineChart(values: prestige, height: 26, color: OriginalStyle.cdPrimary),
                  ),
                const SizedBox(width: 10),
                Text('${s.prestige}', style: style.bold(size: 17)),
              ],
            ),
          ),
          row('Record', '${s.ssnw}-${s.ssnl}'),
          row('Conference Record', '$cw-$cl'),
          row('Top 25 Record', '$tw-$tl'),
          row('Streak', streak.isEmpty ? 'N/A' : streak),
          row('Strength of Schedule', league.sos(s, idx).toStringAsFixed(3)),
          row('Strength of Victory', league.sov(s, idx).toStringAsFixed(3)),
          ListTile(
            title: Text('Rankings Power Index', style: style.plain(color: style.greyText, size: 16)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    value: rpi.clamp(0, 1).toDouble(),
                    strokeWidth: 2.5,
                    color: OriginalStyle.cdPrimary,
                    backgroundColor: OriginalStyle.cdSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(rpi.toStringAsFixed(3), style: style.bold(size: 17)),
              ],
            ),
          ),
        ]),
        card('Rankings', [
          row('National Ranking', '${s.nationalRanking}'),
          row('Conference Ranking', '${s.conferenceRanking}'),
          row(league.userWeek > conferenceChampionshipWeek ? 'Seed' : 'Projected Seed', seed == null ? 'N/A' : '$seed'),
          if (ranks.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: MiniLineChart(
                values: ranks,
                invert: true,
                height: 70,
                color: schoolColorSensitive(s, dark: style.dark),
              ),
            ),
        ]),
        card('Ratings', [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                RatingDonut(label: 'OVR', value: s.overall, color: OriginalStyle.cdPrimary),
                RatingDonut(label: 'OFF', value: s.offense, color: OriginalStyle.cdPrimary),
                RatingDonut(label: 'DEF', value: s.defense, color: OriginalStyle.cdPrimary),
              ],
            ),
          ),
        ]),
        card('Record', [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                big('Coach Record', '$coachW-$coachL'),
                big('School Record', '$schoolW-$schoolL'),
                big('User Record', mine ? '$userW-$userL' : '$schoolW-$schoolL'),
              ],
            ),
          ),
        ]),
      ],
    );
  }
}

/// _buildStatsPage: Season Stats (per game), Shooting Stats and Program Stats.
class _Statistics extends StatelessWidget {
  const _Statistics({required this.school});
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final roster = [...league.rosters[school.id]!]..sort((a, b) => b.ssnp.compareTo(a.ssnp));
    String pg(int v, Player p) => p.ssng == 0 ? '0.0' : (v / p.ssng).toStringAsFixed(1);
    String pct(int m, int a) => a == 0 ? '-' : '${(m * 100 / a).round()}%';
    final team = schoolPerGame(league, school);
    Widget header(List<String> cols) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          const Expanded(child: SizedBox()),
          for (final c in cols)
            SizedBox(
              width: 46,
              child: Text(
                c,
                textAlign: TextAlign.right,
                style: style.bold(size: 13, color: style.greyText),
              ),
            ),
        ],
      ),
    );
    Widget line(Player p, List<String> vals) => InkWell(
      onTap: () => openPlayer(context, p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${p.position} ${p.name}',
                overflow: TextOverflow.ellipsis,
                style: style.plain(color: style.textColor, size: 14),
              ),
            ),
            for (final v in vals)
              SizedBox(
                width: 46,
                child: Text(
                  v,
                  textAlign: TextAlign.right,
                  style: style.plain(color: style.textColor, size: 14),
                ),
              ),
          ],
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        style.section(
          title: 'Season Stats',
          children: [
            header(['PPG', 'RPG', 'APG', 'SPG', 'BPG']),
            for (final p in roster)
              line(p, [pg(p.ssnp, p), pg(p.ssnr, p), pg(p.ssna, p), pg(p.ssns, p), pg(p.ssnb, p)]),
          ],
        ),
        style.section(
          title: 'Shooting Stats',
          children: [
            header(['FG%', '3P%', 'FT%']),
            for (final p in roster)
              line(p, [pct(p.ssnfgm, p.ssnfga), pct(p.ssntpm, p.ssntpa), pct(p.ssnftm, p.ssnfta)]),
          ],
        ),
        style.section(
          title: 'Program Stats',
          children: [
            for (final (k, t) in [
              ('points', 'PPG'),
              ('rebounds', 'RPG'),
              ('assists', 'APG'),
              ('steals', 'SPG'),
              ('blocks', 'BPG'),
            ])
              ListTile(
                dense: true,
                title: Text(t, style: style.plain(color: style.textColor, size: 15)),
                trailing: Text(team[k]!.toStringAsFixed(1), style: style.bold(size: 16)),
              ),
          ],
        ),
      ],
    );
  }
}

/// _buildDraft: the school's drafted players, newest first.
class _Draft extends StatelessWidget {
  const _Draft({required this.school});
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final picks = [...league.draftHistory, ...league.draft].where((d) => d.school == school.id).toList()
      ..sort((a, b) => b.season != a.season ? b.season.compareTo(a.season) : a.pick.compareTo(b.pick));
    if (picks.isEmpty) return emptyNote(context, 'No Players Drafted');
    return ListView(
      children: [
        style.section(
          title: 'Drafted Players',
          children: [
            for (final d in picks)
              ListTile(
                dense: true,
                leading: Text('${d.season + 2018}', style: style.bold(size: 15)),
                title: Text('${d.position} ${d.name}', style: style.bold(size: 15)),
                subtitle: Text('${d.team} · Round ${d.round}, Pick ${d.pick}', style: style.plain(size: 13)),
              ),
          ],
        ),
      ],
    );
  }
}
