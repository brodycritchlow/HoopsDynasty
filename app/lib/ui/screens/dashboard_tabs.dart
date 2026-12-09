import '../../league/nit.dart';

import 'package:material_ui/material_ui.dart';

import 'coach_page.dart';
import 'game_preview_screen.dart';
import 'conference_page.dart';
import 'school_page.dart';
import '../../league/archive.dart';
import '../../create/schedule_create.dart' show Matchup;
import '../../league/league.dart';
import '../../league/midseason.dart';
import '../../league/offseason.dart' show Offseason;
import '../../league/selection.dart';
import '../../model/coach.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'box_score_screen.dart';
import 'midseason_screen.dart' show openEventBracket;
import 'roster_screen.dart';
import 'shell.dart';
import 'story_screen.dart';
import '../../news/news_ai.dart';

/// Space under the floating Play/Sim buttons (fabFiller in the original).
const fabFiller = SizedBox(height: 96);

/// ranking(): 10px bold grey prefix text (ranks, "vs"/"@", overall, position).
TextStyle rankingStyle(Color? color) =>
    TextStyle(fontFamily: 'Ciutadella', fontSize: 11, fontWeight: FontWeight.w700, color: color ?? Colors.grey);

/// scheduleSchool: "@ "/"vs " + ranking (top 25 only) + bold school name.
/// A school's seed in that week's tournament game (conference seed in the conference tournament,
/// national seed in the national tournament); null in the regular season.
int? tournamentSeed(League league, School s, int week) {
  if (week > conferenceChampionshipWeek) {
    // an NIT game: the seed in its NIT bracket
    return league.nitGameLabel(s.id, week) != null ? league.nitSeeds[s.id] : s.seed;
  }
  if (week > regularSeasonFinaleWeek) return s.conferenceRanking;
  // a mid-season tournament game (weeks 5-7): the seed in its event's field
  if (league.isEventWeek(week)) {
    final e = league.eventOf(s.id);
    if (e != null) return e.field.indexOf(s.id) + 1;
  }
  return null;
}

class ScheduleSchoolTitle extends StatelessWidget {
  const ScheduleSchoolTitle({super.key, required this.opponent, required this.home, this.seed});
  final School opponent;
  final bool home;
  final int? seed;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    // tournament games read "(1) Radnor"; otherwise a top-25 ranking precedes the name
    final rank = seed == null && opponent.nationalRanking <= 25 ? '${opponent.nationalRanking}' : '';
    final name = seed != null && seed! > 0 ? '($seed) ${opponent.school}' : opponent.school;
    return Row(
      children: [
        SizedBox(width: 22, child: Text(home ? 'vs ' : '@ ', style: rankingStyle(style.greyText))),
        if (rank.isNotEmpty) ...[Text(rank, style: rankingStyle(style.greyText)), const SizedBox(width: 4)],
        Flexible(
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.bold(size: 17)),
        ),
      ],
    );
  }
}

/// rosterPlayer: overall and position prefixes, then the bold name.
class RosterPlayerTitle extends StatelessWidget {
  const RosterPlayerTitle(this.player, {super.key});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    return Row(
      children: [
        SizedBox(width: 22, child: Text('${player.overall}', style: rankingStyle(style.greyText))),
        SizedBox(width: 22, child: Text(player.position, style: rankingStyle(style.greyText))),
        const SizedBox(width: 3),
        Flexible(
          child: Text(player.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.bold(size: 17)),
        ),
      ],
    );
  }
}

/// W / L badge used by schedule rows and the last-game card.
Widget resultBadge(bool won) => CircleAvatar(
  radius: 20,
  backgroundColor: won ? Colors.green : Colors.red,
  child: Text(
    won ? 'W' : 'L',
    style: const TextStyle(fontFamily: 'Ciutadella', color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18),
  ),
);

String scoreLine(PlayedGame g, int schoolId) {
  final r = g.result;
  final mine = r.home.id == schoolId ? r.homeScore : r.awayScore;
  final theirs = r.home.id == schoolId ? r.awayScore : r.homeScore;
  final ot = r.overtimes == 0 ? '' : (r.overtimes > 1 ? '${r.overtimes}OT  ' : 'OT  ');
  return '$ot$mine-$theirs';
}

