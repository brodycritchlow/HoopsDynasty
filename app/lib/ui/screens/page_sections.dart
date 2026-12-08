import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../league/awards.dart';
import '../../league/history.dart';
import '../../league/league.dart';
import '../../league/legacy.dart';
import '../../model/coach.dart';
import '../../model/school.dart';
import '../app_state.dart';

/// Shared pieces of the School, Coach and Conference pages (their _buildSchoolHistory,
/// _buildSchoolRecords / _buildNationalRecords and _buildHallOfFame sections).

/// The national tournament result of a history row.
String roundName(int round) => switch (round) {
  1 => 'First Round',
  2 => 'Second Round',
  3 => 'Super Sixteen',
  4 => 'Excellent Eight',
  5 => 'Finishing Four',
  6 => 'Terrific Two',
  7 => 'Nat. Champions',
  _ => 'No Tournament Bid',
};

Widget emptyNote(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.all(24),
  child: Center(
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: context.style.plain(color: context.style.greyText),
    ),
  ),
);

/// _buildSchoolHistoryRow / _buildCoachHistoryRow: season, record, tournament result, coach or school.
class SeasonHistoryList extends StatelessWidget {
  const SeasonHistoryList({super.key, required this.rows, this.showSchool = false});
  final List<SchoolSeason> rows;
  final bool showSchool;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    if (rows.isEmpty) return emptyNote(context, 'No History Recorded');
    final coaches = {for (final c in league.coaches) c.id: c};
    final sorted = [...rows]..sort((a, b) => b.season.compareTo(a.season));
    return style.section(
      title: 'History',
      children: [
        for (final h in sorted)
          Builder(
            builder: (context) {
              final user = h.coach == league.userCoach.id;
              final who = showSchool ? league.schoolById[h.school]?.school ?? '' : coaches[h.coach]?.name ?? '';
              return ListTile(
                dense: true,
                leading: Text('${h.season + 2018}', style: style.bold(size: 16)),
                title: Text(
                  '${h.wins}-${h.losses}${h.conferenceRound == 5 ? ' · Conference Champions' : ''}',
                  style: style.bold(size: 15),
                ),
                subtitle: Text('${roundName(h.round)} · $who${user ? ' (You)' : ''}', style: style.plain(size: 13)),
                trailing: Text('#${h.nationalRank}', style: style.plain(size: 14, color: style.greyText)),
              );
            },
          ),
      ],
    );
  }
}

/// Game / Season / Career records for points, assists, rebounds, steals and blocks
/// (_buildSchoolRecords / _buildNationalRecords): the best of [schools]' records.
class RecordsSection extends StatelessWidget {
  const RecordsSection({super.key, required this.schools});
  final List<School> schools;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final ids = {for (final s in schools) s.id};
    final maps = [
      for (final e in league.schoolRecords.entries)
        if (ids.contains(e.key)) (e.key, e.value),
    ];
    if (maps.isEmpty) return emptyNote(context, 'No Records Recorded');

    Widget scope(String title, String prefix) {
      return style.section(
        title: title,
        children: [
          for (final k in Legacy.recordStats)
            Builder(
              builder: (context) {
                (int, SchoolRecord)? best;
                for (final (school, m) in maps) {
                  final r = m['$prefix$k'];
                  if (r != null && (best == null || r.value > best.$2.value)) best = (school, r);
                }
                if (best == null) return const SizedBox.shrink();
                final (school, r) = best;
                return ListTile(
                  dense: true,
                  title: Text(Legacy.recordNames[k]!, style: style.bold(size: 15)),
                  subtitle: Text(
                    '${r.name}${schools.length > 1 ? ' · ${league.schoolById[school]!.school}' : ''}'
                    '${prefix == 'c' ? '' : ' · ${r.season + 2018}'}',
                    style: style.plain(size: 13),
                  ),
                  trailing: Text('${r.value}', style: style.bold(size: 17)),
                );
              },
            ),
        ],
      );
    }

    return Column(children: [scope('Game Records', 'g'), scope('Season Records', 's'), scope('Career Records', 'c')]);
  }
}

