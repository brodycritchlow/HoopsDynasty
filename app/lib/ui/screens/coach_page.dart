import 'package:material_ui/material_ui.dart';

import '../../league/carousel.dart';
import '../../league/history.dart';
import '../../league/league.dart';
import '../../league/legacy.dart';
import '../../model/coach.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openSchool;
import 'page_sections.dart';

void openCoach(BuildContext context, Coach c) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoachPage(coach: c)));

/// CoachPagev2: a Career · avatar · School header over icon tabs; Overview (school, record against
/// the user, information, achievements, strategy, ratings, awards), History (seasons coached) and
/// Hall of Fame (players coached).
class CoachPage extends StatelessWidget {
  const CoachPage({super.key, required this.coach});
  final Coach coach;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final c = coach;
    final school = c.schoolid >= 0 ? league.schoolById[c.schoolid] : null;
    final isUser = c.id == league.userCoach.id;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: style.greyText,
          backgroundColor: style.frontColor,
          centerTitle: true,
          toolbarHeight: 64,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(12))),
          title: Text(c.name, style: style.plain(color: style.textColor, size: 22)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(240),
            child: Column(
              children: [
                SizedBox(
                  height: 170,
                  child: Row(
                    children: [
                      Expanded(child: Center(child: _headerStat(style, 'Career', '${c.careerExperience}'))),
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CoachAvatar(
                            c.appearance,
                            radius: 66,
                            age: c.age,
                            background: style.dark ? Colors.white10 : Colors.black12,
                          ),
                          if (isUser)
                            const Positioned(
                              right: -8,
                              top: -2,
                              child: CircleAvatar(
                                radius: 20,
                                backgroundColor: Colors.blue,
                                child: Icon(Icons.person, size: 24, color: Colors.white),
                              ),
                            ),
                        ],
                      ),
                      Expanded(child: Center(child: _headerStat(style, 'School', '${c.schoolExperience}'))),
                    ],
                  ),
                ),
                TabBar(
                  labelColor: style.textColor,
                  unselectedLabelColor: style.greyText,
                  indicatorColor: school == null
                      ? OriginalStyle.cdPrimary
                      : schoolColorSensitive(school, dark: style.dark),
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelStyle: style.plain(size: 15),
                  unselectedLabelStyle: style.plain(size: 15),
                  tabs: const [
                    Tab(icon: Icon(Icons.list), text: 'Overview'),
                    Tab(icon: Icon(Icons.history), text: 'History'),
                    Tab(icon: Icon(Icons.people), text: 'Hall of Fame'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _Overview(coach: c),
            _History(coach: c),
            _HallOfFame(coach: c),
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
  const _Overview({required this.coach});
  final Coach coach;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final c = coach;
    final school = c.schoolid >= 0 ? league.schoolById[c.schoolid] : null;
    final rows = coachSeasons(league, c);
    final (tw, tl) = tournamentRecord(rows);
    final isUser = c.id == league.userCoach.id;
    Widget row(String t, String v, {VoidCallback? onTap}) => ListTile(
      dense: true,
      title: Text(t, style: style.plain(color: style.textColor, size: 15)),
      trailing: Text(v, style: style.bold(size: 16)),
      onTap: onTap,
    );
    String pct(int w, int l) => w + l == 0 ? '.000' : (w / (w + l)).toStringAsFixed(3);

    // the school's prestige by season (the original's Prestige sparkline)
    final prestige = school == null
        ? const <int>[]
        : [
            for (final h
                in league.schoolHistory.where((h) => h.school == school.id).toList()
                  ..sort((a, b) => a.season.compareTo(b.season)))
              h.prestigeAfter,
            if (league.schoolHistory.every((h) => h.school != school.id || h.season != league.userSeason))
              school.prestige,
          ];

    // awards grouped by name, with the seasons won ("American Coach of the Year · 2103, 2105, 2108")
    final confNames = {for (final x in league.conferences) x.id: x.name};
    final awards = <String, List<int>>{};
    for (final a in league.seasonAwards.where((a) => a.coy == c.id)) {
      final name = a.conference == null ? 'National Coach of the Year' : '${confNames[a.conference]} Coach of the Year';
      (awards[name] ??= []).add(a.season + 2018);
    }
    final alma = league.schoolById[c.almaMater];

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (school != null)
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
                trailing: Text('${school.ssnw}-${school.ssnl}', style: style.plain(size: 16)),
                onTap: () => openSchool(context, school),
              ),
            ],
          ),
        if (!isUser && school != null)
          Builder(
            builder: (context) {
              // against this coach (the games he coached): the user's school, coach and every user coach
              final h = headToHead(league, school.id, vsCoach: c.id);
              final (cw, cl) = h.coach;
              final (pw, pl) = h.program;
              final (uw, ul) = h.user;
              return style.section(
                title: 'Record',
                children: cw + cl + pw + pl + uw + ul == 0
                    ? [emptyNote(context, 'No Matchups Recorded')]
                    : [row('Coach Record', '$cw-$cl'), row('School Record', '$pw-$pl'), row('User Record', '$uw-$ul')],
              );
            },
          ),
        style.section(
          title: 'Information',
          children: [
            row('Age', '${c.age}'),
            row('Career Experience', '${c.careerExperience}'),
            row('School Experience', '${c.schoolExperience}'),
            if (school != null)
              ListTile(
                dense: true,
                title: Text('Prestige', style: style.plain(color: style.textColor, size: 15)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (prestige.length > 1)
                      SizedBox(
                        width: 80,
                        child: MiniLineChart(values: prestige, height: 26, color: OriginalStyle.cdPrimary),
                      ),
                    const SizedBox(width: 10),
                    Text('${school.prestige}', style: style.bold(size: 16)),
                  ],
                ),
              ),
            if (alma != null) row('Alma Mater', alma.school, onTap: () => openSchool(context, alma)),
            if (isUser && !league.inOffseason)
              row('Job Security', league.jobSecurity().label, onTap: () => _showJobSecurity(context, league)),
            if (!isUser && c.hotseat) row('Hot Seat', 'Yes'),
          ],
        ),
        style.section(
          title: 'Achievements',
          children: [
            row('Record', '${c.wins}-${c.losses}'),
            row('Win Percentage', pct(c.wins, c.losses)),
            row('Tournament Record', '$tw-$tl'),
            row('Tournament Win Percentage', pct(tw, tl)),
            row('National Titles', '${c.nationalTitles}'),
            row('Finishing Fours', '${c.finalFours}'),
            row('Tournament Appearances', '${c.tournamentAppearances}'),
            row('Conference Titles', '${c.conferenceTitles}'),
          ],
        ),
        style.section(
          title: 'Strategy',
          children: [
            row('Offensive', league.data.offensiveSchemes[c.offensiveScheme] ?? ''),
            row('Defensive', league.data.defensiveSchemes[c.defensiveScheme] ?? ''),
          ],
        ),
        style.section(
          title: 'Rating',
          children: [
            row('Offense', '${c.off}'),
            row('Defense', '${c.def}'),
            row('Training', '${c.dev}'),
            row('Recruiting', '${c.rec}'),
          ],
        ),
        if (awards.isNotEmpty)
          style.section(
            title: 'Awards',
            children: [
              for (final MapEntry(key: name, value: years) in awards.entries)
                ListTile(
                  title: Text(name, style: style.bold(size: 17, color: style.textColor)),
                  subtitle: Text((years..sort()).join(', '), style: style.plain(size: 14)),
                ),
            ],
          ),
      ],
    );
  }
}

