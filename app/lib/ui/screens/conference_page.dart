import 'package:material_ui/material_ui.dart';

import 'edit_screens.dart';
import '../../league/rankings.dart';
import '../../league/realignment.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openSchool;
import 'page_sections.dart';

void openConference(BuildContext context, String name) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConferencePage(conference: name)));

/// ConferencePage: Schools (standings), History (conference champions), Records (program records and
/// achievements, then the members' best player records) and Hall of Fame.
class ConferencePage extends StatefulWidget {
  const ConferencePage({super.key, required this.conference});
  final String conference;

  @override
  State<ConferencePage> createState() => _ConferencePageState();
}

class _ConferencePageState extends State<ConferencePage> {
  late String conference = widget.conference;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final members = league.schools.where((s) => s.conference == conference).toList();
    final ids = {for (final s in members) s.id};
    // champions of this conference in their season, including schools that have since moved
    final champions = league.schoolHistory
        .where(
          (h) =>
              h.conferenceRound == 5 &&
              (league.realignments.isEmpty
                  ? ids.contains(h.school)
                  : league.conferenceIn(h.school, h.season) == conference),
        )
        .toList();
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text(conference, style: style.plain(color: style.textColor, size: 22)),
          actions: [
            IconButton(
              tooltip: 'Edit Conference',
              icon: const Icon(Icons.edit),
              onPressed: () async {
                final name = await Navigator.of(context)
                    .push(MaterialPageRoute<String>(builder: (_) => EditConferenceScreen(conference: conference)));
                if (name != null && mounted) setState(() => conference = name);
              },
            ),
          ],
          bottom: TabBar(
            labelStyle: style.bold(size: 15),
            unselectedLabelStyle: style.plain(size: 15),
            tabs: const [
              Tab(text: 'Schools'),
              Tab(text: 'History'),
              Tab(text: 'Records'),
              Tab(text: 'Hall of Fame'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(children: [_Schools(standings: league.standings(conference))]),
            ListView(children: [SeasonHistoryList(rows: champions, showSchool: true)]),
            ListView(
              children: [
                ProgramSection(schools: members),
                RecordsSection(schools: members),
              ],
            ),
            ListView(
              children: [
                HallOfFameSection(members: league.hallOfFame.values.where((h) => ids.contains(h.schoolid)).toList()),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// _buildSchools / _buildSchoolRow: standings with conference and overall records.
class _Schools extends StatelessWidget {
  const _Schools({required this.standings});
  final List<School> standings;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    return style.section(
      children: [
        for (var i = 0; i < standings.length; i++)
          Builder(
            builder: (context) {
              final s = standings[i];
              final (cw, cl) = league.conferenceRecord(s);
              return ListTile(
                leading: SchoolAvatar(s),
                title: Row(
                  children: [
                    if (s.nationalRanking < 26) ...[
                      Text('${s.nationalRanking}', style: style.plain(size: 13, color: style.greyText)),
                      const SizedBox(width: 3),
                    ],
                    Flexible(child: Text(s.school, style: style.bold(size: 16))),
                  ],
                ),
                subtitle: Text('${i + 1}. ${s.mascot} · Prestige ${s.prestige}', style: style.plain(size: 13)),
                trailing: Text('$cw-$cl  (${s.ssnw}-${s.ssnl})', style: style.plain(size: 15, color: style.textColor)),
                onTap: () => openSchool(context, s),
              );
            },
          ),
      ],
    );
  }
}
