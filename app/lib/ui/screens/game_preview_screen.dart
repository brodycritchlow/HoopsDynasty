import '../../league/nit.dart';

import 'package:material_ui/material_ui.dart';

import '../../create/schedule_create.dart';
import '../../league/archive.dart';
import '../../league/league.dart';
import '../../league/midseason.dart';
import '../../league/prediction.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openGame, openSchool, tournamentSeed;
import 'page_sections.dart' show emptyNote;

void openPreview(BuildContext context, School home, School away, int week) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => GamePreviewScreen(home: home, away: away, week: week),
  ),
);

/// GamePreview: "HOME vs. AWAY" over both schools (record, week), then Predictions (win ring, and the
/// sportsbook line: spread, total, moneyline; not in the original, which showed the score and O/U), Team Preview (per-game stats side by side) and Matchup (series record, previous games).
/// Width of one betting line column.
const _lineCell = 78.0;

class GamePreviewScreen extends StatelessWidget {
  const GamePreviewScreen({super.key, required this.home, required this.away, required this.week});
  final School home, away;
  final int week;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final p = league.matchupPrediction(home, away);
    // every season's meetings: archived seasons from their results, the box score read back on tap
    final meetings = league.meetings(home.id, away.id);
    final hw = meetings.where((g) => g.wonBy(home.id)).length;
    final hp = league.teamPreview(home), ap = league.teamPreview(away);
    final homeFav = p.homePercentage >= 0.5;
    final favPct = ((homeFav ? p.homePercentage : 1 - p.homePercentage) * 100).round();
    final homeColor = schoolColorSensitive(home, dark: style.dark),
        awayColor = schoolColorSensitive(away, dark: style.dark);

