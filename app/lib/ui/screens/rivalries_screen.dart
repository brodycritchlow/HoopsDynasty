import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../create/rivals.dart';
import '../../league/archive.dart';
import '../../league/rivalry_heat.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openSchool;
import 'page_sections.dart' show emptyNote;

/// Rivalries (not in the original): what the rivalry heat system (league/rivalry_heat.dart) is doing.
/// The user's tab shows its conference and national rivals and every school it is heating up with,
/// against the heat each needs to become the national rival; the Nation tab shows the hottest pairs,
/// every national rivalry and the latest changes.
class RivalriesScreen extends StatelessWidget {
  const RivalriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!..ensureRivalryHeat();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          foregroundColor: style.greyText,
          centerTitle: true,
          title: Text('Rivalries', style: style.plain(color: style.textColor, size: 22)),
          actions: [
            IconButton(
              tooltip: 'How heat works',
              icon: const Icon(Icons.help_outline),
              onPressed: () => _help(context),
            ),
          ],
          bottom: TabBar(
            labelStyle: style.bold(size: 15),
            unselectedLabelStyle: style.plain(size: 15),
            tabs: [
              Tab(text: league.userSchool.school),
              const Tab(text: 'Nation'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _SchoolRivalries(school: league.userSchool),
            const _Nation(),
          ],
        ),
      ),
    );
  }
}

/// Heat level name and colour (the notification steps; below them "Warm").
(String, Color) heatLevel(double heat) => switch (RivalryHeat.levelOf(heat)) {
  0 => ('Warm', Colors.blueGrey),
  1 => ('Brewing', Colors.amber.shade700),
  2 => ('Heating up', Colors.deepOrange),
  _ => ('Red hot', Colors.red),
};

String _heatText(double v) => v.isFinite ? v.toStringAsFixed(1) : '-';

void _help(BuildContext context) {
  final style = context.style;
  String n(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
  final lines = [
    'Tournament meeting: +${n(RivalryHeat.tournamentMeeting)}, +${n(RivalryHeat.tournamentRound)} per round',
    'Close game (5 or fewer): +${n(RivalryHeat.closeGame)}',
    'Upset (winner 15+ prestige below): +${n(RivalryHeat.upset)}',
    'Rivalry-week game: +${n(RivalryHeat.rivalryWeek)}',
    'Coach leaves one for the other: +${n(RivalryHeat.coachMove)}',
    'Arch rivals split by realignment: +${n(RivalryHeat.splitRivals)}',
    '4-5 star recruit won over the other: +${n(RivalryHeat.recruitBattle)}',
  ];
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: style.frontColor,
      title: Text('Rivalry Heat', style: style.bold(size: 20)),
      content: SingleChildScrollView(
        child: Text(
          'Schools in different conferences build heat from what happens between them:\n\n'
          '${lines.join('\n')}\n\n'
          'Same state x1.5, within 300 miles x1.25, over 700 miles x0.75. All heat cools to '
          '${(RivalryHeat.decay * 100).round()}% each offseason; a national rivalry never drops below '
          '${n(RivalryHeat.tradition)}.\n\n'
          'Levels: Brewing ${n(RivalryHeat.brewingAt)}, Heating up 5, Red hot ${n(RivalryHeat.redHotAt)}.\n\n'
          'After the offseason cooling, a pair at ${n(RivalryHeat.formAt)}+ becomes national rivals if it beats '
          '1.5x both schools\' current national rivalries + ${n(RivalryHeat.margin)} (one new rivalry a season). '
          'Conference arch rivals never change.',
          style: style.plain(color: style.textColor, size: 14),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('OK', style: style.plain()),
        ),
      ],
    ),
  );
}

Widget _section(AppStyle style, String title, {String? note}) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: style.bold(size: 17)),
      if (note != null) Text(note, style: style.plain(size: 13, color: style.greyText)),
    ],
  ),
);

/// A heat bar towards [target] (the heat needed to form; no bar when it can't form).
Widget _heatBar(AppStyle style, double heat, double target) {
  final (_, color) = heatLevel(heat);
  return ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(
      value: target.isFinite ? math.min(1, heat / target) : 0,
      minHeight: 5,
      color: color,
      backgroundColor: style.greyText.withValues(alpha: 0.18),
    ),
  );
}

class _SchoolRivalries extends StatelessWidget {
  const _SchoolRivalries({required this.school});
  final School school;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final s = school;
    final arch = league.schoolById[s.conferenceRival];
    final national = league.schoolById[s.nationalRival];
    final heated = league.heatedWith(s, min: 1);

    String series(School o) {
      final m = league.meetings(s.id, o.id);
      final w = m.where((g) => g.wonBy(s.id)).length;
      return m.isEmpty ? 'Never played' : 'Series $w-${m.length - w}';
    }

    String miles(School o) => o.homeState == s.homeState
        ? 'Same state'
        : '${NationalRivals.miles(league.data, s.homeState, o.homeState).round()} mi';

