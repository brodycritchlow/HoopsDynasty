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
    final original = style.mode == UiMode.original;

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
        onTap: mine || refused || chance == null ? () => openSchool(context, s) : () => _apply(s),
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