/// A player by id; one who has left is read back from the season archive first.
Future<void> openPlayerById(BuildContext context, int id) async {
  final league = context.app.league!;
  final messenger = ScaffoldMessenger.of(context);
  final p = await league.loadPlayer(id);
  if (!context.mounted) return;
  if (p == null || league.schoolById[p.schoolid] == null) {
    messenger.showSnackBar(const SnackBar(content: Text('This player is not available')));
    return;
  }
  openPlayer(context, p);
}

void openPlayer(BuildContext context, Player p) {
  final league = context.app.league!;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PlayerScreen(player: p, school: league.schoolById[p.schoolid]!),
    ),
  );
}

/// NewsState row tap: game stories open the story (box score and recap); others open the linked coach,
/// player or school page.
void openNewsLink(BuildContext context, NewsStory n) {
  final league = context.app.league!;
  if (n.game != null || n.tournament != null || n.linktype == 'Game') {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoryScreen(story: n)));
    return;
  }
  switch (n.linktype) {
    case 'Coach':
      final c = league.coaches.where((c) => c.id == n.link).firstOrNull;
      if (c != null) return openCoach(context, c);
    case 'Player':
      final p =
          [for (final r in league.rosters.values) ...r].where((p) => p.id == n.link).firstOrNull ??
          league.formerPlayers[n.link];
      if (p != null && league.schoolById[p.schoolid] != null) return openPlayer(context, p);
    case 'School':
      final s = league.schoolById[n.link];
      if (s != null) return openSchool(context, s);
  }
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => StoryScreen(story: n)));
}

void openGame(BuildContext context, PlayedGame g) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: g)));

void openSchool(BuildContext context, School s) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SchoolPage(school: s)));

// ------------------------------------------------------------------------------------------ Roster

class RosterTab extends StatelessWidget {
  const RosterTab({super.key, this.school});
  final School? school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final s = school ?? league.userSchool;
    final roster = league.rosters[s.id]!;
    // a position group bigger than three (after position changes) lists its extras with the bench warmers
    List<Player> depth(int lineup) =>
        roster.where((p) => lineup == 3 ? p.lineup >= 3 : p.lineup == lineup).toList()
          ..sort((a, b) => a.role != b.role ? a.role.compareTo(b.role) : a.lineup.compareTo(b.lineup));
    final mine = s.id == league.userSchoolId;
    final unsorted = mine && league.lineupNeedsSort(s);
    void autoSort() {
      league.resetLineup(s);
      context.app.leagueChanged();
    }

    Widget row(Player p) => ListTile(
      leading: PlayerAvatar(appearance: p.appearance, jersey: p.jersey, school: s, background: style.frontColor),
      title: RosterPlayerTitle(p),
      trailing: Text(p.grade, style: style.plain(size: 16)),
      onTap: () => openPlayer(context, p),
    );
    return ListView(
      children: [
        if (unsorted)
          style.section(
            children: [
              ListTile(
                title: Text('Lineup out of order', style: style.bold(size: 16)),
                subtitle: Text(
                  'Players aren\'t in their positions\' slots. Auto-sort starts the best at each position.',
                  style: style.plain(size: 13),
                ),
                trailing: FilledButton(
                  onPressed: autoSort,
                  style: FilledButton.styleFrom(backgroundColor: OriginalStyle.cdPrimary),
                  child: Text('Auto-Sort', style: style.bold(size: 15, color: Colors.white)),
                ),
              ),
            ],
          ),
        style.section(
          title: 'Starters',
          trailing: mine && !unsorted
              ? TextButton.icon(
                  onPressed: autoSort,
                  icon: const Icon(Icons.sort, size: 18),
                  label: Text('Auto-Sort Lineup', style: style.bold(size: 14)),
                )
              : null,
          children: depth(1).map(row).toList(),
        ),
        style.section(title: 'Reserves', children: depth(2).map(row).toList()),
        style.section(title: 'Bench Warmers', children: depth(3).map(row).toList()),
        fabFiller,
      ],
    );
  }
}

