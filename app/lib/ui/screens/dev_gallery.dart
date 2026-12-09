import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../../data/game_data.dart';
import '../../league/carousel.dart';
import '../../league/league.dart';
import '../../league/offseason.dart';
import '../../league/recruiting.dart';
import '../app_state.dart';
import 'about_screen.dart';
import 'awards_screen.dart';
import 'box_score_screen.dart';
import 'carousel_screen.dart';
import 'choose_school_screen.dart';
import 'coach_page.dart';
import 'conference_page.dart';
import 'conference_tournament_screen.dart';
import 'custom_schedule_screen.dart';
import 'edit_screens.dart';
import 'game_options_screen.dart';
import 'game_preview_screen.dart';
import 'history_screen.dart';
import 'load_game_screen.dart';
import 'loading_sim_screen.dart';
import 'new_coach_screen.dart';
import 'offseason_screens.dart';
import 'player_page.dart';
import 'rankings_screen.dart';
import 'recruit_page.dart';
import 'recruiting_screen.dart';
import 'school_page.dart';
import 'shell.dart';
import 'sim_season_screen.dart';
import 'statistics_screen.dart';
import 'story_screen.dart';
import 'strategy_screen.dart';

/// The league state a screen needs.
enum _Stage {
  none('No league'),
  inSeason('Season, week 11'),
  conferenceTournament('Conference tournament'),
  firstFour('First Four (week 35, still to play; you coach a First Four school)'),
  nationalTournament('National tournament'),
  coachProgress('Offseason: Upgrade Coach (42)'),
  carousel('Offseason: carousel (43)'),
  draft('Offseason: draft (44)'),
  recruiting('Offseason: recruiting (45)'),
  review('Offseason: recruiting review (48)'),
  customSchedule('Offseason: custom schedule (49)'),
  secondSeason('Season 2 with history');

  const _Stage(this.label);
  final String label;
}

class _Entry {
  const _Entry(this.name, this.stage, this.build);
  final String name;
  final _Stage stage;
  final Widget Function(League? l) build;
}

final _setup = UserCoachSetup(firstname: 'Dev', lastname: 'Coach', appearance: '1_3_1_0');

