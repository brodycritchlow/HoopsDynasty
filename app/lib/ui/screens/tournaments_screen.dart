import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../league/midseason.dart';
import '../../league/nit.dart';
import '../../league/selection.dart';
import '../app_state.dart';
import 'conference_tournament_screen.dart';
import 'midseason_screen.dart';
import 'shell.dart' show plainAppBar;

/// Tournaments (not in the original, whose menu listed each tournament while it was on): every
/// tournament of the season in one place, each with where the user's school stands in it. One not set yet
/// says when it comes and can't be opened.
class TournamentsScreen extends StatelessWidget {
  const TournamentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchool;
    final week = league.userWeek;

    // the user's games in [weeks] that [isIn] says belong to the tournament
    List<PlayedGame> mine(Iterable<int> weeks, bool Function(PlayedGame) isIn) => [
      for (final w in weeks)
        if (league.playedGame(me.id, w) case final g? when isIn(g)) g,
    ];
    String finish(List<PlayedGame> games, String Function(PlayedGame) round, {required bool lastRound}) {
      final last = games.last;
      if (!last.wonBy(me.id)) return 'Out in the ${round(last)}';
      return lastRound ? 'Champions' : 'Won in the ${round(last)}';
    }

    // ---- mid-season
    final event = league.eventOf(me.id);
    final placing = event == null ? null : league.eventPlacing(event);
    final midseason = league.events.isEmpty
        ? null
        : event == null
        ? '${league.events.length} events · Weeks 5-7'
        : placing != null
        ? '${event.name} · ${_ordinal(placing.indexOf(me.id) + 1)}'
        : '${event.name} · Weeks 5-7';

    // ---- conference
    final confRounds = league.conferenceTournament[me.conference];
    String conference;
    if (confRounds == null || confRounds.isEmpty) {
      conference = 'After the regular season';
    } else {
      final games = mine([
        for (var w = regularSeasonFinaleWeek + 1; w <= conferenceChampionshipWeek; w++) w,
      ], (g) => g.week <= conferenceChampionshipWeek);
      final seed = '${me.conferenceRanking} seed';
      conference = games.isEmpty
          ? '$seed · ${league.scheduledGame(me.id, week) == null ? 'Bye' : conferenceRoundTitle(week - regularSeasonFinaleWeek)}'
          : (games.last.wonBy(me.id) && week <= conferenceChampionshipWeek
                ? '$seed · ${conferenceRoundTitle(week - regularSeasonFinaleWeek)}'
                : finish(
                    games,
                    (g) => conferenceRoundTitle(g.week - regularSeasonFinaleWeek),
                    lastRound: games.last.week == conferenceChampionshipWeek,
                  ));
    }

    // ---- national
    String national;
    if (week <= conferenceChampionshipWeek) {
      final p = league.projectedSeed(me);
      national = p.seed == null ? 'Projected: ${p.label}' : 'Projected: ${p.label} seed';
    } else if (me.seed == 0) {
      national = 'No bid';
    } else {
      final games = mine([
        for (var w = conferenceChampionshipWeek + 1; w <= nationalChampionshipWeek; w++) w,
      ], (g) => g.week > conferenceChampionshipWeek && !league.isNitGame(g));
      final ff = league.firstFourOf(me.id);
      final ffGame = ff == null ? null : league.firstFourGame(ff);
      final all = [?ffGame, ...games.where((g) => g != ffGame)];
      national = all.isEmpty || (all.last.wonBy(me.id) && league.inNationalTournament)
          ? '${me.seed} seed · ${league.currentWeekName}'
          : finish(
              all,
              (g) => league.playedWeekName(g).replaceFirst('National ', ''),
              lastRound: all.last.week == nationalChampionshipWeek,
            );
    }

    // ---- NIT
    String? nit;
    if (league.nit.isNotEmpty) {
      if (!league.userInNit) {
        nit = 'Not in it';
      } else {
        final games = mine([
          for (var w = Nit.firstWeek; w < Nit.firstWeek + league.nitRounds; w++) w,
        ], league.isNitGame);
        final seed = '${league.nitSeeds[me.id]} seed';
        nit = games.isEmpty || (games.last.wonBy(me.id) && league.isNitWeek(week))
            ? '$seed · ${league.nitGameLabel(me.id, week) ?? 'NIT'}'
            : finish(games, league.playedWeekName, lastRound: games.last.week == Nit.firstWeek + league.nitRounds - 1);
      }
    }

    Widget row(IconData icon, String title, String status, Widget? page) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon, color: page == null ? style.greyText : style.textColor.withValues(alpha: 0.85)),
      title: Text(title, style: style.bold(size: 17, color: page == null ? style.greyText : null)),
      subtitle: Text(status, style: style.plain(size: 14)),
      trailing: page == null ? null : const Icon(Icons.chevron_right),
      onTap: page == null ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
    );

    return Scaffold(
      backgroundColor: style.backColor,
      appBar: plainAppBar(context, 'Tournaments'),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          style.section(
            children: [
              if (midseason != null)
                row(Icons.account_tree_outlined, 'Mid-Season Tournaments', midseason, const MidseasonEventsScreen()),
              row(
                Icons.account_tree,
                'Conference Tournament',
                conference,
                confRounds == null || confRounds.isEmpty ? null : const ConferenceTournamentScreen(),
              ),
              row(
                Icons.emoji_events,
                'National Tournament',
                national,
                week > conferenceChampionshipWeek ? const NationalTournamentScreen() : null,
              ),
              row(
                Icons.emoji_events_outlined,
                'NIT',
                nit ?? 'Selection after the conference tournaments',
                league.nit.isNotEmpty ? const NitScreen() : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _ordinal(int n) => switch (n) {
    1 => '1st',
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };
}
