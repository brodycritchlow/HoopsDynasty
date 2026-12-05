import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../league/offseason.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'loading_sim_screen.dart';

/// Number of weeks the user schedules (non-conference weeks 1-14).
const customScheduleWeeks = 14;

/// CustomSchedule (week 49): pick next season's non-conference opponent for each week (search by
/// name), then Continue starts the season (LoadingNewSeason "Commencing Classes...").
class CustomScheduleScreen extends StatefulWidget {
  const CustomScheduleScreen({super.key});

  @override
  State<CustomScheduleScreen> createState() => _CustomScheduleScreenState();
}

class _CustomScheduleScreenState extends State<CustomScheduleScreen> {
  List<School>? _initial;
  List<School> get _picks => _initial!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initial != null) return;
    // initState: start from random non-conference opponents, none twice
    final league = context.app.league!;
    final me = league.userSchool;
    final pool = league.schools.where((s) => _eligible(me, s)).toList()
      ..shuffle(math.Random(league.userSeason * 977 + me.id));
    _initial = pool.take(customScheduleWeeks).toList();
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
    final options = league.schools.where((s) => _eligible(me, s) && !taken.contains(s.id)).toList()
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
            league.newSeason(custom: _picks);
            await app.save();
          },
        ),
      ),
    );
    if (!mounted) return;
    app.leagueChanged(save: false);
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final original = style.mode == UiMode.original;
    return TutorialOverlay(
      show: !app.tutorialSeen('customSchedule'),
      title: 'Build your schedule',
      body:
          'Choose the non-conference opponent for each of the first 14 weeks of next season. Tap a week to '
          'pick a different school. Conference games and the rivalry game are scheduled for you.',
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
              style.section(
                children: [
                  for (var i = 0; i < _picks.length; i++)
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
                              '${i.isEven ? '@ ' : 'vs '}${_picks[i].school}',
                              overflow: TextOverflow.ellipsis,
                              style: style.bold(size: 16),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(left: 38),
                        child: Text(
                          '${_picks[i].conference} · Prestige ${_picks[i].prestige}',
                          style: style.plain(size: 13),
                        ),
                      ),
                      trailing: const Icon(Icons.edit),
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
