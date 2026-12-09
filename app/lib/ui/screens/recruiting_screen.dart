import 'package:material_ui/material_ui.dart';

import 'custom_schedule_screen.dart';
import 'recruit_filter.dart';
import 'recruit_page.dart';
import '../../league/league.dart';
import '../../league/nil.dart';
import '../../league/recruiting.dart';
import '../../league/transfers.dart';
import '../../model/recruit.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openPlayer, openSchool;
import 'loading_sim_screen.dart';
import 'offseason_screens.dart' show offseasonWeekTitle;
import 'transfer_screens.dart' show showTransferSummary;

/// Recruiting (weeks 45-48): Prestige / Budget / Scholarships header, then Recruits, Targets, Commits,
/// Schools and Roster. "Advance" plays a recruiting week (LoadingRecruitingAdvance "Recruiting
/// Players..."); in week 48 "Done" signs the class (LoadingRecruitingProgress "Signing Recruits...")
/// and starts the new season.
/// The user's commit rows' tint: his school's colour, semi-transparent. Dark colours (navy, maroon)
/// wash out to grey at a light tint, so they get a stronger one.
Color commitTint(School s, {required bool dark}) {
  final c = schoolColorSensitive(s, dark: dark);
  final lum = c.computeLuminance();
  return c.withValues(alpha: lum < 0.05 ? 0.45 : (lum < 0.15 ? 0.35 : 0.25));
}