// ---------------------------------------------------------------------------------------- Schedule

class ScheduleTab extends StatelessWidget {
  const ScheduleTab({super.key, this.school});
  final School? school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = school ?? league.userSchool;
    bool isConference(int week) {
      final m = league.scheduledGame(me.id, week);
      if (m == null) return false;
      return (m.home.id == me.id ? m.away : m.home).conference == me.conference;
    }

    // the school's mid-season tournament (weeks 5-7) gets its own section
    final event = league.eventOf(me.id);
    bool isEventGame(int week) => event != null && league.isEventWeek(week);

    Widget row(int week) {
      final m = league.scheduledGame(me.id, week);
      if (m == null && isEventGame(week)) {
        // the next round is set once this one is played
        return ListTile(
          leading: SizedBox(width: 40, child: Icon(Icons.account_tree, color: style.greyText)),
          title: Text('Opponent TBD', style: style.plain(color: style.greyText, size: 17)),
          subtitle: Text(
            '${week == MidseasonEvents.firstWeek + 1 ? 'Semifinal or Consolation' : 'Final Round'} · Week $week',
            style: style.plain(size: 15),
          ),
          onTap: () => openEventBracket(context, event!),
        );
      }
      if (m == null) {
        // a bye (odd conference or odd universe size)
        return ListTile(
          title: Text('Bye', style: style.plain(color: style.greyText, size: 17)),
          subtitle: Text(weekName(week), style: style.plain(size: 15)),
        );
      }
      final home = m.home.id == me.id;
      final opp = home ? m.away : m.home;
      final g = league.playedGame(me.id, week);
      final tournament = week > regularSeasonFinaleWeek;
      final nitLabel = league.nitGameLabel(me.id, week);
      final seed = week > conferenceChampionshipWeek
          ? (nitLabel != null ? league.nitSeeds[opp.id] : opp.seed)
          : opp.conferenceRanking;
      final eventGame = isEventGame(week);
      final label = eventGame ? league.eventGameLabel(me.id, week)?.split(' · ').last : null;
      return ListTile(
        leading: g == null ? SchoolAvatar(opp, white: true) : resultBadge(g.wonBy(me.id)),
        title: ScheduleSchoolTitle(
          opponent: opp,
          home: home || eventGame,
          seed: tournament ? seed : (eventGame ? event!.field.indexOf(opp.id) + 1 : null),
        ),
        subtitle: Text(
          tournament ? (nitLabel ?? weekName(week)) : (label != null ? '$label · ${opp.record}' : opp.record),
          style: style.plain(size: 15),
        ),
        trailing: g == null ? null : Text(scoreLine(g, me.id), style: style.plain(size: 16)),
        onTap: g == null ? () => showSchoolSheet(context, opp) : () => openGame(context, g),
      );
    }

    // in the National Tournament (First Four included); an NIT school has its own section
    final inNcaa =
        league.firstFourOf(me.id) != null ||
        (league.nationalTournament.isNotEmpty &&
            league.nationalTournament.first.any((m) => m.home.id == me.id || m.away.id == me.id));

    // the First Four game (week 35, before the First Round, which shares the week)
    Widget firstFourRow(Matchup m) {
      final home = m.home.id == me.id;
      final opp = home ? m.away : m.home;
      final g = league.firstFourGame(m);
      return ListTile(
        leading: g == null ? SchoolAvatar(opp, white: true) : resultBadge(g.wonBy(me.id)),
        title: ScheduleSchoolTitle(opponent: opp, home: home, seed: opp.seed),
        subtitle: Text('First Four', style: style.plain(size: 15)),
        trailing: g == null ? null : Text(scoreLine(g, me.id), style: style.plain(size: 16)),
        onTap: g == null ? () => showSchoolSheet(context, opp) : () => openGame(context, g),
      );
    }

