import 'package:material_ui/material_ui.dart';

import '../../create/recruit_create.dart';
import '../../league/league.dart';
import '../../league/nil.dart';
import '../../league/recruiting.dart';
import '../../model/recruit.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openSchool;
import 'page_sections.dart' show emptyNote;

/// ratingDisplay: letter grade of a rating (scouting view of a recruit); [overall] uses the lower scale.
String ratingDisplay(int v, {bool overall = false}) {
  final steps = overall
      ? const [
          (92, 'A+'),
          (88, 'A'),
          (85, 'A-'),
          (82, 'B+'),
          (78, 'B'),
          (73, 'B-'),
          (70, 'C+'),
          (68, 'C'),
          (65, 'C-'),
          (62, 'D+'),
          (60, 'D'),
          (58, 'D-'),
        ]
      : const [
          (96, 'A+'),
          (92, 'A'),
          (89, 'A-'),
          (86, 'B+'),
          (82, 'B'),
          (79, 'B-'),
          (76, 'C+'),
          (72, 'C'),
          (69, 'C-'),
          (66, 'D+'),
          (62, 'D'),
          (59, 'D-'),
        ];
  for (final (t, g) in steps) {
    if (v > t) return g;
  }
  return 'F';
}

/// star1..star5 (functions/player.dart): composite thresholds for the five stars.
const starThresholds = RecruitFactory.starThresholds;

/// The recruit's stars (RecruitFactory.recruitStars; a transfer's on the portal scale), outlined after.
class RecruitStars extends StatelessWidget {
  const RecruitStars(this.recruit, {super.key, this.size = 15});
  final Recruit recruit;
  final double size;

  @override
  Widget build(BuildContext context) {
    final stars = RecruitFactory.recruitStars(recruit);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < starThresholds.length; i++)
          Icon(i < stars ? Icons.star : Icons.star_border, size: size, color: OriginalStyle.cdPrimary),
      ],
    );
  }
}

/// His hometown: the high school's city, a transfer's own hometown.
String recruitHometown(League league, Recruit r) {
  final p = r.isTransfer ? league.portalPlayers[r.transferPlayer] : null;
  if (p != null) return '${p.hometown}, ${p.homestate}';
  final hs = league.data.highSchoolList[r.highSchoolId];
  return '${hs['city']}, ${hs['state']}';
}

/// A recruit's name; transfers are marked (TR).
String recruitName(Recruit r) => r.isTransfer ? '${r.name} (TR)' : r.name;

/// A recruit's avatar: his high school's jersey (a transfer: his old school's) until he commits, then his
/// new school's colours.
Widget recruitAvatar(League league, Recruit r, {double scale = 1.0, Color? background}) {
  final school = r.isCommitted
      ? league.schoolById[r.committed]
      : (r.isTransfer ? league.schoolById[r.transferFrom] : null);
  return school == null
      ? PlayerAvatar.recruit(
          appearance: r.appearance,
          jersey: r.jersey,
          color: r.schoolcolor,
          scale: scale,
          background: background,
        )
      : PlayerAvatar(appearance: r.appearance, jersey: r.jersey, school: school, scale: scale, background: background);
}

String recruitHeight(Recruit r) {
  final inches = int.tryParse(r.height) ?? 0;
  return inches > 0 ? "${inches ~/ 12}'${inches % 12}" : r.height;
}

/// Each recruiting school's share of the recruit's interest (his target ratings), highest first: as it
/// will stand after Advance with the points and NIL set now (they update as the user changes them).
List<(School, double)> recruitSchoolShares(League league, Recruit r) {
  final suitors = [...league.targetsOf(r)];
  final ratings = {
    for (final t in suitors) t.school: league.recruitTargetRating(r, t, nextWeek: true).clamp(0, double.infinity),
  };
  final sum = ratings.values.fold<double>(0, (a, b) => a + b);
  final out = [for (final t in suitors) (league.schoolById[t.school]!, sum == 0 ? 0.0 : ratings[t.school]! * 100 / sum)]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  return out;
}

String sharePercent(double p) => p < 1 ? '>1%' : '${p.round()}%';

void openRecruit(BuildContext context, Recruit r, {VoidCallback? onChanged}) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => RecruitPage(recruit: r, onChanged: onChanged),
  ),
);

