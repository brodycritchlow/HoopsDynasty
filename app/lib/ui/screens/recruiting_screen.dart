import 'package:material_ui/material_ui.dart';

import 'custom_schedule_screen.dart';
import 'recruit_filter.dart';
import 'recruit_page.dart';
import '../../league/recruiting.dart';
import '../../model/recruit.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openPlayer, openSchool;
import 'loading_sim_screen.dart';
import 'offseason_screens.dart' show offseasonWeekTitle;

/// Recruiting (weeks 45-48): Prestige / Budget / Scholarships header, then Recruits, Targets, Commits,
/// Schools and Roster. "Advance" plays a recruiting week (LoadingRecruitingAdvance "Recruiting
/// Players..."); in week 48 "Done" signs the class (LoadingRecruitingProgress "Signing Recruits...")
/// and starts the new season.
class RecruitingScreen extends StatefulWidget {
  const RecruitingScreen({super.key});

  @override
  State<RecruitingScreen> createState() => _RecruitingScreenState();
}

class _RecruitingScreenState extends State<RecruitingScreen> {
  RecruitFilter _filter = RecruitFilter();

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

  void _openRecruit(Recruit r) {
    showRecruitSheet(context, r, onChanged: () => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final me = league.userSchool;
    final original = style.mode == UiMode.original;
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
          ])
            Expanded(
              child: Column(
                children: [
                  Text(label, style: style.plain(color: style.greyText, size: 16)),
                  Text(value, style: style.bold(size: 20)),
                ],
              ),
            ),
        ],
      ),
    );

    // _buildRecruitsRow: avatar, name (and the committed school), stars and "POS / height / weight",
    // "national rank (position rank)"; a target mark when the user spends on him
    Widget recruitRow(Recruit r) {
      final t = league.target(r, league.userSchoolId);
      final committedTo = r.isCommitted ? league.schoolById[r.committed] : null;
      final mineCommit = committedTo?.id == league.userSchoolId;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: recruitAvatar(league, r, scale: 1.3),
        title: Text(
          '${r.name}${committedTo == null ? '' : ' (${committedTo.abbr})'}',
          style: style.bold(size: 18, color: mineCommit ? OriginalStyle.cdPrimary : null),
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
            Text('${r.natrank} (${r.posrank})', style: style.plain(color: style.greyText, size: 16)),
          ],
        ),
        onTap: () => _openRecruit(r),
      );
    }

    List<Recruit> filtered(Iterable<Recruit> list) => [
      for (final r in list)
        if (_filter.matches(league, r)) r,
    ]..sort((a, b) => a.natrank.compareTo(b.natrank));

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
    final commits = filtered(league.committedTo(me.id));
    final bySchool = [...league.schools]
      ..sort((a, b) => league.recruitingClassRating(b.id).compareTo(league.recruitingClassRating(a.id)));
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
                      listOrEmpty(commits, 'No Commitments'),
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
                                      style: style
                                          .bold(size: 16)
                                          .copyWith(color: s.id == me.id ? OriginalStyle.cdPrimary : null),
                                    ),
                                    subtitle: Text(
                                      '${league.committedTo(s.id).length} commits',
                                      style: style.plain(size: 13),
                                    ),
                                    trailing: Text(
                                      league.recruitingClassRating(s.id).toStringAsFixed(3),
                                      style: style.plain(color: style.textColor, size: 14),
                                    ),
                                    onTap: () => openSchool(context, s),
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
              backgroundColor: original ? OriginalStyle.cdSecondary : null,
              foregroundColor: original ? Colors.white : null,
              onPressed: _advance,
              icon: Icon(review ? Icons.check : Icons.fast_forward),
              label: Text(
                review ? 'Done' : 'Advance',
                style: style.bold(size: 18, color: original ? Colors.white : null),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