    return ListView(
      children: [
        // the original's split is weeks 1-15 / 16-30; other universes play conference games late, so
        // group by opponent
        style.section(
          title: 'Non-Conference',
          children: [
            for (var w = 1; w <= 30; w++)
              if (!isConference(w) && !isEventGame(w)) row(w),
          ],
        ),
        if (event != null)
          style.section(
            title: event.name,
            trailing: TextButton(
              onPressed: () => openEventBracket(context, event),
              child: Text('Bracket', style: style.bold(size: 14)),
            ),
            children: [
              for (var w = MidseasonEvents.firstWeek; w < MidseasonEvents.firstWeek + MidseasonEvents.rounds; w++)
                row(w),
            ],
          ),
        style.section(
          title: 'Conference',
          children: [
            for (var w = 1; w <= 30; w++)
              if (isConference(w)) row(w),
          ],
        ),
        if (league.scheduledGame(me.id, 31) != null)
          style.section(
            title: 'Conference Tournament',
            children: [
              for (var w = 31; w <= conferenceChampionshipWeek; w++)
                if (league.scheduledGame(me.id, w) != null) row(w),
            ],
          ),
        if (inNcaa)
          style.section(
            title: 'National Tournament',
            children: [
              if (league.firstFourOf(me.id) case final ff?) firstFourRow(ff),
              for (var w = conferenceChampionshipWeek + 1; w <= nationalChampionshipWeek; w++)
                if (league.scheduledGame(me.id, w) != null &&
                    !(league.firstFourPending && league.scheduledGame(me.id, w) == league.firstFourOf(me.id)))
                  row(w),
            ],
          ),
        if (league.userInNit)
          style.section(
            title: 'NIT',
            children: [
              for (var w = Nit.firstWeek; w < Nit.firstWeek + league.nitRounds; w++)
                if (league.scheduledGame(me.id, w) != null) row(w),
            ],
          ),
        fabFiller,
      ],
    );
  }
}

// --------------------------------------------------------------------------------------- Dashboard

class OverviewCard extends StatelessWidget {
  const OverviewCard({super.key, required this.school});
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    Widget stat(String label, String value) => SizedBox(
      width: 90,
      child: Column(
        children: [
          Text(label, maxLines: 1, style: style.plain(size: 15)),
          Text(value, style: style.bold(size: 22)),
        ],
      ),
    );
    return style.section(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          leading: SchoolAvatar(school),
          title: Text(school.school, style: style.bold(size: 18)),
          subtitle: Text(school.mascot, style: style.plain(size: 15)),
          trailing: InkWell(
            onTap: () => openConference(context, school.conference),
            child: Text(school.conference, style: style.plain(size: 15)),
          ),
          onTap: () => openSchool(context, school),
        ),
        Center(child: Text('${school.ssnw}-${school.ssnl}', style: style.bold(size: 34))),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            stat('National', '${school.nationalRanking}'),
            stat('Conference', '${school.conferenceRanking}'),
            stat('Seed', league.seedLabel(school)),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchool;

    // _buildLastGame (Season Expectations in week 1)
    Widget last;
    final played = league.seasonGames(me.id);
    if (league.userWeek == 1 || played.isEmpty) {
      final w = league.expectedWins(me, isPreseason: true);
      last = ListTile(
        title: Center(child: Text('Record: $w-${30 - w}', style: style.bold(size: 17))),
        subtitle: Center(child: Text('Season Expectations', style: style.plain(size: 15))),
      );
    } else {
      final g = played.last;
      final home = g.home.id == me.id;
      final opp = home ? g.away : g.home;
      last = ListTile(
        leading: resultBadge(g.wonBy(me.id)),
        title: ScheduleSchoolTitle(opponent: opp, home: home, seed: tournamentSeed(league, opp, g.week)),
        subtitle: Text(
          (g.season == league.userSeason ? league.eventGameLabel(me.id, g.week) : null) ?? league.playedWeekName(g),
          style: style.plain(size: 15),
        ),
        trailing: Text(scoreLine(g, me.id), style: style.plain(size: 16)),
        onTap: () => openGame(context, g),
      );
    }