/// _buildCoachHistoryRow: school-coloured badge (✓ tournament, ✗ no bid, flag conference champions,
/// trophy national champions), "School (W-L)", the tournament result and the season.
class _History extends StatelessWidget {
  const _History({required this.coach});
  final Coach coach;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final rows = coachSeasons(league, coach)..sort((a, b) => b.season.compareTo(a.season));
    if (rows.isEmpty) return ListView(children: [emptyNote(context, 'No History Recorded')]);
    IconData icon(SchoolSeason h) => h.round == 7
        ? Icons.emoji_events
        : h.conferenceRound == 5
        ? Icons.flag
        : h.round > 0
        ? Icons.check_circle_outline
        : Icons.highlight_off;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final h in rows)
          Builder(
            builder: (context) {
              final s = league.schoolById[h.school];
              final result = [roundName(h.round), if (h.conferenceRound == 5) 'Conf. Champions'].join(' / ');
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: CircleAvatar(
                  radius: 25,
                  backgroundColor: s == null ? Colors.grey : schoolPrimary(s),
                  child: Icon(icon(h), size: 26, color: s == null ? Colors.white : contrastOn(schoolPrimary(s))),
                ),
                title: Text(
                  '${s?.school ?? ''} (${h.wins}-${h.losses})',
                  style: style.bold(size: 18, color: style.textColor),
                ),
                subtitle: Text(result, style: style.plain(size: 15)),
                trailing: Text('${h.season + 2018}', style: style.plain(size: 16)),
                onTap: s == null ? null : () => openSchool(context, s),
              );
            },
          ),
      ],
    );
  }
}

