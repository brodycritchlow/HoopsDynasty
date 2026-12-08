import 'package:material_ui/material_ui.dart';

import '../../league/carousel.dart';
import 'new_coach_screen.dart';
import 'custom_schedule_screen.dart';
import '../../league/league.dart';
import '../../model/player.dart';
import '../../league/investments.dart';
import '../../league/offseason.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openPlayer;
import 'loading_sim_screen.dart';
import 'carousel_screen.dart';
import 'conference_invitation_screen.dart';
import 'recruiting_screen.dart';
import 'shell.dart' show plainAppBar;
import 'transfer_screens.dart';
import '../../league/transfers.dart';

/// The dashboard's "Continue" in the offseason: runs the step for the current week behind the
/// original's loading text, then opens that week's screen.
Future<void> continueOffseason(BuildContext context) async {
  final app = context.app;
  final league = app.league!;
  final nav = Navigator.of(context);
  Future<void> loading(String title, void Function() work) => nav.push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => LoadingSimScreen(
        title: title,
        work: () async {
          work();
          await app.save();
        },
      ),
    ),
  );

  if (league.userWeek == nationalChampionshipWeek + 1) {
    await loading('Updating Records...', league.offseasonRecords); // LoadingHistoryProgress
  }
  if (league.userWeek > coachProgressWeek + 2 && league.userWeek <= 48) {
    // recruiting weeks and the review
    app.leagueChanged(save: false);
    if (!context.mounted) return;
    await nav.push(MaterialPageRoute(builder: (_) => const RecruitingScreen()));
    return;
  }
  if (league.userWeek > 48) {
    // week 49: the custom schedule, then the new season
    app.leagueChanged(save: false);
    if (!context.mounted) return;
    await nav.push(MaterialPageRoute(builder: (_) => const CustomScheduleScreen()));
    return;
  }
  app.leagueChanged(save: false);
  if (!context.mounted) return;
  // a realignment wave invited the user's school: answer before the season review
  if (league.conferenceInvitation != null) {
    await nav.push(MaterialPageRoute(builder: (_) => const ConferenceInvitationScreen()));
    if (!context.mounted || league.conferenceInvitation != null) return;
  }
  // between the draft and recruiting: retention
  if (league.inRetention) {
    await nav.push(MaterialPageRoute(builder: (_) => const RetentionScreen()));
    return;
  }
  await nav.push(
    MaterialPageRoute(
      builder: (_) => switch (league.userWeek) {
        coachProgressWeek => const CoachProgressScreen(),
        43 => const CarouselScreen(),
        _ => const DraftResultsScreen(),
      },
    ),
  );
}

/// CoachProgress (week 42): Season Review, then Upgrade Coach with the points earned this season.
class CoachProgressScreen extends StatefulWidget {
  const CoachProgressScreen({super.key});

  @override
  State<CoachProgressScreen> createState() => _CoachProgressScreenState();
}