    // _buildNextGame
    Widget next;
    final m = league.scheduledGame(me.id, league.userWeek);
    if (m != null) {
      final home = m.home.id == me.id;
      final opp = home ? m.away : m.home;
      next = ListTile(
        leading: SchoolAvatar(opp),
        title: ScheduleSchoolTitle(opponent: opp, home: home, seed: tournamentSeed(league, opp, league.userWeek)),
        subtitle: Text(
          league.firstFourPending && league.firstFourOf(me.id) == m
              ? 'First Four'
              : league.eventGameLabel(me.id, league.userWeek) ??
                    league.nitGameLabel(me.id, league.userWeek) ??
                    weekName(league.userWeek),
          style: style.plain(size: 15),
        ),
        trailing: Text(opp.record, style: style.plain(size: 16)),
        onTap: () => showSchoolSheet(context, opp),
      );
    } else {
      next = SizedBox(
        height: 70,
        child: Center(
          child: Text(
            league.userWeek <= conferenceChampionshipWeek
                ? 'National Tournament'
                : league.inNationalTournament
                ? (league.userSchool.seed == 0 && !league.userInNit ? 'No Tournament Bid' : 'Eliminated')
                : 'Offseason',
            style: style.bold(size: 16),
          ),
        ),
      );
    }

    return ListView(
      children: [
        OverviewCard(school: me),
        style.section(children: [const _Notifications()]),
        style.section(children: [last]),
        style.section(children: [next]),
        fabFiller,
      ],
    );
  }
}

/// The dashboard's Notifications dropdown: unread tournament results. Opening it marks them read (the
/// badge goes); they stay listed until it is closed.
class _Notifications extends StatefulWidget {
  const _Notifications();

  @override
  State<_Notifications> createState() => _NotificationsState();
}

class _NotificationsState extends State<_Notifications> {
  /// What was shown when the dropdown was opened (already cleared from the league).
  List<NewsStory>? _open;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final unread = [
      for (final i in league.notifications)
        if (i >= 0 && i < league.news.length) league.news[i],
    ];
    final shown = _open ?? unread;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        leading: Badge(
          isLabelVisible: unread.isNotEmpty,
          label: Text('${unread.length}'),
          child: Icon(
            unread.isEmpty ? Icons.notifications_none : Icons.notifications_active,
            color: unread.isEmpty ? style.greyText : schoolColorSensitive(league.userSchool, dark: style.dark),
          ),
        ),
        title: Text('Notifications', style: style.plain(color: style.textColor, size: 17)),
        iconColor: style.greyText,
        collapsedIconColor: style.greyText,
        onExpansionChanged: (expanded) {
          if (expanded) {
            _open = unread;
            if (league.notifications.isNotEmpty) {
              league.notifications.clear();
              context.app.leagueChanged();
            }
          } else {
            _open = null;
          }
          setState(() {});
        },
        children: shown.isEmpty
            ? [ListTile(title: Text('No new notifications', style: style.plain(size: 15)))]
            : [for (final n in shown.reversed) _notificationTile(context, league, n)],
      ),
    );
  }
}

/// A notification row: the story (a trophy for tournament champions) and its week; tap for the box score.
Widget _notificationTile(BuildContext context, League league, NewsStory n) {
  final style = context.style;
  final champ = n.game?.result.winner;
  final mine = champ?.id == league.userSchoolId;
  final r = n.game?.result;
  final score = r == null
      ? ''
      : ' · ${r.homeWon ? r.homeScore : r.awayScore}-${r.homeWon ? r.awayScore : r.homeScore}'
            ' over ${r.loser.school}';
  return ListTile(
    leading: n.tournament != null
        ? Icon(
            Icons.emoji_events,
            color: champ == null ? style.greyText : schoolColorSensitive(champ, dark: style.dark),
          )
        : Icon(Icons.info_outline, color: style.greyText),
    title: Text(n.story, style: mine ? style.bold(size: 15) : style.plain(color: style.textColor, size: 15)),
    subtitle: Text('${weekName(n.week)}$score', style: style.plain(size: 13)),
    onTap: n.game == null
        ? null
        : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: n.game!))),
  );
}

// -------------------------------------------------------------------------------------------- News

class NewsTab extends StatelessWidget {
  const NewsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchool;
    final stories = league.news.where((n) => n.season == league.userSeason).toList();
    if (stories.isEmpty) {
      return Center(child: Text('No News Stories', style: style.plain(size: 18)));
    }
    final byWeek = <int, List<NewsStory>>{};
    for (final n in stories) {
      byWeek.putIfAbsent(n.week > 41 ? 0 : n.week, () => []).add(n);
    }
    final weeks = byWeek.keys.toList()..sort((a, b) => b.compareTo(a));

