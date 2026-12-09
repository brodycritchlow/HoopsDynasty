import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../league/recruiting.dart';
import '../../model/recruit.dart';
import '../app_state.dart';
import '../style.dart';
import 'recruit_page.dart' show ratingDisplay;

const _grades = ['F', 'D-', 'D', 'D+', 'C-', 'C', 'C+', 'B-', 'B', 'B+', 'A-', 'A', 'A+'];

/// RecruitFilter's RatingCategory list (the "Minimum [category] [grade]" row).
const recruitRatingCategories = [
  'OFF',
  'DEF',
  'SHO',
  'INS',
  'MID',
  '3Pt',
  'PAS',
  'DRB',
  'REB',
  'PED',
  'STL',
  'IND',
  'BLK',
];

/// RecruitFilter's settings: position, minimum overall and potential grades, a minimum grade in one
/// rating, home state, and the Pipeline / Affordable / Non-Committed switches.
class RecruitFilter {
  String position = 'All';
  String overall = 'F';
  String potential = 'F';

  /// The stat shown in the "Minimum [stat] [grade]" row.
  String category = 'OFF';

  /// A minimum grade for every stat (F = no minimum); all of them apply at once.
  Map<String, String> statMins = {for (final c in recruitRatingCategories) c: 'F'};

  String get rating => statMins[category]!;
  set rating(String v) => statMins[category] = v;
  String state = '';
  bool pipeline = false, nonCommitted = false;

  /// On by default: only recruits who would consider the user's prestige.
  bool affordable = true;

  RecruitFilter copy() => RecruitFilter()
    ..position = position
    ..overall = overall
    ..potential = potential
    ..category = category
    ..statMins = {...statMins}
    ..state = state
    ..pipeline = pipeline
    ..affordable = affordable
    ..nonCommitted = nonCommitted;

  bool get isDefault =>
      position == 'All' &&
      overall == 'F' &&
      potential == 'F' &&
      statMins.values.every((g) => g == 'F') &&
      state.isEmpty &&
      !pipeline &&
      affordable &&
      !nonCommitted;

  static int _value(Recruit r, String c) => switch (c) {
    'OFF' => r.offense,
    'DEF' => r.defense,
    'SHO' => r.sho,
    'INS' => r.ins,
    'MID' => r.mid,
    '3Pt' => r.tpt,
    'PAS' => r.pas,
    'DRB' => r.drb,
    'REB' => r.reb,
    'PED' => r.ped,
    'STL' => r.stl,
    'IND' => r.ind,
    _ => r.blk,
  };

  static bool _atLeast(String grade, String min) => _grades.indexOf(grade) >= _grades.indexOf(min);

  bool matches(League league, Recruit r) {
    if (position != 'All' && r.position != position) return false;
    if (!_atLeast(ratingDisplay(r.overall, overall: true), overall)) return false;
    if (!_atLeast(ratingDisplay(r.pot), potential)) return false;
    for (final e in statMins.entries) {
      if (e.value == 'F') continue;
      final overallScale = e.key == 'OFF' || e.key == 'DEF';
      if (!_atLeast(ratingDisplay(_value(r, e.key), overall: overallScale), e.value)) return false;
    }
    final home = '${league.data.highSchoolList[r.highSchoolId]['state']}';
    if (state.isNotEmpty && home != state) return false;
    final me = league.userSchool;
    if (pipeline && home != me.homeState && !me.pipelineStates.contains(home)) return false;
    if (affordable && league.recruitPrestigeThreshold(r) > me.prestige && !league.isFollowing(r, me)) return false;
    if (nonCommitted && r.isCommitted) return false;
    return true;
  }
}

/// RecruitFilter dialog: the filters with a live "Matching Recruits" count; Done returns the filter.
Future<RecruitFilter?> showRecruitFilter(BuildContext context, RecruitFilter current) {
  final f = current.copy();
  final style = context.style;
  final league = context.app.league!;
  final states = {for (final r in league.recruits) '${league.data.highSchoolList[r.highSchoolId]['state']}'}.toList()
    ..sort();
  return showDialog<RecruitFilter>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final matching = league.recruits.where((r) => f.matches(league, r)).length;
        // every control on the right sits in one fixed-width column so the dropdowns and checkboxes line up
        const controlWidth = 76.0;
        Widget dropdown(String value, List<String> items, void Function(String) set, {double width = controlWidth}) =>
            SizedBox(
              width: width,
              child: DropdownButton<String>(
                value: value,
                isExpanded: true,
                dropdownColor: style.frontColor,
                style: style.plain(color: style.textColor, size: 17),
                items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i))],
                onChanged: (v) => setLocal(() => set(v!)),
              ),
            );
        Widget row(String label, Widget trailing, {Widget? middle}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              // Expanded (not Flexible + Spacer, which left short labels' rows short) pins the control column right
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(label, style: style.plain(color: style.textColor, size: 17)),
                    ),
                    if (middle != null) ...[const SizedBox(width: 10), middle],
                  ],
                ),
              ),
              SizedBox(
                width: controlWidth,
                child: Align(alignment: Alignment.centerRight, child: trailing),
              ),
            ],
          ),
        );
        Widget check(String label, bool v, void Function(bool) set) => row(
          label,
          Checkbox(
            value: v,
            activeColor: OriginalStyle.cdPrimary,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            onChanged: (x) => setLocal(() => set(x ?? false)),
          ),
        );
        return AlertDialog(
          backgroundColor: style.frontColor,
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row(
                  'Position',
                  dropdown(f.position, const ['All', 'PG', 'SG', 'SF', 'PF', 'C'], (v) => f.position = v),
                ),
                row('Minimum Overall', dropdown(f.overall, _grades, (v) => f.overall = v)),
                row('Minimum Potential', dropdown(f.potential, _grades, (v) => f.potential = v)),
                row(
                  'Minimum',
                  dropdown(f.rating, _grades, (v) => f.rating = v),
                  middle: dropdown(f.category, recruitRatingCategories, (v) => f.category = v),
                ),
                row('State', dropdown(f.state, ['', ...states], (v) => f.state = v)),
                check('Pipeline', f.pipeline, (v) => f.pipeline = v),
                check('Affordable', f.affordable, (v) => f.affordable = v),
                check('Non-Committed', f.nonCommitted, (v) => f.nonCommitted = v),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text.rich(
                    TextSpan(
                      style: style.plain(color: style.greyText, size: 18),
                      children: [
                        const TextSpan(text: 'Matching Recruits: '),
                        TextSpan(text: '$matching', style: style.bold(size: 18)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: OriginalStyle.cdPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              ),
              onPressed: () => Navigator.of(ctx).pop(f),
              child: Text('Done', style: style.bold(size: 17, color: Colors.white)),
            ),
          ],
        );
      },
    ),
  );
}