final _entries = <_Entry>[
  _Entry('About', _Stage.none, (_) => const AboutScreen()),
  _Entry('Load Game', _Stage.none, (_) => const LoadGameScreen()),
  _Entry('New Coach', _Stage.none, (_) => const NewCoachScreen()),
  _Entry('Game Options', _Stage.none, (_) => GameOptionsScreen(coach: _setup)),
  _Entry('Choose School', _Stage.none, (_) => ChooseSchoolScreen(coach: _setup, options: const GameOptions())),
  _Entry('Dashboard (Shell)', _Stage.inSeason, (_) => const Shell()),
  _Entry('School page', _Stage.inSeason, (l) => SchoolPage(school: l!.userSchool)),
  _Entry('Player page', _Stage.inSeason, (l) {
    final p = (l!.rosters[l.userSchoolId]!.toList()..sort((a, b) => b.overall.compareTo(a.overall))).first;
    return PlayerScreen(player: p, school: l.userSchool);
  }),
  _Entry('Coach page', _Stage.inSeason, (l) => CoachPage(coach: l!.userCoach)),
  _Entry('Conference page', _Stage.inSeason, (l) => ConferencePage(conference: l!.userSchool.conference)),
  _Entry('Rankings', _Stage.inSeason, (_) => const RankingsScreen()),
  _Entry('Statistics', _Stage.inSeason, (_) => const StatisticsScreen()),
  _Entry('Strategy', _Stage.inSeason, (_) => const StrategyScreen()),
  _Entry('Settings', _Stage.inSeason, (_) => const SettingsPage()),
  _Entry('Sim Season', _Stage.inSeason, (_) => const SimSeasonScreen(wholeSeason: false)),
  _Entry('Box Score', _Stage.inSeason, (l) => BoxScoreScreen(game: l!.seasonGames(l.userSchoolId).last)),
  _Entry('Story (last game)', _Stage.inSeason, (l) {
    final n = l!.news.lastWhere((n) => n.game != null, orElse: () => l.news.last);
    return StoryScreen(story: n);
  }),
  _Entry('Game Preview', _Stage.inSeason, (l) {
    final m = l!.scheduledGame(l.userSchoolId, l.userWeek)!;
    return GamePreviewScreen(home: m.home, away: m.away, week: l.userWeek);
  }),
  _Entry('Edit School', _Stage.inSeason, (l) => EditSchoolScreen(school: l!.userSchool)),
  _Entry('Edit Conference', _Stage.inSeason, (l) => EditConferenceScreen(conference: l!.userSchool.conference)),
  _Entry(
    'Edit Player',
    _Stage.inSeason,
    (l) => Scaffold(
      body: Center(child: EditPlayerDialog(player: l!.rosters[l.userSchoolId]!.first)),
    ),
  ),
  _Entry('Conference Tournament', _Stage.conferenceTournament, (_) => const ConferenceTournamentScreen()),
  _Entry('First Four (bracket)', _Stage.firstFour, (_) => const NationalTournamentScreen()),
  _Entry('First Four (dashboard)', _Stage.firstFour, (_) => const Shell()),
  _Entry('National Tournament', _Stage.nationalTournament, (_) => const NationalTournamentScreen()),
  _Entry('NIT', _Stage.nationalTournament, (_) => const NitScreen()),
  _Entry('Awards', _Stage.nationalTournament, (_) => const AwardsScreen()),
  _Entry('Upgrade Coach', _Stage.coachProgress, (_) => const CoachProgressScreen()),
  _Entry('Available Jobs (carousel)', _Stage.carousel, (_) => const CarouselScreen()),
  _Entry('Draft Results', _Stage.draft, (_) => const DraftResultsScreen()),
  _Entry('Player Progress (training)', _Stage.draft, (_) => const TrainingScreen()),
  _Entry('Recruiting', _Stage.recruiting, (_) => const RecruitingScreen()),
  _Entry('Recruit page', _Stage.recruiting, (l) {
    final r = (l!.uncommittedRecruits.toList()..sort((a, b) => a.natrank.compareTo(b.natrank))).first;
    return RecruitPage(recruit: r);
  }),
  _Entry('Recruiting review', _Stage.review, (_) => const RecruitingScreen()),
  _Entry('Custom Schedule', _Stage.customSchedule, (_) => const CustomScheduleScreen()),
  _Entry('History', _Stage.secondSeason, (_) => const HistoryScreen()),
  _Entry('School page (with history)', _Stage.secondSeason, (l) => SchoolPage(school: l!.userSchool)),
  _Entry('Player page (with history)', _Stage.secondSeason, (l) {
    final p = l!.rosters[l.userSchoolId]!.firstWhere((p) => p.carg > 0, orElse: () => l.rosters[l.userSchoolId]!.first);
    return PlayerScreen(player: p, school: l.userSchool);
  }),
  _Entry('Coach page (with history)', _Stage.secondSeason, (l) => CoachPage(coach: l!.userCoach)),
];

/// Builds a league at [stage] (fixed seed, user school 0, Auto Upgrade off).
League _leagueAt(GameData data, _Stage stage) {
  final l = League.create(data, userSchoolId: 0, seed: 20261204, coach: _setup);
  void simTo(int week) {
    while (l.userWeek < week && l.canSimWeek) {
      l.simWeek();
    }
  }

  void finishSeason() {
    while (l.canSimWeek) {
      l.simWeek();
    }
  }

  switch (stage) {
    case _Stage.none:
      break;
    case _Stage.inSeason:
      simTo(11);
    case _Stage.conferenceTournament:
      simTo(32);
    case _Stage.firstFour:
      simTo(35);
      // take over a First Four school, so the dashboard shows the user's own play-in game
      final ff = l.firstFour.lastOrNull;
      if (ff != null && l.firstFourOf(l.userSchoolId) == null) {
        l.userCoach.userCoach = 0;
        l.userSchoolId = ff.home.id;
        final c = l.coachBySchool[ff.home.id]!..userCoach = 1;
        l.userCoachIds.add(c.id);
      }
    case _Stage.nationalTournament:
      simTo(36);
    case _Stage.coachProgress:
      finishSeason();
      l.offseasonRecords();
    case _Stage.carousel:
      finishSeason();
      l
        ..offseasonRecords()
        ..offseasonCoaches();
    case _Stage.draft:
      finishSeason();
      l
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel();
    case _Stage.recruiting || _Stage.review || _Stage.customSchedule || _Stage.secondSeason:
      finishSeason();
      l
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel()
        ..offseasonPlayers();
      if (stage == _Stage.recruiting) break;
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      if (stage == _Stage.review) break;
      l.coachRecruitingUpdate();
      if (stage == _Stage.customSchedule) break;
      l.newSeason();
      simTo(6);
  }
  return l;
}

