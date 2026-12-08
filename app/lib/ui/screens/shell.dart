import 'package:material_ui/material_ui.dart';

import 'school_page.dart';
import 'statistics_screen.dart';
import 'history_screen.dart';
import 'awards_screen.dart';
import '../../league/league.dart';
import '../../league/midseason.dart';
import '../app_state.dart';
import '../style.dart';
import '../../util/app_log.dart';
import 'box_score_screen.dart';
import 'conference_invitation_screen.dart';
import 'conference_tournament_screen.dart';
import 'dashboard_tabs.dart';
import 'loading_sim_screen.dart';
import 'midseason_screen.dart';
import 'offseason_screens.dart';
import 'rankings_screen.dart';
import 'rivalries_screen.dart';
import 'settings_screen.dart';
import 'sim_season_screen.dart';
import 'strategy_screen.dart';

/// DashboardState.build: drawer, "Week N - YYYY" app bar, five pages (Roster, Schedule, Dashboard,
/// News, Search) on a bottom navigation bar, and the Play Game / Sim Game buttons.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static const _tabs = [
    ('Roster', Icons.people),
    ('Schedule', Icons.calendar_month),
    ('Dashboard', Icons.dashboard),
    ('News', Icons.new_releases),
    ('Search', Icons.search),
  ];
  final _pages = PageController(initialPage: 2);
  int _index = 2;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _openWaitingInvitation());
  }

  /// A conference invitation waiting for an answer (e.g. the app closed on it) opens on its own, once the
  /// dashboard is on top (not while Load Game's loading screen is still closing over it).
  Future<void> _openWaitingInvitation() async {
    for (var tries = 0; tries < 100; tries++) {
      if (!mounted || context.app.league?.conferenceInvitation == null) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConferenceInvitationScreen()));
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  void _go(int i) {
    setState(() => _index = i);
    _pages.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
  }

  /// Play Game (live) / Sim Game / Sim Round: one week. Sim Tournament ([all]): the rest of the
  /// conference tournament (simConferenceTournamentEnd).
  Future<void> _sim({required bool live, bool all = false}) async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final week = league.userWeek;
    final firstFour = league.firstFourPending;
    appLog.step(
      '${live ? 'Play' : (all ? 'Sim tournament' : 'Sim')} ${league.currentWeekName} (season ${league.userSeason})',
    );
    if (live) {
      // the dashboard must not show the result before the live game plays out: open the game first and
      // only refresh the league (and autosave) once the user leaves it
      league.simWeek(liveUserGame: true);
      final mine = league.firstFourOf(league.userSchoolId);
      final g = firstFour && mine != null ? league.firstFourGame(mine) : league.playedGame(league.userSchoolId, week);
      if (g != null) await nav.push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: g, live: true)));
    } else {
      // the original's loading screen (LoadingSimWeekState.progressTitle) while the week is simulated;
      // the autosave also runs behind the spinner, so the dashboard doesn't hitch afterwards
      final title = firstFour && !all
          ? 'Simulating First Four...'
          : league.inNationalTournament
          ? (all ? 'Simulating National Tournament...' : 'Simulating National Tournament Game...')
          : league.inConferenceTournament
          ? (all ? 'Simulating Conference Tournament...' : 'Simulating Conference Tournament Game...')
          : 'Simulating Game...';
      await nav.push(
        MaterialPageRoute(
          builder: (_) => LoadingSimScreen(
            title: title,
            work: () async {
              all ? league.simTournamentToEnd() : league.simWeek();
              await app.save();
            },
          ),
          fullscreenDialog: true,
        ),
      );
    }
    if (!mounted) return;
    setState(() => _busy = false);
    app.leagueChanged(save: live);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final original = style.mode == UiMode.original;

    final drawer = Drawer(
      elevation: 16,
      backgroundColor: style.backColor,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            // pages(): Dashboard, School, Strategy, Statistics, Rankings, News, the tournament (Conference in
            // weeks 31-34, National from 35), History, Rivalries (not in the original), Awards (weeks 35-41), Settings
            _navItem(Icons.dashboard, 'Dashboard', () => _go(2)),
            _navItem(Icons.school, 'School', () => _push(SchoolPage(school: league.userSchool))),
            _navItem(Icons.people, 'Strategy', () => _push(const StrategyScreen())),
            _navItem(Icons.bar_chart, 'Statistics', () => _push(const StatisticsScreen())),
            _navItem(Icons.format_list_numbered, 'Rankings', () => _push(const RankingsPage())),
            _navItem(Icons.new_releases, 'News', () => _go(3)),
            if (league.inConferenceTournament)
              _navItem(Icons.account_tree, 'Conference Tournament', () => _push(const ConferenceTournamentScreen())),
            if (league.userWeek > conferenceChampionshipWeek)
              _navItem(Icons.emoji_events, 'National Tournament', () => _push(const NationalTournamentScreen())),
            if (league.events.isNotEmpty && league.userWeek <= nationalChampionshipWeek + 1)
              _navItem(
                Icons.account_tree_outlined,
                'Mid-Season Tournaments',
                () => _push(const MidseasonEventsScreen()),
              ),
            _navItem(Icons.history, 'History', () => _push(const HistoryScreen())),
            _navItem(Icons.local_fire_department, 'Rivalries', () => _push(const RivalriesScreen())),
            if (league.userWeek > conferenceChampionshipWeek && league.userWeek < coachProgressWeek)
              _navItem(Icons.military_tech, 'Awards', () => _push(const AwardsScreen())),
            const Divider(indent: 16, endIndent: 16),
            _navItem(Icons.settings, 'Settings', () => _push(const SettingsPage())),
          ],
        ),
      ),
    );

    final appBar = AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: style.backColor,
      foregroundColor: style.greyText,
      centerTitle: true,
      title: Text(
        '${offseasonWeekTitle(league.userWeek)} - ${league.seasonYear}',
        style: style.plain(color: style.textColor, size: 22),
      ),
    );

    final body = PageView(
      controller: _pages,
      physics: const NeverScrollableScrollPhysics(),
      children: const [RosterTab(), ScheduleTab(), DashboardTab(), NewsTab(), SearchTab()],
    );

    final Widget nav = original
        ? BottomNavigationBar(
            type: BottomNavigationBarType.shifting,
            currentIndex: _index,
            elevation: 6,
            selectedItemColor: OriginalStyle.cdPrimary,
            unselectedItemColor: OriginalStyle.cdPrimary.withValues(alpha: 0.5),
            selectedLabelStyle: style.plain(color: OriginalStyle.cdPrimary, size: 14),
            onTap: _go,
            items: [
              for (final t in _tabs)
                BottomNavigationBarItem(icon: Icon(t.$2), label: t.$1, backgroundColor: style.frontColor),
            ],
          )
        : NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _go,
            destinations: [for (final t in _tabs) NavigationDestination(icon: Icon(t.$2), label: t.$1)],
          );

    Widget? fabs;
    if (league.canSimWeek) {
      Widget fab(String label, IconData icon, String tip, VoidCallback onPressed) => FloatingActionButton.extended(
        heroTag: null,
        tooltip: tip,
        backgroundColor: original ? OriginalStyle.cdPrimary : null,
        foregroundColor: original ? Colors.white : null,
        onPressed: _busy ? null : onPressed,
        icon: _busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(icon),
        label: Text(
          label,
          style: style.bold(size: 18, color: original ? Colors.white : null).copyWith(letterSpacing: 1.1),
        ),
      );
      // Sim Game with a menu (not in the original, whose Sim Season / Sim Regular Season were in Settings):
      // tap for one week, the arrow for the rest of the regular season or the whole season
      Widget simSplit({String label = 'Sim Game', String tip = 'Simulate Next Game'}) {
        final theme = Theme.of(context);
        final bg = original
            ? OriginalStyle.cdPrimary
            : (theme.floatingActionButtonTheme.backgroundColor ?? theme.colorScheme.primaryContainer);
        final fg = original
            ? Colors.white
            : (theme.floatingActionButtonTheme.foregroundColor ?? theme.colorScheme.onPrimaryContainer);
        // the menu's stops (not in the original): the user's mid-season tournament (to it / through it),
        // conference play, the rest of the regular season, the whole season
        final event = league.eventOf(league.userSchoolId);
        final eventEnd = MidseasonEvents.firstWeek + MidseasonEvents.rounds;
        // the user's first conference game, while it's still ahead
        int? conferencePlay;
        for (var w = 1; w <= regularSeasonFinaleWeek; w++) {
          final m = league.scheduledGame(league.userSchoolId, w);
          if (m != null && m.home.conference == m.away.conference) {
            if (w > league.userWeek) conferencePlay = w;
            break;
          }
        }
        final stops = <(String, Widget Function())>[
          if (event != null && league.userWeek < MidseasonEvents.firstWeek)
            (
              'Sim to ${event.name}',
              () =>
                  SimSeasonScreen(wholeSeason: false, untilWeek: MidseasonEvents.firstWeek, label: 'to ${event.name}'),
            ),
          if (event != null && league.isEventWeek(league.userWeek))
            (
              'Sim Mid-Season Tournament',
              () => SimSeasonScreen(wholeSeason: false, untilWeek: eventEnd, label: 'Mid-Season Tournament'),
            ),
          if (conferencePlay != null)
            (
              'Sim to Conference Play',
              () => SimSeasonScreen(wholeSeason: false, untilWeek: conferencePlay, label: 'to Conference Play'),
            ),
          if (league.userWeek <= regularSeasonFinaleWeek)
            ('Sim Regular Season', () => const SimSeasonScreen(wholeSeason: false)),
          ('Sim Season', () => const SimSeasonScreen(wholeSeason: true)),
        ];
        void season(int i) =>
            Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => stops[i].$2()));
        return Material(
          color: bg,
          elevation: 6,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: 56,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: tip,
                  child: InkWell(
                    onTap: _busy ? null : () => _sim(live: false),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
                      child: Row(
                        children: [
                          _busy
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                                )
                              : Icon(Icons.fast_forward, color: fg),
                          const SizedBox(width: 8),
                          Text(label, style: style.bold(size: 18, color: fg).copyWith(letterSpacing: 1.1)),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 28, color: fg.withValues(alpha: 0.4)),
                PopupMenuButton<int>(
                  tooltip: 'More Simulation',
                  enabled: !_busy,
                  icon: Icon(Icons.arrow_drop_down, color: fg),
                  onSelected: season,
                  itemBuilder: (_) => [
                    for (final (i, (label, _)) in stops.indexed) PopupMenuItem(value: i, child: Text(label)),
                  ],
                ),
              ],
            ),
          ),
        );
      }

      Widget fit(Widget w) => Flexible(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(fit: BoxFit.scaleDown, child: w),
        ),
      );
      // DashboardState.build: once the user is out of (or not in) a tournament the buttons become
      // Sim Round / Sim Tournament
      fabs = league.firstFourPending && league.firstFourOf(league.userSchoolId) == null
          // the First Four is on and the user is not in it: play it before the First Round
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                fit(simSplit(label: 'Sim First Four', tip: 'Simulate the First Four')),
                if (league.userEliminated)
                  fit(
                    fab('Sim Tournament', Icons.skip_next, 'Simulate Tournament', () => _sim(live: false, all: true)),
                  ),
              ],
            )
          : league.inTournament && league.userEliminated
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                fit(simSplit(label: 'Sim Round', tip: 'Simulate Round')),
                fit(fab('Sim Tournament', Icons.skip_next, 'Simulate Tournament', () => _sim(live: false, all: true))),
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                fit(fab('Play Game', Icons.play_arrow, 'Play Next Game', () => _sim(live: true))),
                fit(simSplit()),
              ],
            );
    }
    if (league.inOffseason) {
      // week > 40: Continue into the offseason
      fabs = FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: original ? OriginalStyle.cdPrimary : null,
        foregroundColor: original ? Colors.white : null,
        onPressed: () => continueOffseason(context),
        icon: const Icon(Icons.arrow_forward),
        label: Text('Continue', style: style.bold(size: 18, color: original ? Colors.white : null)),
      );
    }

    return TutorialOverlay(
      show: !app.tutorialSeen('dashboard'),
      title: 'Welcome to your dashboard!',
      body: 'This is the central hub of the game. You can see your record, rankings, notifications, and recent schedule. Notifications will appear periodically, indicating an important update, such as when a player is ready for training or when the national tournament bracket is released. The button(s) at the bottom of the dashboard represent your main actions for the week. To get started, you can either play a game (see the action live) or simulate a game (get it over with ASAP).',
      onOk: () => app.markTutorialSeen('dashboard'),
      child: Scaffold(
        backgroundColor: style.backColor,
        drawer: drawer,
        appBar: appBar,
        body: body,
        bottomNavigationBar: nav,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: fabs,
      ),
    );
  }

  Widget _navItem(IconData icon, String label, VoidCallback onTap) {
    final style = context.style;
    return ListTile(
      leading: Icon(icon, color: style.textColor.withValues(alpha: 0.85)),
      title: Text(label, style: style.bold(size: 17)),
      onTap: () {
        Navigator.of(context).pop();
        onTap();
      },
    );
  }

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

/// Pushed pages reuse the dashboard's plain app bar.
PreferredSizeWidget plainAppBar(BuildContext context, String title, {List<Widget>? actions}) {
  final style = context.style;
  return AppBar(
    actions: actions,
    elevation: 0,
    scrolledUnderElevation: 0,
    backgroundColor: style.backColor,
    foregroundColor: style.greyText,
    centerTitle: true,
    title: Text(title, style: style.plain(color: style.textColor, size: 22)),
  );
}

class RankingsPage extends StatelessWidget {
  const RankingsPage({super.key});
  @override
  Widget build(BuildContext context) => const RankingsScreen();
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.style.backColor,
    appBar: plainAppBar(context, 'Settings'),
    body: const SettingsScreen(),
  );
}
