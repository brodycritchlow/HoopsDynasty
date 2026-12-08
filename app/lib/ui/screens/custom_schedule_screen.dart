import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../create/schedule_create.dart' show ScheduleFactory;
import '../../league/midseason.dart';
import '../../league/nil.dart';
import '../../league/offseason.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'loading_sim_screen.dart';

/// Number of weeks the user schedules (non-conference weeks 1-14).
const customScheduleWeeks = 14;

/// CustomSchedule (week 49): pick next season's non-conference opponent for each week (search by
/// name), then Continue starts the season (LoadingNewSeason "Commencing Classes..."). Not in the
/// original: each week's venue can be switched, and a game against a much weaker or stronger school is
/// a buy game (league/nil.dart) whose guarantee settles in next offseason's NIL fund.
class CustomScheduleScreen extends StatefulWidget {
  const CustomScheduleScreen({super.key});

  @override
  State<CustomScheduleScreen> createState() => _CustomScheduleScreenState();
}

class _CustomScheduleScreenState extends State<CustomScheduleScreen> {
  List<School>? _initial;
  List<School> get _picks => _initial!;

  /// Each week's venue: 'Home', 'Away' or 'Neutral'. The original alternated home and away; here the
  /// default follows the program type's typical schedule (ProgramType.targets: home, away and neutral
  /// showcase games), the home games spread over the weeks.
  late final List<String> _venue;
  bool _home(int i) => _venue[i] == 'Home';
  bool _neutral(int i) => _venue[i] == 'Neutral';

  /// Next season's mid-season tournaments (planned now so the user can pick one).
  /// (Kept here: starting the season hands them to the schedule and clears the league's copy.)
  late final List<MidseasonEvent> _events;
  MidseasonEvent? get _myEvent => _events.where((e) => e.field.contains(context.app.league!.userSchoolId)).firstOrNull;
  bool _inAnEvent(School s) => _events.any((e) => e.field.contains(s.id));