/// A recruiting class in a half-page sheet (like the school sheet): the school's colours and name (tap
/// for the school page), its class rank, commits and rating, then each commit, best first (tap for him).
void showClassSheet(BuildContext context, School s, {int? rank}) {
  final style = context.style;
  final league = context.app.league!;
  final primary = schoolPrimary(s);
  final commits = league.committedTo(s.id)..sort((a, b) => a.natrank.compareTo(b.natrank));
  final walkOns = commits.where((r) => league.walkOns.contains(r.id)).length;
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: style.backColor,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: primary,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: SchoolAvatar(s, size: 48, white: true),
                title: Text(s.school, style: style.bold(size: 18, color: contrastOn(primary))),
                subtitle: Text(
                  [
                    if (rank != null) 'Class #$rank',
                    '${commits.length - walkOns} commits${walkOns > 0 ? ' + $walkOns walk-on${walkOns == 1 ? '' : 's'}' : ''}',
                    league.recruitingClassRating(s.id).toStringAsFixed(1),
                  ].join(' · '),
                  style: style.plain(size: 14, color: contrastOn(primary).withValues(alpha: 0.85)),
                ),
                trailing: Icon(Icons.arrow_forward, color: contrastOn(primary), size: 30),
                onTap: () {
                  Navigator.of(ctx).pop();
                  openSchool(context, s);
                },
              ),
            ),
            Flexible(
              child: commits.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('No Commitments', style: style.plain(color: style.greyText, size: 17)),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      children: [
                        for (final r in commits)
                          ListTile(
                            dense: true,
                            leading: recruitAvatar(league, r, scale: 1.1),
                            title: Text(
                              '${recruitName(r)}${league.walkOns.contains(r.id) ? ' (walk-on)' : ''}',
                              style: style.bold(size: 16),
                            ),
                            subtitle: Row(
                              children: [
                                RecruitStars(r, size: 13),
                                Flexible(
                                  child: Text(
                                    '   ${r.position} / ${recruitHeight(r)} / ${r.weight}',
                                    overflow: TextOverflow.ellipsis,
                                    style: style.plain(color: style.greyText, size: 13),
                                  ),
                                ),
                              ],
                            ),
                            trailing: Text(
                              r.natrank > league.recruits.length ? 'NR' : '${r.natrank} (${r.posrank})',
                              style: style.plain(color: style.greyText, size: 15),
                            ),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              openRecruit(context, r);
                            },
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class RecruitingScreen extends StatefulWidget {
  const RecruitingScreen({super.key});

  @override
  State<RecruitingScreen> createState() => _RecruitingScreenState();
}

class _RecruitingScreenState extends State<RecruitingScreen> {
  RecruitFilter _filter = RecruitFilter();

  @override
  void initState() {
    super.initState();
    // who left at retention, once (also after the app was closed before it showed)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showTransferSummary(context);
    });
  }

  /// The lists' order (not in the original, which listed by rank only).
  _Sort _sort = _Sort.rank;

  Future<void> _loading(String title, void Function() work) {
    final app = context.app;
    return Navigator.of(context).push(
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
  }

  Future<void> _advance() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    if (league.inRecruiting) {
      if (league.userBudget > 0 && league.userWeek < Recruiting.recruitingReviewWeek - 1) {
        final style = context.style;
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: style.frontColor,
            content: Text(
              'Are you sure you would like to continue? You have not used all your recruiting points.',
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
      await _loading('Recruiting Players...', league.advanceRecruitingWeek);
      if (!mounted) return;
      app.leagueChanged(save: false);
      setState(() {});
      return;
    }
    // Review week: sign the class, then the custom schedule (week 49)
    await _loading('Signing Recruits...', league.coachRecruitingUpdate);
    app.leagueChanged(save: false);
    if (!mounted) return;
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const CustomScheduleScreen()));
  }

  /// The NIL header cell: where this offseason's fund came from and what is promised.
  void _nilReport(League league) {
    final style = context.style;
    final r = league.userNilReport;
    Widget row(String label, int v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: style.plain(color: style.textColor, size: 16)),
          ),
          Text(nilMoney(v), style: bold ? style.bold(size: 16) : style.plain(color: style.textColor, size: 16)),
        ],
      ),
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        title: Text('NIL Fund', style: style.bold(size: 20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row('Collective', r['base'] ?? 0),
            row('Home gates', r['gate'] ?? 0),
            row('Buy games', r['buyGames'] ?? 0),
            row('Carried over', r['carry'] ?? 0),
            if ((r['boosters'] ?? 0) > 0) row('Booster drive', r['boosters']!),
            const Divider(),
            row('Fund', league.nilFund[league.userSchoolId] ?? 0, bold: true),
            row('Offered', league.userNilOutstanding()),
            row('Available', league.userNilAvailable, bold: true),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Offers are paid only when a recruit commits. A quarter of what is left carries into next year.',
                style: style.plain(color: style.greyText, size: 13),
              ),
            ),
          ],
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

  void _openRecruit(Recruit r) {
    showRecruitSheet(context, r, onChanged: () => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final me = league.userSchool;
    final review = !league.inRecruiting;

    // the band under the tabs: Scholarships, Prestige, Budget
    Widget header() => Container(
      color: style.frontColor,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final (label, value) in [
            ('Scholarships', '${13 - league.scholarshipsUsed(me)}'),
            ('Prestige', '${me.prestige}'),
            ('Budget', '${league.userBudget}'),
            ('NIL', nilMoney(league.userNilAvailable)),
          ])
            Expanded(
              child: InkWell(
                onTap: label == 'NIL' ? () => _nilReport(league) : null,
                child: Column(
                  children: [
                    Text(label, style: style.plain(color: style.greyText, size: 16)),
                    Text(value, style: style.bold(size: 20)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    final mine = schoolColorSensitive(me, dark: style.dark);

    // _buildRecruitsRow: avatar, name (and the committed school), stars and "POS / height / weight",
    // "national rank (position rank)"; a target mark when the user spends on him
    // the sort's values, computed only for the recruits listed
    final interest = <int, int>{};
    final chance = <int, double>{};
    double chanceOf(Recruit r) => chance[r.id] ??= league.target(r, me.id) == null
        ? 0.0
        : recruitSchoolShares(league, r).where((e) => e.$1.id == me.id).map((e) => e.$2).firstOrNull ?? 0.0;
    List<Recruit> sorted(List<Recruit> list) {
      if (_sort == _Sort.interest) {
        interest.addAll(league.userInterestScores(list.where((r) => !interest.containsKey(r.id))));
      }
      int byRank(Recruit a, Recruit b) => a.natrank.compareTo(b.natrank);
      int then(int c, Recruit a, Recruit b) => c != 0 ? c : byRank(a, b);
      return list..sort(
        (a, b) => switch (_sort) {
          _Sort.rank => byRank(a, b),
          _Sort.interest => then(interest[b.id]!.compareTo(interest[a.id]!), a, b),
          _Sort.chance => then(chanceOf(b).compareTo(chanceOf(a)), a, b),
          _Sort.overall => then(b.overall.compareTo(a.overall), a, b),
          _Sort.potential => then(b.pot.compareTo(a.pot), a, b),
        },
      );
    }

    /// The row's right-hand value for the current sort.
    String sortValue(Recruit r) => switch (_sort) {
      _Sort.rank => '${r.natrank} (${r.posrank})',
      _Sort.interest => 'Int. ${interest[r.id] ?? league.userInterestScores([r])[r.id]}',
      _Sort.chance => sharePercent(chanceOf(r)),
      _Sort.overall => 'OVR ${ratingDisplay(r.overall, overall: true)}',
      _Sort.potential => 'POT ${ratingDisplay(r.pot)}',
    };

    // a recruit the user pursued who signed elsewhere (walk-ons are not lost recruits)
    bool isLost(Recruit r) =>
        r.isCommitted && r.committed != me.id && !league.walkOns.contains(r.id) && league.userPursued(r);

    Widget recruitRow(Recruit r) {
      final t = league.target(r, league.userSchoolId);
      final committedTo = r.isCommitted ? league.schoolById[r.committed] : null;
      final mineCommit = committedTo?.id == league.userSchoolId;
      final lostCommit = committedTo != null && !mineCommit && isLost(r);
      // the user's commits: the whole row tinted with the school colour, text as usual
      final fill = mineCommit ? commitTint(me, dark: style.dark) : null;
      return ListTile(
        tileColor: fill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: recruitAvatar(league, r, scale: 1.3),
        title: Text(
          '${recruitName(r)}${committedTo == null ? '' : ' (${committedTo.abbr})'}',
          style: style.bold(size: 18, color: lostCommit ? Colors.red : null),
        ),
        subtitle: Row(
          children: [
            RecruitStars(r),
            Flexible(
              child: Text(
                '    ${r.position} / ${recruitHeight(r)} / ${r.weight}',
                overflow: TextOverflow.ellipsis,
                style: style.plain(color: style.greyText, size: 15),
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (t != null && t.quota > 0) ...[
              const Icon(Icons.gps_fixed, size: 16, color: OriginalStyle.cdPrimary),
              const SizedBox(width: 6),
            ],
            Text(sortValue(r), style: style.plain(color: style.greyText, size: 16)),
          ],
        ),
        onTap: () => _openRecruit(r),
      );
    }

    List<Recruit> filtered(Iterable<Recruit> list) => sorted([
      for (final r in list)
        if (_filter.matches(league, r)) r,
    ]);

    Widget listOrEmpty(List<Recruit> list, String empty) => list.isEmpty
        ? Center(
            child: Text(empty, style: style.plain(color: style.greyText, size: 18)),
          )
        : ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              style.section(children: [for (final r in list.take(300)) recruitRow(r)]),
            ],
          );

    // every recruit; "Non-Committed" in the filter hides the ones who have committed
    final uncommitted = filtered(league.recruits);
    final targets = filtered(league.recruits.where((r) => !r.isCommitted && (league.target(r, me.id)?.quota ?? 0) > 0));
    // the Commits tab ignores the filter (Non-Committed / Affordable would hide the user's own commits);
    // recruits the user pursued who signed elsewhere follow under "Lost"
    final commits = sorted([...league.committedTo(me.id)]);
    final lost = [
      for (final r in league.recruits)
        if (isLost(r)) r,
    ]..sort((a, b) => a.natrank.compareTo(b.natrank));
    // players from the user's old school who want to follow him (until they sign with him: then Committed)
    final following = [
      for (final r in league.recruits)
        if (league.coachFollowers.contains(r.id) && r.committed != me.id) r,
    ]..sort((a, b) => a.natrank.compareTo(b.natrank));
    // the recruiting class rankings (Schools tab, review week only): each rating computed once
    final classRating = review
        ? {for (final s in league.schools) s.id: league.recruitingClassRating(s.id)}
        : const <int, double>{};
    final bySchool = review
        ? ([...league.schools]..sort((a, b) => classRating[b.id]!.compareTo(classRating[a.id]!)))
        : const <School>[];
    final roster = [...league.rosters[me.id]!]
      ..sort(
        (a, b) => a.positionid != b.positionid ? a.positionid.compareTo(b.positionid) : b.overall.compareTo(a.overall),
      );

    return TutorialOverlay(
      show: !app.tutorialSeen('recruiting'),
      title: 'Welcome to recruiting!',
      body:
          'Here is where you build your team for the future. To recruit a player, open him and set how many of your '
          'budget points to spend on him each week. The more you spend, and the more he likes your school, the more '
          'likely he is to commit. Press "Advance" to move to the next recruiting week.',
      onOk: () => app.markTutorialSeen('recruiting'),
      child: PopScope(
        canPop: false,
        child: DefaultTabController(
          length: review ? 5 : 4,
          child: Scaffold(
            backgroundColor: style.backColor,
            appBar: AppBar(
              elevation: 0,
              scrolledUnderElevation: 0,
              automaticallyImplyLeading: false,
              backgroundColor: style.backColor,
              centerTitle: true,
              title: Text(offseasonWeekTitle(league.userWeek), style: style.plain(color: style.textColor, size: 22)),
              actions: [
                PopupMenuButton<_Sort>(
                  tooltip: 'Sort',
                  icon: Icon(Icons.sort, size: 30, color: _sort == _Sort.rank ? null : OriginalStyle.cdPrimary),
                  initialValue: _sort,
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => [
                    for (final v in _Sort.values)
                      CheckedPopupMenuItem(value: v, checked: v == _sort, child: Text(v.label)),
                  ],
                ),
                IconButton(
                  tooltip: 'Filter',
                  icon: Icon(_filter.isDefault ? Icons.filter_list : Icons.filter_alt, size: 30),
                  onPressed: () async {
                    final f = await showRecruitFilter(context, _filter);
                    if (f != null && mounted) setState(() => _filter = f);
                  },
                ),
              ],
              bottom: TabBar(
                indicatorColor: style.textColor,
                labelColor: style.textColor,
                unselectedLabelColor: style.greyText,
                labelStyle: style.bold(size: 15),
                unselectedLabelStyle: style.plain(size: 15),
                // the recruiting class rankings (Schools) only in the review week
                tabs: [
                  const Tab(text: 'Recruits'),
                  const Tab(text: 'Targets'),
                  const Tab(text: 'Commits'),
                  if (review) const Tab(text: 'Schools'),
                  const Tab(text: 'Roster'),
                ],
              ),
            ),
            body: Column(
              children: [
                header(),
                Expanded(
                  child: TabBarView(
                    children: [
                      listOrEmpty(uncommitted, 'No Matching Recruits'),
                      listOrEmpty(targets, 'No Targeted Recruits'),
                      commits.isEmpty && lost.isEmpty && following.isEmpty && league.userTransfersOut.isEmpty
                          ? listOrEmpty(commits, 'No Commitments')
                          : ListView(
                              padding: const EdgeInsets.only(bottom: 96),
                              children: [
                                style.section(
                                  title: 'Committed',
                                  children: commits.isEmpty
                                      ? [ListTile(title: Text('No Commitments', style: style.plain(size: 16)))]
                                      : [for (final r in commits) recruitRow(r)],
                                ),
                                if (lost.isNotEmpty)
                                  style.section(title: 'Lost', children: [for (final r in lost) recruitRow(r)]),
                                if (following.isNotEmpty)
                                  style.section(
                                    title: 'Wants to Follow',
                                    children: [for (final r in following) recruitRow(r)],
                                  ),
                                // the user's players who entered the transfer portal, and where they stand
                                if (league.userTransfersOut.isNotEmpty)
                                  style.section(
                                    title: 'Transferred Out',
                                    children: league.userTransfersOut.isEmpty
                                        ? [
                                            ListTile(
                                              title: Text('Nobody transferred out', style: style.plain(size: 16)),
                                            ),
                                          ]
                                        : [
                                            for (final id in league.userTransfersOut)
                                              if (league.playerById(id) ?? league.formerPlayers[id] case final p?)
                                                ListTile(
                                                  leading: PlayerAvatar(
                                                    appearance: p.appearance,
                                                    jersey: p.jersey,
                                                    school: league.schoolById[p.schoolid] ?? me,
                                                  ),
                                                  title: Text(p.name, style: style.bold(size: 17)),
                                                  subtitle: Text(
                                                    '${p.position} · ${p.grade} · ${p.overall} OVR',
                                                    style: style.plain(size: 13),
                                                  ),
                                                  trailing: Text(
                                                    league.transferOutStatus(id),
                                                    style: style.bold(size: 14, color: style.textColor),
                                                  ),
                                                  onTap: () {
                                                    final r = league.recruits
                                                        .where((r) => r.transferPlayer == id)
                                                        .firstOrNull;
                                                    r != null ? _openRecruit(r) : openPlayer(context, p);
                                                  },
                                                ),
                                          ],
                                  ),
                              ],
                            ),
                      if (review)
                        ListView(
                          padding: const EdgeInsets.only(bottom: 96),
                          children: [
                            style.section(
                              title: 'Recruiting Class',
                              children: [
                                for (final (i, s) in bySchool.take(50).indexed)
                                  ListTile(
                                    dense: true,
                                    leading: SizedBox(width: 30, child: Text('${i + 1}', style: style.bold(size: 15))),
                                    title: Text(
                                      s.school,
                                      style: style.bold(size: 16).copyWith(color: s.id == me.id ? mine : null),
                                    ),
                                    subtitle: Text(
                                      '${league.committedTo(s.id).length} commits',
                                      style: style.plain(size: 13),
                                    ),
                                    trailing: Text(
                                      (classRating[s.id] ?? league.recruitingClassRating(s.id)).toStringAsFixed(1),
                                      style: style.plain(color: style.textColor, size: 14),
                                    ),
                                    onTap: () => showClassSheet(context, s, rank: i + 1),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ListView(
                        padding: const EdgeInsets.only(bottom: 96),
                        children: [
                          style.section(
                            children: [
                              for (final p in roster)
                                ListTile(
                                  dense: true,
                                  leading: SizedBox(width: 34, child: Text(p.position, style: style.bold(size: 15))),
                                  title: Text(p.name, style: style.bold(size: 16)),
                                  subtitle: Text(
                                    '${p.grade} · ${p.overall} OVR · ${p.pot} POT',
                                    style: style.plain(size: 13),
                                  ),
                                  onTap: () => openPlayer(context, p),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
            floatingActionButton: FloatingActionButton.extended(
              heroTag: null,
              backgroundColor: OriginalStyle.cdSecondary,
              foregroundColor: Colors.white,
              onPressed: _advance,
              icon: Icon(review ? Icons.check : Icons.fast_forward),
              label: Text(review ? 'Done' : 'Advance', style: style.bold(size: 18, color: Colors.white)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The recruiting lists' sort orders.
enum _Sort {
  rank('Rank'),
  interest('Interest in You'),
  chance('Your Chance'),
  overall('Overall'),
  potential('Potential');

  const _Sort(this.label);
  final String label;
}
