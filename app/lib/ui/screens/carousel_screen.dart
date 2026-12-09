import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../league/carousel.dart';
import '../../league/nil.dart';
import '../../league/rankings.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openSchool;
import 'loading_sim_screen.dart';
import 'offseason_screens.dart' show DraftResultsScreen;

/// Carousel (week 43): Available Jobs (retired = umbrella, fired = flame, NBA = airplane) with the user's
/// chance and Apply; then who was fired, retired, left for the NBA and sits on the hot seat.
/// Continue runs the carousel (LoadingDraftProgress "Drafting Players...") and opens the draft.
class CarouselScreen extends StatefulWidget {
  const CarouselScreen({super.key});

  @override
  State<CarouselScreen> createState() => _CarouselScreenState();
}

class _CarouselScreenState extends State<CarouselScreen> {
  /// _buildFilter: Sort By Program Rating, Prestige or Interest (the user's chance); NIL (not in the
  /// original) sorts by the coming NIL fund.
  String _sort = 'Program Rating';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final league = context.app.league!;
      final week = league.carousel;
      if (week != null && week.userFired && !week.newCoach && mounted) {
        _message(
          'After a disappointing season, ${league.userSchool.school} has decided to let you go. You can apply '
          'for another position now.',
        );
      }
    });
  }

  Future<void> _message(String text) {
    final style = context.style;
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        content: Text(text, style: style.plain(color: style.textColor, size: 17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('OK', style: style.plain()),
          ),
        ],
      ),
    );
  }

  Future<void> _apply(School s) async {
    final app = context.app;
    final league = app.league!;
    final style = context.style;
    if (!league.applyForJob(s.id)) {
      setState(() {});
      await _message('${s.school} has decided to go in a different direction.');
      _fallbackIfStuck();
      await app.save();
      return;
    }
    final accept = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        content: Text(
          'Congratulations! ${s.school} has offered you their head coaching job. Do you accept their offer?',
          style: style.plain(color: style.textColor, size: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Decline', style: style.plain()),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Accept', style: style.bold()),
          ),
        ],
      ),
    );
    if (!mounted) return;
    accept == true ? league.acceptOffer() : league.declineOffer();
    if (accept != true) _fallbackIfStuck();
    app.leagueChanged();
    setState(() {});
  }

  /// The job next to the user's school (not in the original): the program, money, roster and history side
  /// by side, the better side of each row highlighted, with the user's chance and Apply. A fired coach
  /// sees the job alone.
  Future<void> _compare(School job, {required int? chance, required int nilFund, required int myNil}) async {
    final league = context.app.league!;
    final style = context.style;
    final week = league.carousel!;
    final mine = week.userFired ? null : league.userSchool;
    final canApply = chance != null && !week.applied.contains(job.id);

    // the best eight players who aren't seniors (the seniors are leaving)
    double returning(School s) {
      final r = league.rosters[s.id]!.where((p) => p.gradeid < 4).map((p) => p.overall).toList()
        ..sort((a, b) => b.compareTo(a));
      final top = r.take(8).toList();
      return top.isEmpty ? 0 : top.reduce((a, b) => a + b) / top.length;
    }

    int bids(School s) => league.historyOf(s.id).reversed.take(5).where((h) => h.round > 0).length;

    // (label, current, job, which is better: 1 higher, -1 lower, 0 neither)
    final rows = <(String, String, String, int)>[];
    void add(String label, num? a, num b, {int better = 1, String Function(num)? show}) {
      String f(num v) => show?.call(v) ?? (v is double ? v.toStringAsFixed(1) : '$v');
      rows.add((label, a == null ? '-' : f(a), f(b), a == null || a == b ? 0 : ((b > a) == (better > 0) ? 1 : -1)));
    }

    rows.add(('Record', mine?.record ?? '-', job.record, 0));
    add('NET Rank', mine?.nationalRanking, job.nationalRanking, better: -1);
    add('Prestige', mine?.prestige, job.prestige);
    add('Program Rating', mine == null ? null : league.programRating(mine), league.programRating(job));
    rows.add(('Conference', mine?.conference ?? '-', job.conference, 0));
    add('Conf. Prestige', mine == null ? null : league.conferencePrestige(mine), league.conferencePrestige(job));
    add('NIL Fund', mine == null ? null : myNil, nilFund, show: (v) => nilMoney(math.max(0, v.toInt())));
    add('Returning Talent', mine == null ? null : returning(mine), returning(job));
    add('Tourney Bids (5 yrs)', mine == null ? null : bids(mine), bids(job));
    add('Final Fours', mine?.finalFours, job.finalFours);
    add('National Titles', mine?.nationalTitles, job.nationalTitles);

    final up = Colors.green.shade600, down = style.greyText;
    Widget head(School? s, String caption) => Expanded(
      child: Column(
        children: [
          if (s != null) SchoolAvatar(s, size: 48) else const SizedBox(height: 48),
          const SizedBox(height: 6),
          Text(s?.school ?? 'No School', textAlign: TextAlign.center, style: style.bold(size: 16)),
          Text(caption, style: style.plain(size: 13)),
        ],
      ),
    );
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: style.backColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  head(mine, 'Your School'),
                  Text('vs.', style: style.plain(size: 16)),
                  head(job, 'Open Job'),
                ],
              ),
              const SizedBox(height: 8),
              style.section(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  for (final (label, a, b, better) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              a,
                              style: better < 0
                                  ? style.bold(size: 15, color: up)
                                  : style.plain(color: style.textColor, size: 15),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: style.plain(color: down, size: 13),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              b,
                              textAlign: TextAlign.right,
                              style: better > 0
                                  ? style.bold(size: 15, color: up)
                                  : style.plain(color: style.textColor, size: 15),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(ctx).pop(false);
                        openSchool(context, job);
                      },
                      child: Text('View School', style: style.plain(size: 16)),
                    ),
                  ),
                  if (canApply)
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: OriginalStyle.cdSecondary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: Text('Apply · $chance%', style: style.bold(size: 16, color: Colors.white)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (apply == true && mounted) await _apply(job);
  }

  /// A fired coach who has been turned down everywhere takes the lowest open job (not in the original,
  /// which leaves the coach unemployed; see docs/open_issues.md).
  void _fallbackIfStuck() {
    final league = context.app.league!;
    final week = league.carousel!;
    if (!week.userFired) return;
    final left = week.vacancies.where((id) => !week.applied.contains(id) && id != league.userSchoolId);
    if (left.isNotEmpty) return;
    final worst = [...week.vacancies.where((id) => id != league.userSchoolId)]
      ..sort(
        (a, b) => league.programRating(league.schoolById[a]!).compareTo(league.programRating(league.schoolById[b]!)),
      );
    if (worst.isEmpty) return;
    week.offer = worst.first;
    league.acceptOffer();
  }

  Future<void> _continue() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    if (league.carousel?.userFired ?? false) {
      await _message('You need a new job first: apply for one of the open positions.');
      return;
    }
    await nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Drafting Players...',
          work: () async {
            league.finishCarousel();
            await app.save();
          },
        ),
      ),
    );
    if (!mounted) return;
    app.leagueChanged(save: false);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const DraftResultsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final week = league.carousel;

    // each school's NIL fund for the coming recruiting class: granted from these same figures when
    // recruiting opens (league/nil.dart grantNilFunds)
    int nil(int id) {
      final i = league.nilIncome(league.schoolById[id]!);
      return i.base + i.gate + i.buyGames + i.carry;
    }

    List<int> sortedJobs() {
      int key(int id) {
        final s = league.schoolById[id]!;
        return switch (_sort) {
          'Prestige' => s.prestige,
          'NIL' => nil(id),
          'Interest' => week!.chances[id] ?? -1,
          _ => league.programRating(s),
        };
      }

      return [...week!.vacancies]..sort((a, b) => key(b).compareTo(key(a)));
    }

    // CarouselState row: school, its record, and the user's chance in a ring of the school's colour
    Widget job(int id) {
      final s = league.schoolById[id]!;
      final mine = id == league.userSchoolId && !week!.userFired;
      final chance = mine ? null : week!.chances[id];
      final refused = week.applied.contains(id);
      final ring = schoolColorSensitive(s, dark: style.dark);
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: SchoolAvatar(s, size: 44),
        title: Text(s.school, style: style.bold(size: 18)),
        subtitle: Text(
          '${s.ssnw}-${s.ssnl} · Prestige ${s.prestige} · NIL ${nilMoney(math.max(0, nil(id)))}',
          style: style.plain(size: 15),
        ),
        trailing: SizedBox(
          width: 46,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (chance != null && !refused)
                CircularProgressIndicator(
                  value: chance / 100,
                  strokeWidth: 2.5,
                  color: ring,
                  backgroundColor: Colors.transparent,
                ),
              Text(
                mine ? '-' : (refused ? 'X' : '${chance ?? 0}'),
                style: style.bold(size: 16, color: refused ? style.greyText : style.textColor),
              ),
            ],
          ),
        ),
        // a job: the comparison with the user's school (Apply from there); the user's own school: its page
        onTap: mine
            ? () => openSchool(context, s)
            : () => _compare(
                s,
                chance: refused ? null : chance,
                nilFund: nil(id),
                myNil: week.userFired ? 0 : nil(league.userSchoolId),
              ),
        onLongPress: () => openSchool(context, s),
      );
    }

    return TutorialOverlay(
      show: !app.tutorialSeen('carousel'),
      title: 'Want a new job?',
      body:
          'Here you can apply for open coaching positions around the nation. Open positions are marked by coaches '
          'that have retired (umbrella) or been fired (flame). Schools will consider your career accomplishments and '
          'how much you have improved your current school before deciding whether to offer you the job. You are given '
          'an option to accept or decline the offer.',
      onOk: () => app.markTutorialSeen('carousel'),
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
            title: Text('Available Jobs', style: style.plain(color: style.textColor, size: 22)),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: Container(
                color: style.frontColor,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                height: 60,
                child: Row(
                  children: [
                    Text('Sort By:', style: style.plain(color: style.greyText, size: 17)),
                    const Spacer(),
                    Flexible(
                      flex: 3,
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: _sort,
                        dropdownColor: style.frontColor,
                        style: style.plain(color: style.greyText, size: 17),
                        items: [
                          for (final o in const ['Program Rating', 'Prestige', 'NIL', 'Interest'])
                            DropdownMenuItem(value: o, child: Text(o)),
                        ],
                        onChanged: (v) => setState(() => _sort = v!),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          body: week == null || week.vacancies.isEmpty
              ? Center(
                  child: Text('No open positions', style: style.plain(color: style.greyText, size: 18)),
                )
              : ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 96),
                  children: [for (final id in sortedJobs()) job(id)],
                ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            backgroundColor: OriginalStyle.cdSecondary,
            foregroundColor: Colors.white,
            onPressed: _continue,
            icon: const Icon(Icons.arrow_forward),
            label: Text('Continue', style: style.bold(size: 18, color: Colors.white)),
          ),
        ),
      ),
    );
  }
}
