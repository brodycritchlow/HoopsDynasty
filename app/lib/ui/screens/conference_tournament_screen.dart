import 'package:material_ui/material_ui.dart';

import 'box_score_screen.dart';
import 'game_preview_screen.dart';
import '../../create/schedule_create.dart';
import '../../league/league.dart';
import '../../league/midseason.dart';
import '../../league/nit.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openGame, openSchool;

/// Shared bracket layout for ConferenceTournament and Tournament (national): one tab per round,
/// opening on the current round; unplayed rounds show "--" placeholder games.
class _Bracket {
  _Bracket({
    required this.title,
    required this.tabs,
    required this.firstWeek,
    required this.rounds,
    required this.gameTitle,
    required this.futureTitle,
    required this.seedOf,
    this.order,
    this.futureGames,
    this.header,
  });
  final String title;
  final List<String> tabs;
  final int firstWeek; // week of round 1
  final List<List<Matchup>> rounds;
  final String Function(int round, int index) gameTitle;
  final String Function(int round, int n) futureTitle;
  final int Function(School) seedOf;
  final List<Matchup> Function(int round, List<Matchup> games)? order;

  /// Placeholder games in a round not set yet (default: halving each round, as in a knockout bracket).
  final int Function(int round)? futureGames;

  /// Shown above round 1's games (the NIT's invitation card).
  final Widget? header;

  /// Tabs before round 1 (the national tournament's First Four).
  List<(String, Widget)> preTabs = const [];
}

Widget _bracketScaffold(BuildContext context, _Bracket b) {
  final style = context.style;
  final league = context.app.league!;
  final n = b.tabs.length;
  final pre = b.preTabs;
  return DefaultTabController(
    length: pre.length + n,
    initialIndex: b.preTabs.isNotEmpty && league.firstFourPending
        ? 0
        : pre.length + (league.userWeek - b.firstWeek).clamp(0, n - 1),
    child: Scaffold(
      backgroundColor: style.backColor,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: style.backColor,
        foregroundColor: style.greyText,
        centerTitle: true,
        title: Text(b.title, style: style.plain(color: style.textColor, size: 22)),
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          indicatorColor: style.textColor,
          indicatorWeight: 2,
          labelColor: style.textColor,
          unselectedLabelColor: style.greyText,
          labelStyle: style.bold(size: 15),
          unselectedLabelStyle: style.plain(size: 15),
          tabs: [
            for (final (t, _) in pre) Tab(text: t),
            for (final t in b.tabs) Tab(text: t),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          for (final (_, body) in pre) body,
          for (var r = 1; r <= n; r++)
            if (r <= b.rounds.length)
              ListView(
                children: [
                  if (r == 1 && b.header != null) b.header!,
                  for (final m in b.order?.call(r, b.rounds[r - 1]) ?? b.rounds[r - 1])
                    if (m.home.id != m.away.id) // a bye is not a game
                      _GameCard(
                        title: b.gameTitle(r, b.rounds[r - 1].indexOf(m)), // game id within the round
                        week: b.firstWeek + r - 1,
                        matchup: m,
                        seedOf: b.seedOf,
                      ),
                ],
              )
            else
              // _buildFutureTournamentRow: 2^(rounds - round) empty games
              ListView(
                children: [
                  for (var i = 1; i <= (b.futureGames?.call(r) ?? 1 << (n - r)); i++)
                    _FutureGameCard(title: b.futureTitle(r, i)),
                ],
              ),
        ],
      ),
    ),
  );
}

/// ConferenceTournament: the user's conference bracket (First Round, Quarterfinals, Semifinals, Final).
class ConferenceTournamentScreen extends StatelessWidget {
  const ConferenceTournamentScreen({super.key});

  /// Display slot of a game in each round, by the home school's seed (the original's literal maps),
  /// so games appear in bracket order: 1v16, 8v9, 4v13, 5v12, 3v14, 6v11, 2v15, 7v10.
  static const _slots = [
    {1: 1, 2: 7, 3: 5, 4: 3, 5: 4, 6: 6, 7: 8, 8: 2, 9: 2, 10: 8, 11: 6, 12: 4, 13: 3, 14: 5, 15: 7, 16: 1},
    {1: 1, 2: 4, 3: 3, 4: 2, 5: 2, 6: 3, 7: 4, 8: 1, 9: 1, 10: 4, 11: 3, 12: 2, 13: 2, 14: 3, 15: 4, 16: 1},
    {1: 1, 2: 2, 3: 2, 4: 1, 5: 1, 6: 2, 7: 2, 8: 1, 9: 1, 10: 2, 11: 2, 12: 1, 13: 1, 14: 2, 15: 2, 16: 1},
  ];

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    return _bracketScaffold(
      context,
      _Bracket(
        title: 'Conference Tournament',
        tabs: const ['First Round', 'Quarterfinals', 'Semifinals', 'Final'],
        firstWeek: regularSeasonFinaleWeek + 1,
        rounds: league.conferenceTournament[league.userSchool.conference] ?? const [],
        gameTitle: (r, _) => conferenceRoundTitle(r),
        futureTitle: (r, _) => conferenceRoundTitle(r),
        seedOf: (s) => s.conferenceRanking,
        order: (round, games) {
          if (round >= 4) return games;
          final slot = _slots[round - 1];
          return [...games]..sort((a, b) => slot[a.home.conferenceRanking]!.compareTo(slot[b.home.conferenceRanking]!));
        },
      ),
    );
  }
}

