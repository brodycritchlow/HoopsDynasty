import 'package:material_ui/material_ui.dart';

import '../../data/game_data.dart';
import '../../league/league.dart';
import '../app_state.dart';
import '../style.dart';

/// NewGame ("Choose School"): job offers per conference. Offers are schools with prestige < 40 or the
/// bottom three of their conference; the lock button opens every job.
class ChooseSchoolScreen extends StatefulWidget {
  const ChooseSchoolScreen({super.key, required this.coach, required this.options, this.data});
  final UserCoachSetup coach;
  final GameOptions options;

  /// A custom universe (NewSettings "Custom"); null for the default schools.
  final GameData? data;

  @override
  State<ChooseSchoolScreen> createState() => _ChooseSchoolScreenState();
}

class _ChooseSchoolScreenState extends State<ChooseSchoolScreen> {
  bool _unlocked = false;
  bool _building = false;

  List<Map<String, dynamic>> get _rows {
    final rows = (widget.data ?? context.app.data!).schoolsList;
    final custom = widget.data?.isCustom ?? false;
    return widget.options.liteMode && !custom ? rows.where((r) => (r['id'] as int) < 128).toList() : rows;
  }

  int _prestige(Map<String, dynamic> r) => int.parse(r['prestige'] as String);

  List<Map<String, dynamic>> _offers(List<Map<String, dynamic>> schools) {
    final sorted = [...schools]..sort((a, b) => _prestige(b).compareTo(_prestige(a)));
    if (_unlocked) return sorted;
    return [
      for (var i = 0; i < sorted.length; i++)
        if (_prestige(sorted[i]) < 40 || i > 12) sorted[i],
    ];
  }

  Future<void> _apply(Map<String, dynamic> school) async {
    final app = context.app;
    final nav = Navigator.of(context);
    nav.pop(); // bottom sheet
    setState(() => _building = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final league = League.create(
      widget.data ?? app.data!,
      userSchoolId: school['id'] as int,
      coach: widget.coach,
      options: widget.options,
    );
    nav.popUntil((r) => r.isFirst);
    app.startLeague(league);
  }

  void _details(Map<String, dynamic> s) {
    final style = context.style;
    final primary = hexToColor(s['primaryColor'] as String);
    final secondary = hexToColor(s['secondaryColor'] as String);
    Widget row(String k, String v) => ListTile(
      dense: true,
      leading: Text(k, style: style.plain(size: 15)),
      trailing: Text(v, style: style.bold(size: 15)),
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: style.frontColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(style.mode == UiMode.original ? 8 : 20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: primary,
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                leading: SchoolAvatar.letterAvatar(
                  letter: (s['school'] as String)[0],
                  font: s['font'] as String,
                  color: primary,
                ),
                title: Text(s['school'] as String, style: style.bold(size: 20, color: contrastOn(primary))),
                subtitle: Text(
                  s['mascot'] as String,
                  style: style.plain(
                    size: 15,
                    color: (secondary.computeLuminance() - primary.computeLuminance()).abs() < 0.15
                        ? contrastOn(primary).withValues(alpha: 0.75)
                        : secondary,
                  ),
                ),
                trailing: IconButton(
                  tooltip: 'Apply for Job',
                  icon: Icon(Icons.assignment_turned_in, color: contrastOn(primary)),
                  onPressed: () => _apply(s),
                ),
              ),
            ),
            row('Prestige', '${s['prestige']}'),
            row('Conference', '${s['conference']}'),
            row('Home State', '${s['state']}'),
            row('Pipeline States', (s['states'] as List).join(', ')),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: primary, foregroundColor: contrastOn(primary)),
                  onPressed: () => _apply(s),
                  child: Text('Apply for Job', style: style.bold(size: 16, color: contrastOn(primary))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> s, AppStyle style, {bool showConference = false}) => ListTile(
    leading: SchoolAvatar.letterAvatar(
      letter: (s['school'] as String)[0],
      font: s['font'] as String,
      color: hexToColor(s['primaryColor'] as String),
    ),
    title: Text(s['school'] as String, style: style.bold(size: 16)),
    subtitle: Text(
      showConference ? '${s['conference']} Conference' : s['mascot'] as String,
      style: style.plain(size: 14),
    ),
    trailing: Text('${s['prestige']}', style: style.plain(size: 14)),
    onTap: () => _details(s),
  );

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final rows = _rows;
    final conferences = <String>[];
    for (final r in rows) {
      if (!conferences.contains(r['conference'])) conferences.add(r['conference'] as String);
    }
    final lite = widget.options.liteMode;
    final appBar = AppBar(
      backgroundColor: style.backColor,
      foregroundColor: style.greyText,
      elevation: style.mode == UiMode.original ? 4 : 0,
      centerTitle: true,
      title: Text('Choose School', style: style.plain(color: style.textColor, size: 22)),
      actions: [
        IconButton(
          tooltip: 'Choose Any School',
          icon: Icon(_unlocked ? Icons.lock_open : Icons.lock_outline),
          onPressed: () => setState(() => _unlocked = !_unlocked),
        ),
      ],
      bottom: lite
          ? null
          : TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: style.textColor,
              unselectedLabelColor: style.greyText,
              indicatorColor: style.textColor,
              labelStyle: style.bold(size: 15),
              unselectedLabelStyle: style.plain(size: 15),
              tabs: [for (final c in conferences) Tab(text: c)],
            ),
    );
    final Widget body;
    if (_building) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Building league...', style: style.plain()),
          ],
        ),
      );
    } else if (lite) {
      final offers = _offers(rows);
      body = ListView(
        children: [
          style.section(children: [for (final s in offers) _row(s, style, showConference: true)]),
        ],
      );
    } else {
      body = TabBarView(
        children: [
          for (final c in conferences)
            ListView(
              children: [
                style.section(
                  children: [for (final s in _offers(rows.where((r) => r['conference'] == c).toList())) _row(s, style)],
                ),
              ],
            ),
        ],
      );
    }
    return TutorialOverlay(
      show: !app.tutorialSeen('newGame'),
      title: "It's time to find a job!",
      body: "Accept a coaching job offer from one of the schools listed. Each school will list its prestige, conference, home state, and pipeline states:\n - Prestige is the number that represents the quality of the school's basketball program. Your goal is to increase this number as much as possible.\n - Pipeline states will give you a bonus for recruits coming from those states.\n\nIf you are boring and don't like a challenge, you can press the lock button in the top right of your screen and force your way into any coaching job in the country.",
      onOk: () => app.markTutorialSeen('newGame'),
      child: DefaultTabController(
        length: conferences.length,
        child: Scaffold(backgroundColor: style.backColor, appBar: appBar, body: body),
      ),
    );
  }
}