    Widget rivalRow(String label, School? o, {double? heat}) => ListTile(
      tileColor: style.frontColor,
      leading: o == null ? const SizedBox(width: 36) : SchoolAvatar(o, size: 36),
      title: Text(o?.school ?? 'None', style: style.bold(size: 16)),
      subtitle: Text(
        o == null ? label : '$label · ${series(o)}${o.conference != s.conference ? ' · ${o.conference}' : ''}',
        style: style.plain(size: 13),
      ),
      trailing: heat == null
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_heatText(heat), style: style.bold(size: 18, color: heatLevel(heat).$2)),
                Text(heatLevel(heat).$1, style: style.plain(size: 12, color: heatLevel(heat).$2)),
              ],
            ),
      onTap: o == null ? null : () => openSchool(context, o),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _section(style, 'Rivals'),
        rivalRow('Conference arch rival (fixed)', arch),
        rivalRow(
          'National rival · rivalry week',
          national,
          heat: national == null ? null : league.heat(s.id, national.id),
        ),
        _section(
          style,
          'Heating Up',
          note: national == null
              ? 'A school here becomes ${s.school}\'s national rival when the bar fills (after the offseason cooling).'
              : 'The bar fills at the heat needed to take ${national.school}\'s place (after the offseason cooling).',
        ),
        if (heated.isEmpty) emptyNote(context, 'No out-of-conference heat yet.'),
        for (final (o, h) in heated)
          if (o.conference != s.conference)
            Builder(
              builder: (context) {
                final need = league.formsAt(s, o);
                final (level, color) = heatLevel(h);
                final taken = o.nationalRival >= 0 ? league.schoolById[o.nationalRival] : null;
                return ListTile(
                  tileColor: style.frontColor,
                  leading: SchoolAvatar(o, size: 36),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(o.school, overflow: TextOverflow.ellipsis, style: style.bold(size: 16)),
                      ),
                      const SizedBox(width: 8),
                      Text(level, style: style.plain(size: 12, color: color)),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${series(o)} · ${miles(o)}${taken != null ? ' · rival of ${taken.school}' : ''}',
                        style: style.plain(size: 13),
                      ),
                      const SizedBox(height: 4),
                      _heatBar(style, h, need),
                    ],
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_heatText(h), style: style.bold(size: 18, color: color)),
                      Text('of ${_heatText(need)}', style: style.plain(size: 12, color: style.greyText)),
                    ],
                  ),
                  onTap: () => openSchool(context, o),
                );
              },
            ),
      ],
    );
  }
}

class _Nation extends StatelessWidget {
  const _Nation();

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchoolId;
    final hot = league.hottestPairs().where((p) => p.$1.nationalRival != p.$2.id).take(25).toList();
    final rivals = [
      for (final s in league.schools)
        if (s.nationalRival > s.id)
          if (league.schoolById[s.nationalRival] case final o?) (s, o, league.heat(s.id, o.id)),
    ]..sort((x, y) => y.$3.compareTo(x.$3));
    final changes = [
      for (final n in league.news.reversed)
        if (n.story.contains('now national rivals')) n,
    ].take(10).toList();

    Widget pairRow(School a, School b, double h, {double? need}) {
      final mine = a.id == me || b.id == me;
      final (level, color) = heatLevel(h);
      return ListTile(
        dense: true,
        tileColor: mine ? schoolPrimary(league.userSchool).withValues(alpha: 0.18) : style.frontColor,
        title: Row(
          children: [
            SchoolAvatar(a, size: 26),
            const SizedBox(width: 6),
            Flexible(
              child: Text('${a.school} - ${b.school}', overflow: TextOverflow.ellipsis, style: style.bold(size: 15)),
            ),
            const SizedBox(width: 6),
            SchoolAvatar(b, size: 26),
          ],
        ),
        subtitle: need == null
            ? Text(level, style: style.plain(size: 12, color: color))
            : Padding(padding: const EdgeInsets.only(top: 4), child: _heatBar(style, h, need)),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(_heatText(h), style: style.bold(size: 16, color: color)),
            if (need != null) Text('of ${_heatText(need)}', style: style.plain(size: 11, color: style.greyText)),
          ],
        ),
        onTap: () => openSchool(context, a.id == me ? b : a),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _section(style, 'Hottest Pairs', note: 'Not yet rivals; the bar fills at the heat needed to form.'),
        if (hot.isEmpty) emptyNote(context, 'No heat yet.'),
        for (final (a, b, h) in hot) pairRow(a, b, h, need: league.formsAt(a, b)),
        if (changes.isNotEmpty) ...[
          _section(style, 'Latest Changes'),
          for (final n in changes)
            ListTile(
              dense: true,
              tileColor: style.frontColor,
              leading: Text(
                '${league.seasonYear - league.userSeason + n.season}',
                style: style.plain(size: 13, color: style.greyText),
              ),
              title: Text(n.story, style: style.plain(size: 14, color: style.textColor)),
            ),
        ],
        _section(style, 'National Rivalries', note: '${rivals.length} pairs, hottest first.'),
        if (rivals.isEmpty) emptyNote(context, 'No national rivalries.'),
        for (final (a, b, h) in rivals) pairRow(a, b, h),
      ],
    );
  }
}