/// RecruitingState row tap: the quick view sheet (high school, hometown, archetype; measurements and
/// ranks; grades; high-school averages; the top three schools). The arrow opens the recruit page.
void showRecruitSheet(BuildContext context, Recruit r, {VoidCallback? onChanged}) {
  final style = context.style;
  final league = context.app.league!;
  final archetype = league.data.positionArchetypes[r.positionid]!.keys.elementAt(r.archetype);
  final top = recruitSchoolShares(league, r).take(3).toList();
  Widget cell(String label, String value) => Expanded(
    child: Column(
      children: [
        Text(label, style: style.plain(color: style.greyText, size: 15)),
        const SizedBox(height: 2),
        Text(value, textAlign: TextAlign.center, style: style.bold(size: 16)),
      ],
    ),
  );
  Widget line(List<Widget> cells) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: style.greyText.withValues(alpha: 0.4))),
    ),
    child: Row(children: cells),
  );
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: style.backColor,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: style.dark ? const Color(0xFFA8A8A8) : const Color(0xFFE0E0E0),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: recruitAvatar(league, r, scale: 1.1, background: Colors.white),
              title: Text(recruitName(r), style: style.bold(size: 18, color: Colors.white)),
              trailing: const Icon(Icons.arrow_forward, color: Colors.white, size: 30),
              onTap: () {
                Navigator.of(ctx).pop();
                openRecruit(context, r, onChanged: onChanged);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              children: [
                line([
                  cell(
                    league.isFollowing(r, league.userSchool)
                        ? 'Following You'
                        : (r.isTransfer ? 'Transfer From' : 'High School'),
                    r.highSchool,
                  ),
                  cell('Hometown', recruitHometown(league, r)),
                  cell('Archetype', archetype),
                ]),
                line([
                  cell('Position', r.position),
                  cell('Height', recruitHeight(r)),
                  cell('Weight', r.weight),
                  cell('Nat. Rank', '${r.natrank}'),
                  cell('Pos. Rank', '${r.posrank}'),
                ]),
                line([
                  cell('Overall', ratingDisplay(r.overall, overall: true)),
                  cell('Offense', ratingDisplay(r.offense, overall: true)),
                  cell('Defense', ratingDisplay(r.defense, overall: true)),
                  cell('Potential', ratingDisplay(r.pot)),
                  cell('Shooting', ratingDisplay(r.sho)),
                ]),
                line([
                  cell('PPG', '${r.ppg}'),
                  cell('APG', '${r.apg}'),
                  cell('RPG', '${r.rpg}'),
                  cell('SPG', '${r.spg}'),
                  cell('BPG', '${r.bpg}'),
                ]),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        cell(
                          const ['1st', '2nd', '3rd'][i],
                          i < top.length ? '${top[i].$1.abbr} (${sharePercent(top[i].$2)})' : '-',
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// RecruitPagev2: header (Ranking · avatar · Position) and the Overview / Ratings / Statistics / Schools
/// tabs with icons.
class RecruitPage extends StatelessWidget {
  const RecruitPage({super.key, required this.recruit, this.onChanged});
  final Recruit recruit;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final r = recruit;
    Widget stat(String label, String value) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: style.plain(color: style.greyText, size: 17)),
        Text(value, style: style.bold(size: 34)),
      ],
    );
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.frontColor,
          foregroundColor: style.greyText,
          centerTitle: true,
          toolbarHeight: 64,
          title: Text(recruitName(r), style: style.plain(color: style.textColor, size: 22)),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(12))),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(240),
            child: Column(
              children: [
                SizedBox(
                  height: 170,
                  child: Row(
                    children: [
                      Expanded(child: Center(child: stat('Ranking', '${r.natrank}'))),
                      recruitAvatar(
                        context.app.league!,
                        r,
                        scale: 3.3,
                        background: style.backColor.withValues(alpha: 0.4),
                      ),
                      Expanded(child: Center(child: stat('Position', r.position))),
                    ],
                  ),
                ),
                TabBar(
                  indicatorColor: const Color(0xFFE79A1A),
                  indicatorSize: TabBarIndicatorSize.tab,
                  labelColor: style.textColor,
                  unselectedLabelColor: style.greyText,
                  labelStyle: style.plain(size: 15),
                  unselectedLabelStyle: style.plain(size: 15),
                  tabs: const [
                    Tab(icon: Icon(Icons.list), text: 'Overview'),
                    Tab(icon: Icon(Icons.toggle_on), text: 'Ratings'),
                    Tab(icon: Icon(Icons.bar_chart), text: 'Statistics'),
                    Tab(icon: Icon(Icons.school), text: 'Schools'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _Overview(r: r, onChanged: onChanged),
            _Ratings(r: r),
            _Stats(r: r),
            _Schools(r: r),
          ],
        ),
      ),
    );
  }
}