    Widget card(NewsStory n) {
      final g = n.game;
      final mine = g != null && g.involves(me.id);
      final primary = hexToColor(me.primaryColor);
      return Card(
        color: style.frontColor,
        elevation: 6,
        margin: const EdgeInsets.all(8),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: InkWell(
          onTap: () => openNewsLink(context, n),
          child: Container(
            width: 250,
            // userStyle: the user's stories are drawn in school colours with a secondary-colour base
            margin: mine ? const EdgeInsets.symmetric(vertical: 12) : EdgeInsets.zero,
            decoration: mine
                ? BoxDecoration(
                    color: primary,
                    border: Border(bottom: BorderSide(color: hexToColor(me.secondaryColor), width: 4)),
                  )
                : null,
            padding: const EdgeInsets.all(16),
            child: Text(
              n.recap is Recap ? (n.recap as Recap).headline : n.story,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: style.plain(size: 16, color: mine ? contrastOn(primary) : style.textColor),
            ),
          ),
        ),
      );
    }

    return ListView(
      children: [
        for (final w in weeks) ...[
          ListTile(
            title: Center(child: Text(w == 0 ? 'Offseason' : 'Week $w', style: style.plain(size: 18))),
          ),
          SizedBox(
            height: 150,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                // the user's own game first
                for (final n in byWeek[w]!.where((n) => n.game?.involves(me.id) ?? false)) card(n),
                for (final n in byWeek[w]!.where((n) => !(n.game?.involves(me.id) ?? false))) card(n),
              ],
            ),
          ),
        ],
        fabFiller,
      ],
    );
  }
}

// ------------------------------------------------------------------------------------------ Search

class SearchTab extends StatefulWidget {
  const SearchTab({super.key});

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final q = _q.text.trim().toLowerCase();
    final results = <Widget>[];
    if (q.length >= 2) {
      Widget card(Widget leading, String title, String subtitle, VoidCallback onTap) => style.section(
        children: [
          ListTile(
            leading: leading,
            title: Text(title, style: style.bold(size: 17)),
            subtitle: Text(subtitle, style: style.plain(size: 14)),
            onTap: onTap,
          ),
        ],
      );
      for (final s
          in league.schools
              .where((s) => s.school.toLowerCase().contains(q) || s.mascot.toLowerCase().contains(q))
              .take(20)) {
        results.add(card(SchoolAvatar(s), s.school, s.mascot, () => openSchool(context, s)));
      }
      for (final Coach c in league.coaches.where((c) => c.name.toLowerCase().contains(q)).take(20)) {
        final s = league.schoolById[c.schoolid]!;
        results.add(
          card(
            CoachAvatar(c.appearance, radius: 20, age: c.age, background: style.frontColor),
            c.name,
            'Coach, ${s.school}',
            () => openSchool(context, s),
          ),
        );
      }
      var n = 0;
      for (final roster in league.rosters.values) {
        for (final p in roster) {
          if (n >= 40 || !p.name.toLowerCase().contains(q)) continue;
          n++;
          final s = league.schoolById[p.schoolid]!;
          results.add(
            card(
              PlayerAvatar(appearance: p.appearance, jersey: p.jersey, school: s, background: style.frontColor),
              p.name,
              '${p.position}, ${s.school}',
              () => openPlayer(context, p),
            ),
          );
        }
      }
    }
    return ListView(
      children: [
        style.section(
          children: [
            TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              style: style.bold(size: 18),
              decoration: InputDecoration(
                hintText: 'Search...',
                hintStyle: style.plain(size: 18),
                prefixIcon: Icon(Icons.search, color: style.greyText),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ),
        ...results,
        fabFiller,
      ],
    );
  }
}

// ------------------------------------------------------------------------------------- School page

/// Kept for the drawer's plain pages.
Widget plainPage(BuildContext context, String title, Widget body) =>
    Scaffold(backgroundColor: context.style.backColor, appBar: plainAppBar(context, title), body: body);