/// Program Records and Program Achievements (school / conference pages).
class ProgramSection extends StatelessWidget {
  const ProgramSection({super.key, required this.schools});
  final List<School> schools;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    int sum(int Function(School) f) => schools.fold(0, (a, s) => a + f(s));
    final w = sum((s) => s.progw), l = sum((s) => s.progl);
    Widget row(String t, String v) => ListTile(
      dense: true,
      title: Text(t, style: style.plain(color: style.textColor, size: 15)),
      trailing: Text(v, style: style.bold(size: 16)),
    );
    return Column(
      children: [
        style.section(
          title: 'Program Records',
          children: [
            row('Wins', '$w'),
            row('Losses', '$l'),
            row('Win Percentage', w + l == 0 ? '.000' : (w / (w + l)).toStringAsFixed(3)),
          ],
        ),
        style.section(
          title: 'Program Achievements',
          children: [
            row('National Titles', '${sum((s) => s.nationalTitles)}'),
            row('Finishing Fours', '${sum((s) => s.finalFours)}'),
            row('Conference Titles', '${sum((s) => s.conferenceTitles)}'),
            row('Tournament Appearances', '${sum((s) => s.tournamentAppearances)}'),
            row('National Player of the Year', '${sum((s) => s.yaismith)}'),
            row('All-National', '${sum((s) => s.allNational)}'),
            row('All-Conference', '${sum((s) => s.allConference)}'),
          ],
        ),
      ],
    );
  }
}

/// A Hall of Famer row; tap for career stats and awards (_buildHallOfFameRow / CareerStats).
class HallOfFameRow extends StatelessWidget {
  const HallOfFameRow(this.h, {super.key, this.rank, this.schoolLegacy = false});
  final HallOfFamer h;
  final int? rank;
  final bool schoolLegacy;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final school = league.schoolById[h.schoolid];
    return ListTile(
      leading: rank == null
          ? CircleAvatar(child: Text(h.jersey, style: style.bold(size: 15)))
          : SizedBox(
              width: 32,
              child: Text('$rank', textAlign: TextAlign.center, style: style.bold(size: 18)),
            ),
      title: Text(h.name, style: style.bold(size: 17)),
      subtitle: Text(
        '${h.position} · ${school?.school ?? ''} (${h.firstSeason + 2018}-${h.lastSeason + 2018})',
        style: style.plain(size: 13),
      ),
      trailing: Text('${schoolLegacy ? h.schoolLegacy : h.nationalLegacy}', style: style.bold(size: 15)),
      onTap: () => showHallOfFamer(context, h),
    );
  }
}

/// The Hall of Fame list for a filter (school, coach or conference).
class HallOfFameSection extends StatelessWidget {
  const HallOfFameSection({
    super.key,
    required this.members,
    this.empty = 'No Hall of Famers Inducted',
    this.schoolLegacy = false,
  });
  final List<HallOfFamer> members;
  final String empty;
  final bool schoolLegacy;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return emptyNote(context, empty);
    final sorted = [...members]
      ..sort(
        (a, b) =>
            (schoolLegacy ? b.schoolLegacy.compareTo(a.schoolLegacy) : b.nationalLegacy.compareTo(a.nationalLegacy)),
      );
    return context.style.section(
      title: 'Hall of Fame',
      children: [for (final h in sorted) HallOfFameRow(h, schoolLegacy: schoolLegacy)],
    );
  }
}