    Widget card(String title, Widget child) => Card(
      color: style.frontColor,
      elevation: 6,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        child: Column(
          children: [
            Text(title, style: style.plain(color: style.greyText, size: 20)),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
    String seededName(School s) {
      final seed = tournamentSeed(league, s, week);
      return seed != null && seed > 0 ? '($seed) ${s.school}' : s.school;
    }

    Widget teamRow(School s, String value, {double size = 30}) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SchoolAvatar(s, size: 48),
      title: Text(seededName(s), style: style.bold(size: 18)),
      trailing: Text(value, style: style.bold(size: size)),
      onTap: () => openSchool(context, s),
    );
    Widget statRow(String label, String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 70, child: Text(a, style: style.bold(size: 15))),
          Expanded(
            child: Text(label, textAlign: TextAlign.center, style: style.plain(size: 14)),
          ),
          SizedBox(
            width: 70,
            child: Text(b, textAlign: TextAlign.right, style: style.bold(size: 15)),
          ),
        ],
      ),
    );
    String f(double v) => v.toStringAsFixed(1);
    final line = p.line;
    final neutral = week <= regularSeasonFinaleWeek ? league.isNeutralSite(week, home.id, away.id) : true;
    // one sportsbook button: the number over its price
    Widget lineCell(String top, String? bottom) => Container(
      width: _lineCell - 6,
      // one height for every box: the moneyline (no price under it) is centred in the same size
      height: 50,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: style.backColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: style.greyText.withValues(alpha: 0.25)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(top, style: style.bold(size: 15)),
          if (bottom != null) Text(bottom, style: style.plain(color: style.greyText, size: 12)),
        ],
      ),
    );
    Widget lineRow(School s, double spread, String side, int money, {required bool at}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => openSchool(context, s),
              child: Row(
                children: [
                  SchoolAvatar(s, size: 34),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${at ? '@ ' : ''}${s.abbr}',
                      overflow: TextOverflow.ellipsis,
                      style: style.bold(size: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
          lineCell(BettingLine.spreadText(spread), BettingLine.oddsText(BettingLine.juice)),
          lineCell('$side ${BettingLine.totalText(line.total)}', BettingLine.oddsText(BettingLine.juice)),
          lineCell(BettingLine.oddsText(money), null),
        ],
      ),
    );

    final predictions = ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        card(
          'Win Prediction',
          Row(
            children: [
              Expanded(
                child: Text(
                  away.abbr,
                  textAlign: TextAlign.center,
                  style: style.plain(size: 18, color: awayColor),
                ),
              ),
              SizedBox(
                width: 120,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: p.homePercentage,
                        strokeWidth: 5,
                        color: homeColor,
                        backgroundColor: awayColor,
                      ),
                    ),
                    Text('$favPct', style: style.bold(size: 44, color: homeFav ? homeColor : awayColor)),
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  home.abbr,
                  textAlign: TextAlign.center,
                  style: style.plain(size: 18, color: homeColor),
                ),
              ),
            ],
          ),
        ),
        card(
          'Betting Line',
          Column(
            children: [
              Row(
                children: [
                  const Expanded(child: SizedBox()),
                  for (final h in ['SPREAD', 'TOTAL', 'MONEY'])
                    SizedBox(
                      width: _lineCell,
                      child: Text(
                        h,
                        textAlign: TextAlign.center,
                        style: style.plain(color: style.greyText, size: 12).copyWith(letterSpacing: 0.8),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              // sportsbooks list the away team first, the home team under it with "@"
              lineRow(away, line.awaySpread, 'O', line.awayMoneyline, at: false),
              lineRow(home, line.homeSpread, 'U', line.homeMoneyline, at: true),
              const SizedBox(height: 8),
              Text(
                neutral ? 'Neutral site' : 'Projected: ${home.abbr} ${p.homePoints}, ${away.abbr} ${p.awayPoints}',
                style: style.plain(color: style.greyText, size: 13),
              ),
            ],
          ),
        ),
      ],
    );

    final teamPreview = ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        card(
          'Team Preview',
          Column(
            children: [
              statRow('', away.abbr, home.abbr),
              for (final (k, label) in [
                ('ppg', 'PPG'),
                ('papg', 'PAPG'),
                ('rpg', 'RPG'),
                ('apg', 'APG'),
                ('spg', 'SPG'),
                ('bpg', 'BPG'),
                ('topg', 'TOPG'),
              ])
                statRow(label, f(ap[k]), f(hp[k])),
              statRow('FG%', '${f(ap['fgp'])}%', '${f(hp['fgp'])}%'),
              statRow('3P%', '${f(ap['tpp'])}%', '${f(hp['tpp'])}%'),
              statRow('FT%', '${f(ap['ftp'])}%', '${f(hp['ftp'])}%'),
            ],
          ),
        ),
      ],
    );

    final matchup = ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        card('Series Record', statRow('All-time', '${meetings.length - hw}', '$hw')),
        card(
          'Previous Games',
          meetings.isEmpty
              ? emptyNote(context, 'No Previous Games')
              : Column(
                  children: [
                    for (final g in meetings.take(10))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Text('${g.season + 2018}', style: style.bold(size: 14)),
                        title: Text(
                          '${league.schoolById[g.winner]?.school ?? ''} won ${g.scoreFor(g.winner)}',
                          style: style.plain(color: style.textColor, size: 14),
                        ),
                        subtitle: Text(
                          g.firstFour ? 'First Four' : (g.nit ? nitWeekName(g.week) : weekName(g.week)),
                          style: style.plain(size: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final played = await league.loadGame(g);
                          if (!context.mounted) return;
                          if (played == null) {
                            messenger.showSnackBar(const SnackBar(content: Text('This box score is not available')));
                            return;
                          }
                          openGame(context, played);
                        },
                      ),
                  ],
                ),
        ),
      ],
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          foregroundColor: style.greyText,
          centerTitle: true,
          title: Text('${home.abbr} vs. ${away.abbr}', style: style.plain(color: style.textColor, size: 22)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(200),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            teamRow(home, '${home.ssnw}-${home.ssnl}', size: 32),
                            teamRow(away, '${away.ssnw}-${away.ssnl}', size: 32),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        (league.nitGameLabel(home.id, week) ?? weekName(week)).replaceFirst(' ', '\n'),
                        textAlign: TextAlign.center,
                        style: style.plain(color: style.greyText, size: 16),
                      ),
                    ],
                  ),
                ),
                TabBar(
                  indicatorColor: style.textColor,
                  labelColor: style.textColor,
                  unselectedLabelColor: style.greyText,
                  labelStyle: style.plain(size: 16),
                  unselectedLabelStyle: style.plain(size: 16),
                  tabs: const [
                    Tab(text: 'Predictions'),
                    Tab(text: 'Team Preview'),
                    Tab(text: 'Matchup'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(children: [predictions, teamPreview, matchup]),
      ),
    );
  }
}

