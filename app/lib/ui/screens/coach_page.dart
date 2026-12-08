import 'package:material_ui/material_ui.dart';

import '../../model/coach.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openSchool;
import 'page_sections.dart';

void openCoach(BuildContext context, Coach c) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoachPage(coach: c)));

/// CoachPagev2: Overview (record against the user, information, achievements, strategy, ratings,
/// awards), History (seasons coached) and Hall of Fame (players coached).
class CoachPage extends StatelessWidget {
  const CoachPage({super.key, required this.coach});
  final Coach coach;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final seasons = coachSeasons(league, coach);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text(coach.name, style: style.plain(color: style.textColor, size: 22)),
          bottom: TabBar(
            labelStyle: style.bold(size: 15),
            unselectedLabelStyle: style.plain(size: 15),
            tabs: const [
              Tab(text: 'Overview'),
              Tab(text: 'History'),
              Tab(text: 'Hall of Fame'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _Overview(coach: coach),
            ListView(children: [SeasonHistoryList(rows: seasons, showSchool: true)]),
            ListView(
              children: [
                HallOfFameSection(
                  members: league.hallOfFame.values.where((h) => h.coachId == coach.id).toList(),
                  empty: 'No Hall of Famers Coached',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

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

    final coys = league.seasonAwards.where((a) => a.coy == c.id).toList()..sort((a, b) => b.season.compareTo(a.season));
    final confNames = {for (final x in league.conferences) x.id: x.name};
    final alma = league.schoolById[c.almaMater];

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CoachAvatar(c.appearance, radius: 40, age: c.age),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, style: style.bold(size: 20)),
                    if (school != null)
                      InkWell(
                        onTap: () => openSchool(context, school),
                        child: Text('Head Coach · ${school.school}', style: style.plain(size: 14)),
                      ),
                    if (c.hotseat) Text('On the hot seat', style: style.plain(size: 13, color: Colors.deepOrange)),
                  ],
                ),
              ),
            ],
          ),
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
            if (school != null) row('Prestige', '${school.prestige}'),
            if (alma != null) row('Alma Mater', alma.school, onTap: () => openSchool(context, alma)),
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
        if (rows.isNotEmpty)
          style.section(
            title: 'Prestige History',
            children: [
              for (final h in (rows..sort((a, b) => b.season.compareTo(a.season))))
                row(
                  '${h.season + 2018} · ${league.schoolById[h.school]?.school ?? ''}',
                  '${h.prestigeBefore} → ${h.prestigeAfter}',
                ),
            ],
          ),
        if (coys.isNotEmpty)
          style.section(
            title: 'Awards',
            children: [
              for (final a in coys)
                row(
                  '${a.season + 2018}',
                  a.conference == null ? 'National Coach of the Year' : '${confNames[a.conference]} Coach of the Year',
                ),
            ],
          ),
      ],
    );
  }
}