void showHallOfFamer(BuildContext context, HallOfFamer h) {
  final style = context.style;
  final league = context.app.league!;
  final coach = league.coaches.where((c) => c.id == h.coachId).firstOrNull;
  final awards = league.awardLabels(h.awards);
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: style.frontColor,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${h.name} · ${h.position}', style: style.bold(size: 20)),
            const SizedBox(height: 4),
            Text(
              '${league.schoolById[h.schoolid]?.school ?? ''} · ${h.firstSeason + 2018}-${h.lastSeason + 2018}'
              '${coach == null ? '' : ' · Coach ${coach.name}'} · ${h.carw}-${h.carl}',
              style: style.plain(size: 14),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final (k, label) in [
                  ('carp', 'PPG'),
                  ('carr', 'RPG'),
                  ('cara', 'APG'),
                  ('cars', 'SPG'),
                  ('carb', 'BPG'),
                ])
                  Column(
                    children: [
                      Text(h.perGame(k).toStringAsFixed(1), style: style.bold(size: 20)),
                      Text(label, style: style.plain(size: 13, color: style.greyText)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Legacy ${h.nationalLegacy} national · ${h.schoolLegacy} school', style: style.plain(size: 14)),
            if (awards.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Awards', style: style.bold(size: 16)),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView(
                  shrinkWrap: true,
                  children: [for (final a in awards) Text(a, style: style.plain(size: 14))],
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Tournament wins and losses from history rows: a round-r exit is r − 1 wins and a loss; champions
/// win six.
(int, int) tournamentRecord(Iterable<SchoolSeason> rows) {
  var w = 0, l = 0;
  for (final h in rows) {
    if (h.round == 0) continue;
    if (h.round == 7) {
      w += 6;
    } else {
      w += h.round - 1;
      l += 1;
    }
  }
  return (w, l);
}

/// The user's record against [schoolId] (all seasons), optionally only while [coachId] coached it.
(int, int) userRecordVersus(League league, int schoolId, {int? coachId}) {
  var w = 0, l = 0;
  final me = league.userSchoolId;
  for (final g in league.games) {
    if (!(g.involves(me) && g.involves(schoolId)) || me == schoolId) continue;
    if (coachId != null && coachOf(league, schoolId, g.season) != coachId) continue;
    g.wonBy(me) ? w++ : l++;
  }
  return (w, l);
}

/// The head-to-head records the school and coach pages show (DBHelper.getUserRecordVersusSchool /
/// getUserRecordVersusCoach): from the user's side, [program] is the user's current school, [coach] the
/// user's current coach and [user] every coach the user has played as (retiring and continuing as a new
/// coach keeps adding to it); against [schoolId] (any coach of it) or, with [vsCoach], only the games
/// that coach of it coached.
({(int, int) program, (int, int) coach, (int, int) user}) headToHead(League l, int schoolId, {int? vsCoach}) {
  final coachAt = <int, int>{
    for (final h in l.schoolHistory) h.school * 10000 + h.season: h.coach,
    for (final s in l.schools)
      if (l.coachBySchool[s.id] case final c?) s.id * 10000 + l.userSeason: c.id,
  };
  final me = l.userSchoolId, myCoach = l.userCoach.id;
  var pw = 0, pl = 0, cw = 0, cl = 0, uw = 0, ul = 0;
  for (final g in l.games) {
    if (!g.involves(schoolId)) continue;
    final them = schoolId, us = g.home.id == them ? g.away.id : g.home.id;
    if (us == them) continue;
    if (vsCoach != null && coachAt[them * 10000 + g.season] != vsCoach) continue;
    final won = g.wonBy(us);
    if (us == me) won ? pw++ : pl++;
    final ourCoach = coachAt[us * 10000 + g.season];
    if (ourCoach == myCoach) won ? cw++ : cl++;
    if (ourCoach != null && l.userCoachIds.contains(ourCoach)) won ? uw++ : ul++;
  }
  return (program: (pw, pl), coach: (cw, cl), user: (uw, ul));
}

/// Who coached [schoolId] in [season] (history rows; the current coach this season).
int? coachOf(League league, int schoolId, int season) {
  if (season == league.userSeason) return league.coachBySchool[schoolId]?.id;
  return league.schoolHistory.where((h) => h.school == schoolId && h.season == season).firstOrNull?.coach;
}

/// History rows coached by [c].
List<SchoolSeason> coachSeasons(League league, Coach c) => league.schoolHistory.where((h) => h.coach == c.id).toList();

/// A small line chart (the original's Sparkline / LineChart): [values] left to right; with
/// [invert] smaller values plot higher (rankings).
class MiniLineChart extends StatelessWidget {
  const MiniLineChart({super.key, required this.values, this.invert = false, this.height = 80, this.color});
  final List<num> values;
  final bool invert;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _LinePainter(values, invert, color ?? Theme.of(context).colorScheme.primary, context.style.greyText),
    ),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.invert, this.color, this.grid);
  final List<num> values;
  final bool invert;
  final Color color, grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final vals = [for (final v in values) v.toDouble()];
    final lo = vals.reduce(math.min);
    final hi = vals.reduce(math.max);
    final span = hi - lo == 0 ? 1.0 : hi - lo;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (vals.length - 1);
      var t = (vals[i] - lo) / span;
      if (!invert) t = 1 - t;
      final y = 4 + (size.height - 8) * t;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()..color = grid.withValues(alpha: 0.3),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values;
}