Widget _card(BuildContext context, Widget child, {String? title}) {
  final style = context.style;
  return Card(
    color: style.frontColor,
    elevation: 6,
    margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: title == null
          ? child
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(title, style: style.plain(color: style.greyText, size: 20)),
                ),
                child,
              ],
            ),
    ),
  );
}

class _Overview extends StatefulWidget {
  const _Overview({required this.r, this.onChanged});
  final Recruit r;
  final VoidCallback? onChanged;

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  /// The slider's value while dragging: only this card redraws; the league (and the recruiting list
  /// under this page) is updated once, when the drag ends.
  int? _drag;

  /// The NIL slider's value while dragging (thousands of dollars).
  int? _nilDrag;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final app = context.app;
    final league = app.league!;
    final r = widget.r;
    final mine = league.target(r, league.userSchoolId);
    final saved = mine?.quota ?? 0;
    final max = league.userBudget + saved;
    final quota = _drag ?? saved;
    final budgetLeft = max - quota;
    final canRecruit = league.inRecruiting && !r.isCommitted;
    final hs = league.data.highSchoolList[r.highSchoolId];
    final archetype = league.data.positionArchetypes[r.positionid]!.keys.elementAt(r.archetype);
    final nilSaved = mine?.nil ?? 0;
    final nilMax = league.userNilMax(r);
    final nilOffer = _nilDrag ?? nilSaved;
    final nilSteps = nilMax ~/ 5;
    void setNil(int v) {
      setState(() {
        _nilDrag = null;
        league.setUserNil(r, v);
      });
      widget.onChanged?.call();
      app.save();
    }