/// The app's navigator (the gallery's way back works from above it).
final appNavigatorKey = GlobalKey<NavigatorState>();

const devGalleryRoute = 'devGallery';

void openDevGallery(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute(
    settings: const RouteSettings(name: devGalleryRoute),
    builder: (_) => const DevGalleryScreen(),
  ),
);

/// While a gallery league is loaded: a small "Gallery" button over every screen that returns to the
/// gallery, whatever the screen allows (offseason screens block Back, Continue replaces screens).
class DevGalleryReturn extends StatelessWidget {
  const DevGalleryReturn({super.key, required this.child});
  final Widget child;

  static void back() {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    var found = false;
    nav.popUntil((r) {
      if (r.settings.name == devGalleryRoute) found = true;
      return found || r.isFirst;
    });
    if (!found) {
      nav.push(
        MaterialPageRoute(
          settings: const RouteSettings(name: devGalleryRoute),
          builder: (_) => const DevGalleryScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned(
          left: 12,
          bottom: 28,
          child: SafeArea(
            child: Material(
              color: Colors.black.withValues(alpha: 0.65),
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: back,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.grid_view, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text('Gallery', style: TextStyle(color: Colors.white, fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Debug builds only: every screen of the app, each opened on a throwaway league in the state it needs.
/// Nothing is saved while the gallery's league is loaded.
class DevGalleryScreen extends StatelessWidget {
  const DevGalleryScreen({super.key});

  static bool get available => kDebugMode;

  Future<void> _open(BuildContext context, _Entry e) async {
    final app = context.app;
    final nav = Navigator.of(context);
    if (e.stage == _Stage.none) {
      nav.push(MaterialPageRoute(builder: (_) => e.build(null)));
      return;
    }
    final data = await app.loadData();
    late League league;
    await nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Building ${e.stage.label}...',
          minimumDisplay: Duration.zero,
          work: () => league = _leagueAt(data, e.stage),
        ),
      ),
    );
    app
      ..sandbox = true
      ..startLeague(league);
    league.saveId = null;
    await nav.push(MaterialPageRoute(builder: (_) => e.build(league)));
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final app = context.app;
    final byStage = <_Stage, List<_Entry>>{};
    for (final e in _entries) {
      byStage.putIfAbsent(e.stage, () => []).add(e);
    }
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && app.sandbox) {
          app.closeLeague();
          app.sandbox = false;
        }
      },
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text('Screen Gallery (dev)', style: style.plain(color: style.textColor, size: 22)),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Debug builds only. Each screen opens on a fresh league in the state it needs (building a '
                'late-season or offseason league takes a few seconds). Nothing is saved.',
                style: style.plain(color: style.greyText, size: 14),
              ),
            ),
            for (final stage in _Stage.values)
              if (byStage[stage] != null)
                style.section(
                  title: stage.label,
                  children: [
                    for (final e in byStage[stage]!)
                      ListTile(
                        dense: true,
                        title: Text(e.name, style: style.plain(color: style.textColor, size: 16)),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(context, e),
                      ),
                  ],
                ),
          ],
        ),
      ),
    );
  }
}