/// Tournament: the national bracket, games in id order with their region titles.
class NationalTournamentScreen extends StatelessWidget {
  const NationalTournamentScreen({super.key});

  /// tournamentFutureGameTitle: the region of the n-th (1-based) placeholder game in a round.
  static String futureTitle(int round, int n) {
    const names = {
      1: 'Round 1',
      2: 'Round 2',
      3: 'Super Sixteen',
      4: 'Excellent Eight',
      5: 'Finishing Four',
      6: 'Terrific Two',
    };
    String region = '';
    if (round >= 2 && round <= 4) {
      final per = 1 << (4 - round); // games per region in this round
      region = const ['North', 'East', 'South', 'West'][((n - 1) ~/ per).clamp(0, 3)];
    } else if (round == 5) {
      region = n == 1
          ? 'North vs. West'
          : n == 2
          ? 'South vs. East'
          : '';
    }
    return '${region.isNotEmpty ? '$region ' : ''}${names[round]}';
  }

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    return _bracketScaffold(
      context,
      _Bracket(
          title: 'National Tournament',
          tabs: const [
            'First Round',
            'Second Round',
            'Super Sixteen',
            'Excellent Eight',
            'Finishing Four',
            'Terrific Two',
          ],
          firstWeek: conferenceChampionshipWeek + 1,
          rounds: league.nationalTournament,
          gameTitle: League.nationalGameTitle,
          futureTitle: futureTitle,
          seedOf: (s) => s.seed,
        )
        ..preTabs = [
          if (league.firstFour.isNotEmpty)
            (
              'First Four',
              ListView(
                children: [
                  for (final m in league.firstFour)
                    _GameCard(
                      title: 'First Four · ${m.home.seed} seed',
                      week: conferenceChampionshipWeek + 1,
                      matchup: m,
                      seedOf: (s) => s.seed,
                      firstFour: true,
                    ),
                ],
              ),
            ),
        ],
    );
  }
}

/// The NIT (league/nit.dart; not in the original), laid out like the other brackets: one tab per round,
/// each game titled with its bracket ("Durham Bracket · First Round"); NIT seeds. While the user's school
/// can still turn its bid down, round 1 opens with the invitation and a Decline button.
class NitScreen extends StatefulWidget {
  const NitScreen({super.key});

  @override
  State<NitScreen> createState() => _NitScreenState();
}

class _NitScreenState extends State<NitScreen> {
  Future<void> _decline() async {
    final league = context.app.league!;
    final style = context.style;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        title: Text('Decline the NIT?', style: style.bold(size: 20)),
        content: Text(
          'Your season ends now, and the next school in line takes your place.',
          style: style.plain(color: style.textColor, size: 16),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep Playing')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Decline')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    league.declineNit();
    context.app.leagueChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    final style = context.style;
    final perRound = [for (var r = 1; r <= league.nitRounds; r++) league.nitSize >> r];
    String bracketOf(int round, int index) {
      final games = perRound[round - 1];
      if (games < 4) return '';
      return '${league.nitBracketName(index ~/ (games ~/ 4))} · ';
    }

    return _bracketScaffold(
      context,
      _Bracket(
        title: 'NIT',
        tabs: league.nitRoundNames,
        firstWeek: Nit.firstWeek,
        rounds: league.nit,
        gameTitle: (r, i) => '${bracketOf(r, i)}${league.nitRoundName(r)}',
        futureTitle: (r, n) => '${bracketOf(r, n - 1)}${league.nitRoundName(r)}',
        seedOf: (s) => league.nitSeeds[s.id] ?? 0,
        futureGames: (r) => perRound[r - 1],
        header: league.canDeclineNit
            ? Card(
                color: style.frontColor,
                elevation: 6,
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                child: ListTile(
                  title: Text(
                    "You're in as a ${league.nitSeeds[league.userSchoolId]} seed",
                    style: style.bold(size: 16),
                  ),
                  subtitle: Text('You can turn the bid down before your first game.', style: style.plain(size: 14)),
                  trailing: TextButton(onPressed: _decline, child: const Text('Decline')),
                ),
              )
            : null,
      ),
    );
  }
}