/// navSchool's quick view (the opponent tapped on the dashboard / schedule): the school's colours,
/// conference, last and next game, record and rankings, ratings, per-game stats, and Game Preview.
void showSchoolSheet(BuildContext context, School s) {
  final style = context.style;
  final league = context.app.league!;
  final primary = schoolPrimary(s), secondary = schoolSecondary(s);
  String abbrOf(PlayedGame? g) {
    if (g == null) return '--';
    return (g.home.id == s.id ? g.away : g.home).abbr;
  }

  final played = league.seasonGames(s.id)..sort((a, b) => a.week.compareTo(b.week));
  final last = played.isEmpty ? null : played.last;
  Matchup? next;
  for (var w = league.userWeek; w <= nationalChampionshipWeek && next == null; w++) {
    final m = league.scheduledGame(s.id, w);
    if (m != null && league.playedGame(s.id, w) == null) next = m;
  }
  final nextOpp = next == null ? null : (next.home.id == s.id ? next.away : next.home);
  final games = s.ssnw + s.ssnl;
  final pg = league.teamPreview(s);
  final seed = league.seedLabel(s);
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
            color: primary,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: SchoolAvatar(s, size: 48, white: true),
              title: Text(s.school, style: style.bold(size: 18, color: contrastOn(primary))),
              trailing: Icon(Icons.arrow_forward, color: contrastOn(primary), size: 30),
              onTap: () {
                Navigator.of(ctx).pop();
                openSchool(context, s);
              },
            ),
          ),
          Container(
            width: double.infinity,
            color: secondary,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              s.mascot,
              textAlign: TextAlign.center,
              style: style.bold(size: 16, color: contrastOn(secondary)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                line([
                  cell('Conference', s.conference),
                  cell('Last Game', abbrOf(last)),
                  cell('Next Game', nextOpp?.abbr ?? '--'),
                ]),
                line([
                  cell('Wins', '${s.ssnw}'),
                  cell('Losses', '${s.ssnl}'),
                  cell('Win %', games == 0 ? '0.000' : (s.ssnw / games).toStringAsFixed(3)),
                  cell('National', '${s.nationalRanking}'),
                  cell('Conf.', '${s.conferenceRanking}'),
                ]),
                line([
                  cell('Overall', '${s.overall}'),
                  cell('Offense', '${s.offense}'),
                  cell('Defense', '${s.defense}'),
                  cell('Prestige', '${s.prestige}'),
                  cell('Seed', seed),
                ]),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      cell('PPG', pg['ppg'].toStringAsFixed(1)),
                      cell('APG', pg['apg'].toStringAsFixed(1)),
                      cell('RPG', pg['rpg'].toStringAsFixed(1)),
                      cell('SPG', pg['spg'].toStringAsFixed(1)),
                      cell('BPG', pg['bpg'].toStringAsFixed(1)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (next != null)
            Material(
              color: style.frontColor,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                leading: Icon(Icons.schedule, color: style.greyText, size: 32),
                title: Text('Game Preview', style: style.bold(size: 18)),
                trailing: Icon(Icons.arrow_forward, color: style.greyText),
                onTap: () {
                  final m = next!;
                  final week =
                      [
                        for (var w = league.userWeek; w <= nationalChampionshipWeek; w++)
                          if (league.scheduledGame(s.id, w) == m) w,
                      ].firstOrNull ??
                      league.userWeek;
                  Navigator.of(ctx).pop();
                  openPreview(context, m.home, m.away, week);
                },
              ),
            ),
        ],
      ),
    ),
  );
}
