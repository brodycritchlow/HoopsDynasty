import 'package:material_ui/material_ui.dart';

import '../../league/net.dart';
import '../../league/rankings.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'conference_page.dart';
import 'dashboard_tabs.dart' show openSchool;

/// Rankings (RankingsState): a National tab (every school by national ranking, with the move since
/// last week: the preseason poll, then the NET from week 6), and one tab per conference (standings by conference ranking). Rows read
/// "W-L   (conference W-L)".
class RankingsScreen extends StatelessWidget {
  const RankingsScreen({super.key, this.appBar});
  final PreferredSizeWidget Function(PreferredSizeWidget tabs)? appBar;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final confs = league.conferences.map((c) => c.name).toList();
    final tabs = TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelStyle: style.bold(size: 15),
      unselectedLabelStyle: style.plain(size: 15),
      tabs: [
        const Tab(text: 'National'),
        for (final c in confs) Tab(text: c),
      ],
    );
    final national = [...league.schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    return DefaultTabController(
      length: confs.length + 1,
      initialIndex: 0,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar:
            appBar?.call(tabs) ??
            AppBar(
              elevation: 0,
              scrolledUnderElevation: 0,
              backgroundColor: style.backColor,
              centerTitle: true,
              title: Text('Rankings', style: style.plain(color: style.textColor, size: 22)),
              bottom: tabs,
            ),
        body: TabBarView(
          children: [
            ListView.builder(
              itemCount: national.length + 1,
              itemBuilder: (context, i) => i == 0
                  // the ranking switches from the preseason poll to the NET (league/net.dart)
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text(
                        league.userWeek < netFirstWeek || league.inOffseason
                            ? 'Preseason poll (roster and program). From week $netFirstWeek the ranking is the NET: '
                                  'results only.'
                            : 'NET: results only - efficiency adjusted for opponent and venue, and the value of '
                                  'each win and loss.',
                        style: style.plain(size: 13),
                      ),
                    )
                  : _RankingRow(school: national[i - 1], rank: national[i - 1].nationalRanking, national: true),
            ),
            for (final c in confs)
              Builder(
                builder: (context) {
                  final list = league.schools.where((s) => s.conference == c).toList()
                    ..sort((a, b) => a.conferenceRanking.compareTo(b.conferenceRanking));
                  return ListView(
                    children: [
                      ListTile(
                        title: Text('$c Conference', style: style.bold(size: 16)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openConference(context, c),
                      ),
                      for (final s in list) _RankingRow(school: s, rank: s.conferenceRanking, national: false),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({required this.school, required this.rank, required this.national});
  final School school;
  final int rank;
  final bool national;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final s = school;
    final mine = s.id == league.userSchoolId;
    final fg = mine ? contrastOn(schoolPrimary(s)) : null;
    final (cw, cl) = league.conferenceRecord(s);
    // the move since last week (weekly national rankings)
    Widget? move;
    final ranks = league.weeklyRanks[s.id];
    if (national && ranks != null && ranks.length >= 2) {
      final d = ranks[ranks.length - 2] - ranks.last;
      if (d != 0) {
        move = Text(
          '${d > 0 ? '▲' : '▼'}${d.abs()}',
          style: style.plain(size: 12, color: fg ?? (d > 0 ? Colors.green : Colors.red)),
        );
      }
    }
    return Material(
      color: mine ? schoolPrimary(s) : style.frontColor,
      child: ListTile(
        dense: true,
        leading: SizedBox(
          width: 40,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$rank', style: style.bold(size: 16, color: fg)),
              ?move,
            ],
          ),
        ),
        title: Row(
          children: [
            SchoolAvatar(s, size: 28, white: mine),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                s.school,
                overflow: TextOverflow.ellipsis,
                style: style.bold(size: 16, color: fg),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(left: 36),
          child: Text(national ? s.conference : s.mascot, style: style.plain(size: 13, color: fg)),
        ),
        trailing: Text('${s.ssnw}-${s.ssnl}   ($cw-$cl)', style: style.plain(size: 14, color: fg ?? style.textColor)),
        onTap: () => openSchool(context, s),
      ),
    );
  }
}