/// A mid-season tournament's bracket (league/midseason.dart), laid out like the other brackets: one tab
/// per round (Quarterfinals, Semifinals, Final Round), four games each; seeds are the field's.
class EventBracketScreen extends StatelessWidget {
  const EventBracketScreen({super.key, required this.event});
  final MidseasonEvent event;

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    final rounds = <List<Matchup>>[];
    for (var r = 1; r <= MidseasonEvents.rounds; r++) {
      final games = league.eventRound(event, r);
      if (games == null) break;
      rounds.add(games);
    }
    return _bracketScaffold(
      context,
      _Bracket(
        title: event.name,
        tabs: const ['Quarterfinals', 'Semifinals', 'Final Round'],
        firstWeek: MidseasonEvents.firstWeek,
        rounds: rounds,
        gameTitle: MidseasonEvents.gameLabel,
        futureTitle: (r, i) => MidseasonEvents.gameLabel(r, i - 1),
        seedOf: (s) => event.field.indexOf(s.id) + 1,
        futureGames: (_) => 4,
      ),
    );
  }
}

String conferenceRoundTitle(int round) =>
    const {1: 'First Round', 2: 'Quarterfinal', 3: 'Semifinal', 4: 'Final'}[round]!;

/// _buildConferenceTournamentRow: round title, a box score button once played, then both schools
/// (seed, name and the score, or the season record before the game) with "F" / "F/OT" beside them.
class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.title,
    required this.week,
    required this.matchup,
    required this.seedOf,
    this.firstFour = false,
  });
  final String title;
  final int week;
  final Matchup matchup;
  final int Function(School) seedOf;

  /// A First Four game (played in week 35 before the First Round, whose games share the week).
  final bool firstFour;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    PlayedGame? find() => firstFour ? league.firstFourGame(matchup) : league.playedGame(matchup.home.id, week);
    final g = find();
    // this card's game can be played now: a First Four game while the First Four is on, any other game
    // of the current week after it
    final playable = week == league.userWeek && league.canSimWeek && firstFour == league.firstFourPending;

    Widget row(School s, int? points) {
      // a First Round slot still waiting on its First Four game: "Albany / Utah Tech"
      final pair = !firstFour && league.firstFourPending ? league.firstFourOf(s.id) : null;
      final won = g != null && g.wonBy(s.id);
      final lost = g != null && !won;
      final mine = s.id == league.userSchoolId;
      final nameStyle = (won ? style.bold(size: 17) : style.plain(color: style.textColor, size: 17)).copyWith(
        color: mine ? schoolPrimary(s) : null,
      );
      return ListTile(
        dense: true,
        leading: SchoolAvatar(s, size: 36, eliminated: lost),
        // "(1) Radnor"
        title: Text(
          '(${seedOf(s)}) ${pair == null ? s.school : '${pair.home.school} / ${pair.away.school}'}',
          overflow: TextOverflow.ellipsis,
          style: nameStyle,
        ),
        trailing: Text(
          points != null ? '$points' : s.record,
          style: won ? style.bold(size: 17) : style.plain(color: style.textColor, size: 17),
        ),
        onTap: () => openSchool(context, s),
      );
    }

    final r = g?.result;
    final ot = r?.overtimes ?? 0;
    return Card(
      color: style.frontColor,
      elevation: 6,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Column(
        children: [
          ListTile(
            dense: true,
            title: Text(title, style: style.plain(size: 15)),
            trailing: g == null
                ? (playable
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Preview Game',
                              icon: Icon(Icons.preview, color: style.greyText),
                              onPressed: () => openPreview(context, matchup.home, matchup.away, week),
                            ),
                            if (matchup.home.id != league.userSchoolId && matchup.away.id != league.userSchoolId)
                              IconButton(
                                tooltip: 'Watch Game Live',
                                icon: Icon(Icons.live_tv, color: style.greyText),
                                onPressed: () {
                                  league.playGame(matchup, live: true);
                                  final played = find()!;
                                  context.app.leagueChanged();
                                  Navigator.of(
                                    context,
                                  ).push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: played, live: true)));
                                },
                              ),
                          ],
                        )
                      : null)
                : IconButton(
                    tooltip: 'View Box Score',
                    icon: Icon(Icons.assessment, color: style.greyText),
                    onPressed: () => openGame(context, g),
                  ),
          ),
          Row(
            children: [
              Expanded(child: Column(children: [row(matchup.home, r?.homeScore), row(matchup.away, r?.awayScore)])),
              if (g != null)
                SizedBox(
                  width: 56,
                  child: Center(
                    child: Text(
                      'F${ot == 0
                          ? ''
                          : ot == 1
                          ? '/OT'
                          : '/${ot}OT'}',
                      style: style.plain(size: 15),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FutureGameCard extends StatelessWidget {
  const _FutureGameCard({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    Widget tbd() => ListTile(
      dense: true,
      leading: const CircleAvatar(radius: 18, backgroundColor: Colors.grey, child: Text('')),
      title: Text('--', style: style.bold(size: 17)),
    );
    return Card(
      color: style.frontColor,
      elevation: 6,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Column(
        children: [
          ListTile(dense: true, title: Text(title, style: style.plain(size: 15))),
          tbd(),
          tbd(),
        ],
      ),
    );
  }
}
