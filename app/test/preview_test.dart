import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/prediction.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/game_preview_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  test('prediction: the stronger team is favoured and scores more', () {
    final l = League.create(data, userSchoolId: 0, seed: 4);
    for (var i = 0; i < 10; i++) {
      l.simWeek();
    }
    final ranked = [...l.schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    final best = ranked.first, worst = ranked.last;
    final p = l.matchupPrediction(best, worst);
    expect(p.homePercentage, greaterThan(0.7));
    expect(p.homePoints, greaterThan(p.awayPoints));
    expect(p.homePoints, inInclusiveRange(50, 110));
    final q = l.matchupPrediction(worst, best);
    expect(q.homePercentage, lessThan(0.5));
  });

  test('betting line: half-point spread for the favourite, -110 sides, moneylines with the book margin', () {
    final l = League.create(data, userSchoolId: 0, seed: 4);
    for (var i = 0; i < 10; i++) {
      l.simWeek();
    }
    final ranked = [...l.schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    final line = l.matchupPrediction(ranked.first, ranked[40]).line;
    expect(line.homeSpread, lessThan(0)); // home (the better team) gives points
    expect(line.awaySpread, -line.homeSpread);
    expect((line.homeSpread * 2) % 1, 0); // to the half point
    expect(line.homeMoneyline, lessThan(0));
    expect(line.awayMoneyline, greaterThan(0));
    // the favourite's price is steeper than the underdog's payout (the book's margin)
    expect(line.homeMoneyline.abs(), greaterThan(line.awayMoneyline));
    // a coin flip is -110 both ways; text formats
    expect(BettingLine.moneyline(0.5 + BettingLine.vig / 2), -110);
    expect(BettingLine.spreadText(0), 'PK');
    expect(BettingLine.spreadText(-6.5), '-6.5');
    expect(BettingLine.spreadText(3), '+3');
    expect(BettingLine.oddsText(240), '+240');
    expect(BettingLine.moneyline(0.999), -9900);
  });

  test('a game watched live from the bracket is not replayed by simWeek', () {
    final l = League.create(data, userSchoolId: 0, seed: 4);
    while (!l.inConferenceTournament) {
      l.simWeek();
    }
    final m = l.thisWeek.firstWhere((m) => m.home.id != l.userSchoolId && m.away.id != l.userSchoolId);
    l.playGame(m, live: true);
    final watched = l.playedGame(m.home.id, l.userWeek)!;
    final before = l.games.length;
    final results = l.simWeek();
    expect(
      l.games.where((g) => g.involves(m.home.id) && g.week == watched.week && g.season == l.userSeason),
      hasLength(1),
    );
    expect(results, contains(watched.result));
    expect(l.games.length, before + results.length - 1);
  });

  testWidgets('Game Preview: matchup, series, predictions, team preview', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 0, seed: 4);
    for (var i = 0; i < 5; i++) {
      l.simWeek();
    }
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    final m = l.scheduledGame(l.userSchoolId, l.userWeek)!;
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => GamePreviewScreen(home: m.home, away: m.away, week: l.userWeek),
      ),
    );
    await settle(tester);
    expect(find.text('${m.home.abbr} vs. ${m.away.abbr}'), findsOneWidget);
    expect(find.text('Win Prediction'), findsOneWidget);
    expect(find.text('Betting Line'), findsOneWidget);
    final line = l.matchupPrediction(m.home, m.away).line;
    expect(find.text('@ ${m.home.abbr}'), findsOneWidget);
    expect(find.text(BettingLine.spreadText(line.homeSpread)), findsWidgets);
    expect(find.text('O ${BettingLine.totalText(line.total)}'), findsOneWidget);
    expect(find.text(BettingLine.oddsText(line.homeMoneyline)), findsWidgets);
    expect(tester.takeException(), isNull);
    // every box in the line is the same size (the moneyline too)
    final boxes = find.ancestor(
      of: find.text(BettingLine.oddsText(line.homeMoneyline)),
      matching: find.byType(Container),
    );
    final spreadBox = find.ancestor(
      of: find.text(BettingLine.spreadText(line.homeSpread)),
      matching: find.byType(Container),
    );
    expect(tester.getSize(boxes.first), tester.getSize(spreadBox.first));
    await tester.tap(find.widgetWithText(Tab, 'Team Preview'));
    await settle(tester);
    expect(find.text('PAPG'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Matchup'));
    await settle(tester);
    expect(find.text('Series Record'), findsOneWidget);
  });

  testWidgets('tapping a school opens the quick sheet; Game Preview opens the preview', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 0, seed: 4);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    final m = l.scheduledGame(l.userSchoolId, l.userWeek)!;
    final opp = m.home.id == l.userSchoolId ? m.away : m.home;
    final ctx = tester.element(find.byType(Navigator).first);
    showSchoolSheet(ctx, opp);
    await settle(tester);
    expect(find.text(opp.mascot), findsWidgets);
    expect(find.text('Last Game'), findsOneWidget);
    expect(find.text('Next Game'), findsOneWidget);
    await tester.tap(find.text('Game Preview'));
    await settle(tester);
    expect(find.text('Win Prediction'), findsOneWidget);
  });
}