class _CoachProgressScreenState extends State<CoachProgressScreen> {
  bool _continuing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final league = context.app.league!;
      if (!league.options.unlimitedAge && league.userCoach.age >= 75) _newCoach(reachedRetirement: true);
    });
  }

  /// _retireCoach: "Would you like to retire?", then a new coach in the same universe.
  Future<void> _confirmRetire() async {
    final style = context.style;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        content: Text(
          'Would you like to retire? Once you retire, no schools will hire you again.',
          style: style.plain(color: style.textColor, size: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: style.plain()),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Retire', style: style.bold()),
          ),
        ],
      ),
    );
    if (go == true && mounted) _newCoach();
  }

  /// newCoach(sameUniverse): create the coach, run the coaching update and open the carousel with the old
  /// coach retired and the new one looking for a job.
  void _newCoach({bool reachedRetirement = false}) {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    nav.push(
      MaterialPageRoute(
        builder: (_) => NewCoachScreen(
          reachedRetirement: reachedRetirement,
          onCreated: (setup) async {
            await nav.push(
              MaterialPageRoute(
                fullscreenDialog: true,
                builder: (_) => LoadingSimScreen(
                  title: 'Contacting Athletic Directors...',
                  work: () async {
                    league
                      ..offseasonCoaches()
                      ..retireUser(setup);
                    await app.save();
                  },
                ),
              ),
            );
            app.leagueChanged(save: false);
            nav.popUntil((r) => r.isFirst);
            nav.push(MaterialPageRoute(builder: (_) => const CarouselScreen()));
          },
        ),
      ),
    );
  }

  Future<void> _continue() async {
    if (_continuing) return;
    setState(() => _continuing = true);
    try {
      await _advance();
    } finally {
      if (mounted) setState(() => _continuing = false);
    }
  }

  Future<void> _advance() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    // warn only when the points left can still buy something (a rating under 99 or an investment)
    final c = league.userCoach;
    final spendable =
        league.userUpgradePoints > 0 &&
        ([c.off, c.def, c.dev, c.rec].any((v) => v < 99) || ProgramInvestments.all.any((i) => league.canInvest(i.key)));
    if (spendable) {
      final style = context.style;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: style.frontColor,
          content: Text(
            'Are you sure you would like to continue? You have not used all your upgrade points.',
            style: style.plain(color: style.textColor, size: 17),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: style.plain()),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Continue', style: style.bold()),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    // LoadingCoachProgress: coachUpdate, then the carousel opens
    final completed = await nav.push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Contacting Athletic Directors...',
          work: () async {
            league.offseasonCoaches();
            await app.save();
          },
        ),
      ),
    );
    if (!mounted || completed != true) return;
    app.leagueChanged(save: false);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const CarouselScreen()));
  }

  void _breakdown() {
    final style = context.style;
    final league = context.app.league!;
    final p = league.coachUpgradePoints(league.userSchool);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        title: Text('Points Available', textAlign: TextAlign.center, style: style.bold(size: 19)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            style.statRow('Win Bonus', '${p['wins']}'),
            style.statRow('Conference Bonus', '${p['conference']}'),
            style.statRow('Tournament Bonus', '${p['tournament']}'),
            style.statRow('Expectation Bonus', '${p['expectations']}'),
            style.statRow('Automatic Bonus', '${p['auto']}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('OK', style: style.bold()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final coach = league.userCoach;

    // CoachProgressState: a card per rating, the value over its name, + on the right; - on the left takes
    // back a point spent this offseason (the original had no undo)
    Widget card(Widget child, {VoidCallback? onTap}) => Card(
      color: style.frontColor,
      elevation: style.mode == UiMode.original ? 6 : 0,
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(style.mode == UiMode.original ? 8 : 14)),
      child: InkWell(onTap: onTap, child: child),
    );
    Widget upgrade(String label, String key, int value) => card(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: IconButton(
                tooltip: 'Remove $label point',
                icon: Icon(
                  Icons.remove,
                  size: 30,
                  color: (league.userUpgradeSpent[key] ?? 0) > 0 ? style.textColor : style.greyText,
                ),
                onPressed: (league.userUpgradeSpent[key] ?? 0) > 0
                    ? () => setState(() => league.refundUpgradePoint(key))
                    : null,
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Text('$value', style: style.plain(color: style.textColor, size: 17)),
                  const SizedBox(height: 4),
                  Text(label, style: style.plain(color: style.greyText, size: 16)),
                ],
              ),
            ),
            SizedBox(
              width: 56,
              child: IconButton(
                tooltip: 'Upgrade $label',
                icon: Icon(
                  Icons.add,
                  size: 30,
                  color: league.userUpgradePoints > 0 && value < 99 ? style.textColor : style.greyText,
                ),
                onPressed: league.userUpgradePoints > 0 && value < 99
                    ? () => setState(() => league.spendUpgradePoint(key))
                    : null,
              ),
            ),
          ],
        ),
      ),
    );

    // a program investment (league/investments.dart): level of max, what it does and costs
    Widget invest(Investment i) {
      final level = league.investmentLevel(i.key);
      final can = league.canInvest(i.key);
      return card(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 56,
                child: IconButton(
                  tooltip: 'Remove ${i.label}',
                  icon: Icon(Icons.remove, size: 30, color: level > 0 ? style.textColor : style.greyText),
                  onPressed: level > 0 ? () => setState(() => league.divest(i.key)) : null,
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text('$level / ${i.max}', style: style.plain(color: style.textColor, size: 17)),
                    const SizedBox(height: 4),
                    Text(i.label, style: style.plain(color: style.greyText, size: 16)),
                    Text(
                      '${i.effect} · ${i.cost} pt${i.cost == 1 ? '' : 's'}',
                      style: style.plain(color: style.greyText, size: 13),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 56,
                child: IconButton(
                  tooltip: 'Invest in ${i.label}',
                  icon: Icon(Icons.add, size: 30, color: can ? style.textColor : style.greyText),
                  onPressed: can ? () => setState(() => league.invest(i.key)) : null,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return TutorialOverlay(
      show: !app.tutorialSeen('coachProgress'),
      title: 'Upgrade your coach',
      body:
          'Here you can increase your offense, defense, player development, and recruiting skills. Press "Points '
          'Available" to see a breakdown of how you earned your upgrade points. Focusing on these areas will lead to '
          'more upgrades in future seasons. Points can also go into the program: facilities (prestige), a booster '
          'drive (NIL money), a development camp (training) and recruiting staff (budget). After 70 your ratings '
          'slowly drop with age.',
      onOk: () => app.markTutorialSeen('coachProgress'),
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: style.backColor,
          appBar: plainAppBar(
            context,
            'Upgrade Coach',
            actions: [IconButton(tooltip: 'Retire', icon: const Icon(Icons.beach_access), onPressed: _confirmRetire)],
          ),
          body: ListView(
            padding: const EdgeInsets.only(top: 6, bottom: 96),
            children: [
              card(
                ListTile(
                  title: Text('Points Available', style: style.plain(color: style.greyText, size: 18)),
                  trailing: Text('${league.userUpgradePoints}', style: style.plain(color: style.textColor, size: 18)),
                ),
                onTap: _breakdown,
              ),
              if (ProgramInvestments.ageDecline(coach.age) case final d when d > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                  child: Text(
                    'Age ${coach.age}: each rating dropped $d this year.',
                    style: style.plain(color: style.greyText, size: 14),
                  ),
                ),
              upgrade('Offense', 'off', coach.off),
              upgrade('Defense', 'def', coach.def),
              upgrade('Training', 'dev', coach.dev),
              upgrade('Recruiting', 'rec', coach.rec),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 2),
                child: Text('Program', style: style.bold(size: 17)),
              ),
              for (final i in ProgramInvestments.all) invest(i),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            backgroundColor: style.mode == UiMode.original ? OriginalStyle.cdSecondary : null,
            foregroundColor: style.mode == UiMode.original ? Colors.white : null,
            onPressed: _continuing ? null : _continue,
            icon: const Icon(Icons.arrow_forward),
            label: Text(
              'Continue',
              style: style.bold(size: 18, color: style.mode == UiMode.original ? Colors.white : null),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draft (week 44): Draft Results by round, and the user's departing players.
class DraftResultsScreen extends StatelessWidget {
  const DraftResultsScreen({super.key});

  Future<void> _continue(BuildContext context) async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    Future<void> loading(String title, void Function() work) => nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: title,
          work: () async {
            work();
            await app.save();
          },
        ),
      ),
    );
    if (league.needsTraining) {
      // DraftState.advance: with Auto Upgrade off the user trains the players first
      nav.pushReplacement(MaterialPageRoute(builder: (_) => const TrainingScreen()));
      return;
    }
    // LoadingPlayerProgress, then retention and the transfer portal before recruiting
    await loading('Training Players...', () => league.offseasonPlayers(interactive: true));
    app.leagueChanged(save: false);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const RetentionScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchoolId;

    Widget pick(int i) {
      final d = league.draft[i];
      final school = league.schoolById[d.school];
      final mine = d.school == me;
      final player =
          league.rosters[d.school]?.where((p) => p.id == d.player).firstOrNull ?? league.formerPlayers[d.player];
      return ListTile(
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 28, child: Text('${d.pick}', style: style.bold(size: 17))),
            if (player != null && school != null)
              PlayerAvatar(appearance: player.appearance, jersey: player.jersey, school: school)
            else
              const SizedBox(width: 40),
          ],
        ),
        title: Text(d.name, style: style.bold(size: 17).copyWith(color: mine ? OriginalStyle.cdPrimary : null)),
        subtitle: Text('${d.position} · ${d.grade} · ${school?.school ?? ''}', style: style.plain(size: 14)),
        trailing: SizedBox(
          width: 120,
          child: Text(
            d.team,
            textAlign: TextAlign.right,
            style: style.plain(color: style.textColor, size: 14),
          ),
        ),
      );
    }

    Widget round(int r) {
      final idx = [
        for (var i = 0; i < league.draft.length; i++)
          if (league.draft[i].round == r) i,
      ];
      return ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          style.section(children: [for (final i in idx) pick(i)]),
        ],
      );
    }

    final departing = league.departures(me);
    Widget group(String title) {
      final list = departing.where((d) => d.reason == title).toList();
      if (list.isEmpty) return const SizedBox.shrink();
      return style.section(
        title: title,
        children: [
          for (final d in list)
            ListTile(
              leading: PlayerAvatar(
                appearance: d.player.appearance,
                jersey: d.player.jersey,
                school: league.schoolById[me]!,
              ),
              title: Text(d.player.name, style: style.bold(size: 17)),
              subtitle: Text(
                '${d.player.position} · ${d.player.grade} · ${d.player.overall} OVR',
                style: style.plain(size: 14),
              ),
              onTap: () => openPlayer(context, d.player),
            ),
        ],
      );
    }

    return PopScope(
      canPop: false,
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          backgroundColor: style.backColor,
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            backgroundColor: style.backColor,
            centerTitle: true,
            title: Text('Draft Results', style: style.plain(color: style.textColor, size: 22)),
            bottom: TabBar(
              indicatorColor: style.textColor,
              labelColor: style.textColor,
              unselectedLabelColor: style.greyText,
              labelStyle: style.bold(size: 15),
              unselectedLabelStyle: style.plain(size: 15),
              tabs: const [
                Tab(text: 'Round 1'),
                Tab(text: 'Round 2'),
                Tab(text: 'Departing'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              round(1),
              round(2),
              departing.isEmpty
                  ? Center(
                      child: Text('No Departures', style: style.plain(color: style.greyText, size: 18)),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 96),
                      children: [group('Drafted'), group('Graduated')],
                    ),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            backgroundColor: style.mode == UiMode.original ? OriginalStyle.cdSecondary : null,
            foregroundColor: style.mode == UiMode.original ? Colors.white : null,
            onPressed: () => _continue(context),
            icon: const Icon(Icons.arrow_forward),
            label: Text(
              'Continue',
              style: style.bold(size: 18, color: style.mode == UiMode.original ? Colors.white : null),
            ),
          ),
        ),
      ),
    );
  }
}

