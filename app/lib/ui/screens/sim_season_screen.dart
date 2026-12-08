import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../league/selection.dart';
import '../app_state.dart';
import '../style.dart';
import '../../util/app_log.dart';
import 'box_score_screen.dart';
import 'dashboard_tabs.dart' show tournamentSeed;

/// LoadingSimWeek with simSeason / simRegularSeason set (Settings > Sim Season / Sim Regular Season):
/// simulates week after week, through the regular season (and with [wholeSeason] the conference and
/// national tournaments), with a cancel button ("Cancelling Simulation..."). Not in the original: each
/// week's result for the user's school is listed as it is played, with the running record and any
/// tournament champions; when it is done it returns to the dashboard, as the original did.
class SimSeasonScreen extends StatefulWidget {
  const SimSeasonScreen({super.key, required this.wholeSeason, this.untilWeek, this.label});
  final bool wholeSeason;

  /// Stop before this week's games (not in the original): the mid-season tournament, the end of it,
  /// conference play. Overrides [wholeSeason].
  final int? untilWeek;

  /// What the log calls this simulation (default: Season / Regular Season).
  final String? label;

  /// Pause after each week so its result can be read.
  static const weekPause = Duration(milliseconds: 180);

  @override
  State<SimSeasonScreen> createState() => _SimSeasonScreenState();
}

class _SimSeasonScreenState extends State<SimSeasonScreen> {
  bool _stop = false;
  bool _done = false;

  /// (week, the user's game that week or null for a bye / no game).
  final List<(int, PlayedGame?)> _results = [];
  final List<NewsStory> _champions = [];
  final _scroll = ScrollController();

  bool _more(League l) => switch (widget.untilWeek) {
    final until? => l.canSimWeek && l.userWeek < until,
    null => widget.wholeSeason ? l.canSimWeek : l.userWeek <= regularSeasonFinaleWeek,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final app = context.app;
    final league = app.league!;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    appLog.step(
      'Sim ${widget.label ?? (widget.wholeSeason ? 'Season' : 'Regular Season')} from ${weekName(league.userWeek)}',
    );
    while (mounted && !_stop && _more(league)) {
      final week = league.userWeek;
      final newsBefore = league.news.length;
      try {
        league.simWeek();
      } on Object catch (e, st) {
        appLog.error(e, st, context: 'Sim season, ${weekName(week)}');
        _stop = true;
        break;
      }
      final g = league.playedGame(league.userSchoolId, week);
      // after the regular season only the weeks the user plays are listed
      if (g != null || week <= regularSeasonFinaleWeek) _results.add((week, g));
      _champions.addAll(league.news.skip(newsBefore).where((n) => n.tournament != null));
      appLog.step('Simmed ${weekName(week)}');
      if (!mounted) return;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
      await Future<void>.delayed(SimSeasonScreen.weekPause);
    }
    await app.save();
    if (!mounted) return;
    app.leagueChanged(save: false);
    _done = true;
    // goHome: straight back to the dashboard once the simulation is done
    _continue();
  }

  /// goHome: back to the dashboard.
  void _continue() => Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchoolId;
    final wins = _results.where((e) => e.$2?.wonBy(me) ?? false).length;
    final losses = _results.where((e) => e.$2 != null && !e.$2!.wonBy(me)).length;
    final title = _done
        ? (_stop ? 'Simulation Stopped' : 'Simulation Complete')
        : _stop
        ? 'Cancelling Simulation...'
        : 'Simulating Season...';

    Widget resultRow(int week, PlayedGame? g) {
      if (g == null) {
        return ListTile(
          dense: true,
          leading: SizedBox(width: 92, child: Text(weekName(week), style: style.plain(size: 14))),
          title: Text('Bye', style: style.plain(color: style.greyText, size: 15)),
        );
      }
      final r = g.result;
      final home = r.home.id == me;
      final opp = home ? r.away : r.home;
      final mine = home ? r.homeScore : r.awayScore, theirs = home ? r.awayScore : r.homeScore;
      final won = g.wonBy(me);
      final seed = tournamentSeed(league, opp, week);
      final ot = r.overtimes == 0 ? '' : (r.overtimes == 1 ? ' OT' : ' ${r.overtimes}OT');
      return ListTile(
        dense: true,
        leading: SizedBox(width: 92, child: Text(league.playedWeekName(g), style: style.plain(size: 14))),
        title: Text(
          '${week > regularSeasonFinaleWeek ? 'vs' : (home ? 'vs' : '@')} ${seed == null ? '' : '($seed) '}${opp.school}',
          overflow: TextOverflow.ellipsis,
          style: style.plain(color: style.textColor, size: 15),
        ),
        trailing: Text(
          '${won ? 'W' : 'L'} $mine-$theirs$ot',
          style: style.bold(size: 15, color: won ? Colors.green : Colors.red),
        ),
        onTap: _done
            ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: g)))
            : null,
      );
    }

    return PopScope(
      canPop: _done,
      child: Scaffold(
        backgroundColor: style.backColor,
        body: SafeArea(
          child: Column(
            children: [
              Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                    child: Column(
                      children: [
                        if (!_done)
                          const SizedBox(
                            width: 36,
                            height: 36,
                            child: CircularProgressIndicator(color: OriginalStyle.cdPrimary),
                          )
                        else
                          Icon(
                            Icons.check_circle,
                            size: 36,
                            color: schoolColorSensitive(league.userSchool, dark: style.dark),
                          ),
                        const SizedBox(height: 12),
                        Text(title, textAlign: TextAlign.center, style: style.plain(size: 17)),
                        const SizedBox(height: 4),
                        Text(
                          _done
                              ? '${league.userSchool.school} · $wins-$losses'
                              : '${weekName(league.userWeek)} - ${league.seasonYear} · $wins-$losses',
                          textAlign: TextAlign.center,
                          style: style.plain(color: style.greyText, size: 15),
                        ),
                      ],
                    ),
                  ),
                  if (!_done)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton(
                        tooltip: 'Cancel Simulation',
                        icon: Icon(Icons.close, color: style.greyText),
                        onPressed: _stop ? null : () => setState(() => _stop = true),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    style.section(children: [for (final (w, g) in _results) resultRow(w, g)]),
                    if (_champions.isNotEmpty)
                      style.section(
                        title: 'Champions',
                        children: [
                          for (final n in _champions)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.emoji_events),
                              title: Text(n.story, style: style.plain(color: style.textColor, size: 15)),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