  /// Weeks 5-7 (0-based 4-6) go to the tournament when the user plays in one.
  bool _eventWeek(int i) => ScheduleFactory.isEventIndex(i) && _myEvent != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initial != null) return;
    // initState: start from random non-conference opponents, none twice
    final league = context.app.league!;
    final me = league.userSchool;
    _events = league.plannedEvents ??= league.planEvents();
    final type = league.programTypes.of(me);
    final inEvent = _myEvent != null;
    final showcases = (type.targets.neutral - (inEvent ? ScheduleFactory.eventRounds : 0)).clamp(0, 2);
    final neutralWeeks = [8, 11].take(showcases).toSet();
    final open = [
      for (var i = 0; i < customScheduleWeeks; i++)
        if (!(inEvent && ScheduleFactory.isEventIndex(i)) && !neutralWeeks.contains(i)) i,
    ];
    final share = type.homeShare;
    final homeWeeks = {
      for (var k = 0; k < open.length; k++)
        if (((k + 1) * share).floor() > (k * share).floor()) open[k],
    };
    _venue = [
      for (var i = 0; i < customScheduleWeeks; i++)
        neutralWeeks.contains(i) ? 'Neutral' : (homeWeeks.contains(i) ? 'Home' : 'Away'),
    ];
    final pool = league.schools.where((s) => _eligible(me, s)).toList()
      ..shuffle(math.Random(league.userSeason * 977 + me.id));
    // an event week's opponent must not be playing in an event that week
    final free = pool.where((s) => !_inAnEvent(s)).toList();
    final picks = <School>[];
    for (var i = 0; i < customScheduleWeeks; i++) {
      final from = ScheduleFactory.isEventIndex(i) ? free : pool;
      final s = from.firstWhere((s) => !picks.contains(s), orElse: () => pool.firstWhere((s) => !picks.contains(s)));
      picks.add(s);
    }
    _initial = picks;
  }

  /// The invitations (MidseasonEvents.eventInvitations): pick one, or keep the current event.
  Future<void> _chooseEvent() async {
    final league = context.app.league!;
    final style = context.style;
    final invitations = league.eventInvitations(_events);
    final mine = _myEvent;
    final picked = await showModalBottomSheet<EventInvitation>(
      context: context,
      backgroundColor: style.frontColor,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Tournament Invitations', style: style.bold(size: 19)),
            ),
            for (final inv in invitations)
              ListTile(
                leading: SchoolAvatar(league.schoolById[inv.event.field.first]!, size: 36),
                title: Text(inv.event.name, style: style.bold(size: 16)),
                subtitle: Text(
                  '${MidseasonEvents.tierLabels[inv.event.tier - 1]} field · '
                  '${inv.event.field.where((id) => id != league.userSchoolId).take(3).map((id) => league.schoolById[id]!.school).join(', ')}…',
                  style: style.plain(size: 13),
                ),
                trailing: inv.event == mine
                    ? Icon(Icons.check, color: schoolColorSensitive(league.userSchool, dark: style.dark))
                    : null,
                onTap: () => Navigator.of(ctx).pop(inv),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted || picked.event == mine) return;
    setState(() => league.chooseEvent(_events, picked));
  }

  static bool _eligible(School me, School s) =>
      s.id != me.id && s.conference != me.conference && s.id != me.nationalRival;

  Future<void> _choose(int week) async {
    final league = context.app.league!;
    final me = league.userSchool;
    final taken = {
      for (var i = 0; i < _picks.length; i++)
        if (i != week) _picks[i].id,
    };
    final options =
        league.schools
            .where(
              (s) =>
                  _eligible(me, s) && !taken.contains(s.id) && !(ScheduleFactory.isEventIndex(week) && _inAnEvent(s)),
            )
            .toList()
          ..sort((a, b) => a.school.compareTo(b.school));
    final picked = await showModalBottomSheet<School>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.style.frontColor,
      builder: (_) => _SchoolPicker(options: options),
    );
    if (picked != null && mounted) setState(() => _picks[week] = picked);
  }

  Future<void> _continue() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    await nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Commencing Classes...',
          work: () async {
            league.newSeason(
              custom: _picks,
              customHome: [for (var i = 0; i < _venue.length; i++) _home(i)],
              customNeutral: [for (var i = 0; i < _venue.length; i++) _neutral(i)],
            );
            await app.save();
          },
        ),
      ),
    );
    if (!mounted) return;
    app.leagueChanged(save: false);
    nav.popUntil((r) => r.isFirst);
  }

  /// The guarantee for week [i]: negative when the user pays (hosting a much weaker school), positive
  /// when the user is paid (visiting a much stronger one), null when it is not a buy game.
  int? _guarantee(int i) {
    if (_eventWeek(i)) return null;
    final league = context.app.league!;
    final me = league.userSchool;
    final opp = _picks[i];
    if (_neutral(i)) return null;
    if (_home(i) && league.isBuyGame(me, opp)) return -league.buyGuarantee(me, opp);
    if (!_home(i) && league.isBuyGame(opp, me)) return league.buyGuarantee(opp, me);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final original = style.mode == UiMode.original;
    final net = [for (var i = 0; i < _picks.length; i++) _guarantee(i) ?? 0].fold<int>(0, (a, b) => a + b);
    final weeks = [
      for (var i = 0; i < _picks.length; i++)
        if (!_eventWeek(i)) i,
    ];
    final homeCount = weeks.where(_home).length;
    final neutralCount = weeks.where(_neutral).length + (_myEvent != null ? ScheduleFactory.eventRounds : 0);
    final myEvent = _myEvent;
    final league = app.league!;
    return TutorialOverlay(
      show: !app.tutorialSeen('customSchedule'),
      title: 'Build your schedule',
      body:
          'Choose the non-conference opponent for each of the first 14 weeks of next season. Tap a week to '
          'pick a different school, and Home / Away / Neutral to switch the venue. A program of prestige 60+ '
          'hosting a school 20+ below it is a buy game: the host pays the visitor a guarantee from its '
          'NIL fund. Visiting such a program pays you; hosting one costs you. Conference games and the rivalry game are scheduled for you. '
          'Weeks 5-7 are your mid-season tournament: tap Change to pick from the invitations your program earned.',
      onOk: () => app.markTutorialSeen('customSchedule'),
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
            title: Text('Customize Schedule', style: style.plain(color: style.textColor, size: 22)),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$homeCount home · ${weeks.length - homeCount - weeks.where(_neutral).length} away · '
                        '$neutralCount neutral',
                        style: style.plain(color: style.greyText, size: 15),
                      ),
                    ),
                    Text('Buy games: ', style: style.plain(color: style.greyText, size: 15)),
                    Text(
                      '${net > 0 ? '+' : ''}${nilMoney(net)}',
                      style: style.bold(
                        size: 15,
                        color: net < 0
                            ? Colors.red
                            : net > 0
                            ? Colors.green
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              style.section(
                title: 'Mid-Season Tournament',
                children: [
                  ListTile(
                    leading: myEvent == null
                        ? Icon(Icons.account_tree_outlined, color: style.greyText)
                        : SchoolAvatar(league.schoolById[myEvent.field.first]!, size: 36),
                    title: Text(myEvent?.name ?? 'No tournament', style: style.bold(size: 16)),
                    subtitle: Text(
                      myEvent == null
                          ? 'Pick one of your invitations'
                          : '${MidseasonEvents.tierLabels[myEvent.tier - 1]} field · weeks 5-7 · '
                                'seeded ${myEvent.field.indexOf(league.userSchoolId) + 1} of 8',
                      style: style.plain(size: 13),
                    ),
                    trailing: TextButton(
                      onPressed: _chooseEvent,
                      child: Text('Change', style: style.bold(size: 15)),
                    ),
                    onTap: _chooseEvent,
                  ),
                ],
              ),
              style.section(
                children: [
                  for (var i = 0; i < _picks.length; i++)
                    if (_eventWeek(i))
                      ListTile(
                        leading: SizedBox(
                          width: 64,
                          child: Text('Week ${i + 1}', style: style.plain(color: style.textColor, size: 15)),
                        ),
                        title: Text(myEvent!.name, style: style.bold(size: 16)),
                        subtitle: Text(
                          MidseasonEvents.gameLabel(i - ScheduleFactory.eventFirstWeek + 1, 0) == 'Quarterfinal'
                              ? 'Quarterfinal (neutral court)'
                              : 'Opponent set by results (neutral court)',
                          style: style.plain(size: 13),
                        ),
                      )
                    else
                      ListTile(
                        leading: SizedBox(
                          width: 64,
                          child: Text('Week ${i + 1}', style: style.plain(color: style.textColor, size: 15)),
                        ),
                        title: Row(
                          children: [
                            SchoolAvatar(_picks[i], size: 30),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '${_home(i) || _neutral(i) ? 'vs ' : '@ '}${_picks[i].school}',
                                overflow: TextOverflow.ellipsis,
                                style: style.bold(size: 16),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(left: 38),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_picks[i].conference} · Prestige ${_picks[i].prestige}',
                                style: style.plain(size: 13),
                              ),
                              if (_guarantee(i) case final g?)
                                Text(
                                  g < 0
                                      ? 'Buy game: you pay ${nilMoney(-g)}'
                                      : 'Paid road game: you earn ${nilMoney(g)}',
                                  style: style.bold(size: 13, color: g < 0 ? Colors.red : Colors.green),
                                ),
                            ],
                          ),
                        ),
                        trailing: TextButton(
                          // Home -> Away -> Neutral (a showcase game) -> Home
                          onPressed: () => setState(
                            () => _venue[i] = const {'Home': 'Away', 'Away': 'Neutral', 'Neutral': 'Home'}[_venue[i]]!,
                          ),
                          child: Text(_venue[i], style: style.bold(size: 15)),
                        ),
                        onTap: () => _choose(i),
                      ),
                ],
              ),
            ],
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

class _SchoolPicker extends StatefulWidget {
  const _SchoolPicker({required this.options});
  final List<School> options;

  @override
  State<_SchoolPicker> createState() => _SchoolPickerState();
}

class _SchoolPickerState extends State<_SchoolPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final q = _query.toLowerCase();
    final list = widget.options
        .where((s) => q.isEmpty || s.school.toLowerCase().contains(q) || s.mascot.toLowerCase().contains(q))
        .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: false,
                decoration: const InputDecoration(labelText: 'Search', isDense: true, prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final s = list[i];
                  return ListTile(
                    leading: SchoolAvatar(s, size: 32),
                    title: Text(s.school, style: style.bold(size: 16)),
                    subtitle: Text('${s.conference} · Prestige ${s.prestige}', style: style.plain(size: 13)),
                    onTap: () => Navigator.of(context).pop(s),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