/// Offseason weeks in the app bar (getOffseasonWeek's internal names are not shown in the original).
String offseasonWeekTitle(int week) => switch (week) {
  41 => 'Championship Parade',
  42 => 'Coach Progress',
  43 => 'Coaching Carousel',
  44 => 'NBA Draft',
  45 || 46 || 47 => 'Recruiting',
  48 => 'Recruiting Review',
  49 => 'Custom Schedule',
  _ => weekName(week),
};

/// PlayerProgress (Auto Upgrade off): each returning player's upgrade points, spent one rating point at a
/// time on the ten attributes; points left over are assigned automatically.
class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  static const _names = {
    'ins': 'Inside Shooting',
    'mid': 'Mid-Range Shooting',
    'tpt': 'Outside Shooting',
    'drb': 'Handling',
    'pas': 'Passing',
    'reb': 'Rebounding',
    'ped': 'Perimeter Defense',
    'ind': 'Interior Defense',
    'stl': 'Stealing',
    'blk': 'Blocking',
  };

  Future<void> _continue() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    final style = context.style;
    final left = league.trainingPlayers().fold<int>(0, (a, p) => a + league.trainingLeft(p));
    if (left > 0) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: style.frontColor,
          content: Text(
            'Are you sure you would like to continue? You have not used all your upgrade points. Unassigned points '
            'will be automatically assigned.',
            style: style.plain(color: style.textColor, size: 17),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: style.plain()),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Continue', style: style.bold()),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    await nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Training Players...',
          work: () async {
            league
              ..applyTraining()
              ..offseasonPlayers(interactive: true);
            await app.save();
          },
        ),
      ),
    );
    if (!mounted) return;
    app.leagueChanged(save: false);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const RetentionScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final players = league.trainingPlayers();
    final original = style.mode == UiMode.original;

    int value(Player p, String a) => switch (a) {
      'ins' => p.ins,
      'mid' => p.mid,
      'tpt' => p.tpt,
      'drb' => p.drb,
      'pas' => p.pas,
      'reb' => p.reb,
      'ped' => p.ped,
      'ind' => p.ind,
      'stl' => p.stl,
      _ => p.blk,
    };

    Widget playerTile(Player p) {
      final left = league.trainingLeft(p);
      final spent = league.trainingSpent[p.id]!;
      return style.section(
        children: [
          ExpansionTile(
            key: PageStorageKey(p.id),
            title: Text('${p.position} ${p.name}', style: style.bold(size: 17)),
            subtitle: Text('${p.grade} · ${p.overall} OVR · ${p.pot} POT', style: style.plain(size: 13)),
            trailing: Text(
              '$left',
              style: style.bold(size: 20, color: left > 0 ? OriginalStyle.cdPrimary : style.greyText),
            ),
            children: [
              for (final a in Offseason.trainingAttributes)
                ListTile(
                  dense: true,
                  title: Text(_names[a]!, style: style.plain(color: style.textColor, size: 15)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Remove ${_names[a]}',
                        icon: const Icon(Icons.remove),
                        onPressed: spent[a]! > 0 ? () => setState(() => league.train(p, a, -1)) : null,
                      ),
                      SizedBox(
                        width: 34,
                        child: Text(
                          '${value(p, a) + spent[a]!}',
                          textAlign: TextAlign.center,
                          style: spent[a]! > 0 ? style.bold(size: 16) : style.plain(color: style.textColor, size: 16),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add ${_names[a]}',
                        icon: const Icon(Icons.add),
                        onPressed: left > 0 && value(p, a) + spent[a]! < 99
                            ? () => setState(() => league.train(p, a, 1))
                            : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return TutorialOverlay(
      show: !app.tutorialSeen('playerProgress'),
      title: 'Train your players',
      body:
          'Your returning players have earned upgrade points this season. Open a player and spend his points on '
          'the attributes you want him to improve. Points you leave unspent are assigned automatically.',
      onOk: () => app.markTutorialSeen('playerProgress'),
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: style.backColor,
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            backgroundColor: style.backColor,
            centerTitle: true,
            title: Text('Player Progress', style: style.plain(color: style.textColor, size: 22)),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [for (final p in players) playerTile(p)],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            backgroundColor: original ? OriginalStyle.cdSecondary : null,
            foregroundColor: original ? Colors.white : null,
            onPressed: _continue,
            icon: const Icon(Icons.arrow_forward),
            label: Text('Continue', style: style.bold(size: 18, color: original ? Colors.white : null)),
          ),
        ),
      ),
    );
  }
}