/// The Hall of Famers this coach coached, newest first: avatar, position, name and seasons.
class _HallOfFame extends StatelessWidget {
  const _HallOfFame({required this.coach});
  final Coach coach;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final members = league.hallOfFame.values.where((h) => h.coachId == coach.id).toList()
      ..sort(
        (a, b) => b.lastSeason != a.lastSeason
            ? b.lastSeason.compareTo(a.lastSeason)
            : b.nationalLegacy.compareTo(a.nationalLegacy),
      );
    if (members.isEmpty) return ListView(children: [emptyNote(context, 'No Hall of Famers Coached')]);
    String years(HallOfFamer h) =>
        h.firstSeason == h.lastSeason ? '${h.lastSeason + 2018}' : '${h.firstSeason + 2018}-${h.lastSeason + 2018}';
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final h in members)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: switch (league.schoolById[h.schoolid]) {
              final s? => PlayerAvatar(appearance: h.appearance, jersey: h.jersey, school: s, scale: 1.25),
              null => CircleAvatar(radius: 25, child: Text(h.jersey, style: style.bold(size: 15))),
            },
            title: Row(
              children: [
                SizedBox(width: 28, child: Text(h.position, style: style.plain(size: 13))),
                Flexible(
                  child: Text(
                    h.name,
                    overflow: TextOverflow.ellipsis,
                    style: style.bold(size: 18, color: style.textColor),
                  ),
                ),
              ],
            ),
            trailing: Text(years(h), style: style.plain(size: 16)),
            onTap: () => showHallOfFamer(context, h),
          ),
      ],
    );
  }
}

/// The user's job security (league/carousel.dart jobSecurity): the reasons behind the status.
void _showJobSecurity(BuildContext context, League league) {
  final style = context.style;
  final job = league.jobSecurity();
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: style.frontColor,
      title: Text('Job Security: ${job.label}', style: style.bold(size: 20, color: style.textColor)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in job.reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('• $r', style: style.plain(color: style.textColor, size: 15)),
            ),
          if (job.reasons.isEmpty)
            Text('Too early in the season to tell.', style: style.plain(color: style.textColor, size: 15)),
          const SizedBox(height: 6),
          Text(
            'Decided at the coaching carousel after the season. A coach on the hot seat is fired after a '
            'losing year near the bottom of the conference.',
            style: style.plain(size: 13),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('OK', style: style.plain()),
        ),
      ],
    ),
  );
}