    final deal = r.isCommitted && r.committed == league.userSchoolId ? (mine?.nil ?? 0) : 0;
    void setQuota(int v) {
      setState(() {
        _drag = null;
        league.setUserQuota(r, v);
      });
      widget.onChanged?.call();
      app.save();
    }

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _card(
          context,
          ListTile(
            leading: recruitAvatar(league, r, scale: 1.2),
            title: Text(recruitName(r), style: style.bold(size: 18)),
            trailing: RecruitStars(r),
          ),
        ),
        if (r.isCommitted)
          _card(
            context,
            ListTile(
              leading: SchoolAvatar(league.schoolById[r.committed]!),
              title: Text('Committed', style: style.bold(size: 16)),
              subtitle: Text(
                deal > 0
                    ? '${league.schoolById[r.committed]!.school} · NIL deal ${nilMoney(deal)}'
                    : league.schoolById[r.committed]!.school,
                style: style.plain(size: 14),
              ),
              onTap: () => openSchool(context, league.schoolById[r.committed]!),
            ),
          ),
        if (canRecruit)
          _card(
            context,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text('$quota', style: style.bold(size: 22, color: OriginalStyle.cdPrimary)),
                      ),
                      Expanded(
                        child: Slider(
                          value: quota.toDouble().clamp(0, max.toDouble()),
                          max: max <= 0 ? 1 : max.toDouble(),
                          divisions: max <= 0 ? 1 : max,
                          onChanged: max <= 0 ? null : (v) => setState(() => _drag = v.round()),
                          onChangeEnd: max <= 0 ? null : (v) => setQuota(v.round()),
                        ),
                      ),
                      IconButton(
                        tooltip: quota > 0 ? 'Stop Recruiting' : 'Recruit',
                        icon: Icon(
                          Icons.gps_fixed,
                          size: 34,
                          color: quota > 0 ? OriginalStyle.cdPrimary : style.greyText,
                        ),
                        onPressed: max <= 0 && quota == 0
                            ? null
                            : () {
                                setQuota(quota > 0 ? 0 : max);
                              },
                      ),
                    ],
                  ),
                  Text.rich(
                    TextSpan(
                      style: style.plain(color: style.greyText, size: 15),
                      children: [
                        const TextSpan(text: 'Budget: '),
                        TextSpan(text: '$budgetLeft', style: style.bold(size: 15)),
                        const TextSpan(text: '        Min. Prestige: '),
                        TextSpan(text: '${league.recruitPrestigeThreshold(r)}', style: style.bold(size: 15)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (canRecruit)
          _card(
            context,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 80,
                        child: Text(nilMoney(nilOffer), style: style.bold(size: 20, color: OriginalStyle.cdPrimary)),
                      ),
                      Expanded(
                        child: Slider(
                          value: nilOffer.toDouble().clamp(0, nilMax.toDouble()),
                          max: nilMax <= 0 ? 1 : nilMax.toDouble(),
                          divisions: nilSteps <= 0 ? 1 : nilSteps,
                          onChanged: nilMax <= 0 ? null : (v) => setState(() => _nilDrag = v.round()),
                          onChangeEnd: nilMax <= 0 ? null : (v) => setNil(v.round()),
                        ),
                      ),
                    ],
                  ),
                  Text.rich(
                    TextSpan(
                      style: style.plain(color: style.greyText, size: 15),
                      children: [
                        const TextSpan(text: 'NIL Offer   Value: '),
                        TextSpan(text: nilMoney(league.nilValue(r)), style: style.bold(size: 15)),
                        const TextSpan(text: '   Left: '),
                        TextSpan(
                          text: nilMoney(league.userNilAvailable + nilSaved - nilOffer),
                          style: style.bold(size: 15),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Paid from your NIL fund only if he commits.',
                      style: style.plain(color: style.greyText, size: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        _card(
          context,
          title: 'Information',
          Column(
            children: [
              style.statRow(r.isTransfer ? 'Transferring From' : 'School', r.highSchool),
              if (r.isTransfer && league.portalPlayers[r.transferPlayer] != null)
                style.statRow('Class', league.portalPlayers[r.transferPlayer]!.grade),
              style.statRow('Hometown', recruitHometown(league, r)),
              style.statRow('Position', r.position),
              style.statRow('Archetype', archetype),
            ],
          ),
        ),
        _card(
          context,
          title: 'Measurements',
          Column(children: [style.statRow('Height', recruitHeight(r)), style.statRow('Weight', r.weight)]),
        ),
        _card(
          context,
          title: 'Rankings',
          Column(
            children: [
              style.statRow('National Rank', '${r.natrank}'),
              style.statRow('Position Rank', '${r.posrank}'),
              style.statRow('${hs['state']} Rank', '${r.stateRank}'),
            ],
          ),
        ),
      ],
    );
  }
}

class _Ratings extends StatelessWidget {
  const _Ratings({required this.r});
  final Recruit r;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    Widget grade(String label, int v, {bool overall = false}) =>
        style.statRow(label, ratingDisplay(v, overall: overall));
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _card(
          context,
          title: 'Overview',
          Column(
            children: [
              grade('OVR', r.overall, overall: true),
              grade('OFF', r.offense, overall: true),
              grade('DEF', r.defense, overall: true),
            ],
          ),
        ),
        _card(
          context,
          title: 'Specific',
          Column(
            children: [
              grade('Shooting', r.sho),
              grade('Inside Shooting', r.ins),
              grade('Mid-Range Shooting', r.mid),
              grade('Outside Shooting', r.tpt),
              grade('Handling', r.drb),
              grade('Passing', r.pas),
              grade('Rebounding', r.reb),
              grade('Perimeter Defense', r.ped),
              grade('Interior Defense', r.ind),
              grade('Stealing', r.stl),
              grade('Blocking', r.blk),
              grade('Potential', r.pot),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.r});
  final Recruit r;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    return ListView(
      padding: const EdgeInsets.only(top: 8),
      children: [
        _card(
          context,
          title: 'Season Averages',
          Column(
            children: [
              style.statRow('PPG', '${r.ppg}'),
              style.statRow('APG', '${r.apg}'),
              style.statRow('RPG', '${r.rpg}'),
              style.statRow('SPG', '${r.spg}'),
              style.statRow('BPG', '${r.bpg}'),
            ],
          ),
        ),
      ],
    );
  }
}

/// _buildSchoolsRow: a card per recruiting school with the recruit's interest in it.
class _Schools extends StatelessWidget {
  const _Schools({required this.r});
  final Recruit r;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final shares = recruitSchoolShares(league, r);
    if (shares.isEmpty) return emptyNote(context, 'No Schools Recruiting');
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        for (final (s, pct) in shares)
          _card(
            context,
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: SchoolAvatar(s, size: 46),
              title: Text(s.school, style: style.bold(size: 18)),
              subtitle: Text(s.mascot, style: style.plain(size: 15)),
              trailing: Text(sharePercent(pct), style: style.plain(color: style.greyText, size: 17)),
              onTap: () => openSchool(context, s),
            ),
          ),
      ],
    );
  }
}
