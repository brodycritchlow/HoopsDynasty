import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/archive.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/box_score_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  test('a school\'s results follow appended games', () {
    final l = League.create(data, userSchoolId: 7, seed: 77);
    l.simWeek();
    final first = l.games.first;
    List<(int, int, int)> keys(Iterable<({int season, int week, int home})> x) => [
      for (final g in x) (g.season, g.week, g.home),
    ];
    List<(int, int, int)> expected() => [
      for (final g in l.games.where((g) => g.involves(first.home.id))) (g.season, g.week, g.home.id),
    ];
    expect(keys(l.resultsOf(first.home.id).map((r) => (season: r.season, week: r.week, home: r.home))), expected());
    l.simWeek();
    expect(keys(l.resultsOf(first.home.id).map((r) => (season: r.season, week: r.week, home: r.home))), expected());
  });

  testWidgets('final box score opens without an archived play-by-play feed', (tester) async {
    final l = League.create(data, userSchoolId: 7, seed: 77)..simWeek();
    final g = l.games.firstWhere((g) => !g.involves(l.userSchoolId));
    expect(g.result.feed, isEmpty);
    await tester.pumpWidget(
      AppScope(
        state: AppState()..league = l,
        child: MaterialApp(home: BoxScoreScreen(game: g)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('F'), findsOneWidget);
    expect(find.text('${g.result.homeScore}'), findsWidgets);
    await tester.tap(find.widgetWithText(Tab, 'Team Stats'));
    await tester.pumpAndSettle();
    expect(find.text('FG%'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Box Score'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing live playback releases snapshots and preserves the game', (tester) async {
    final l = League.create(data, userSchoolId: 7, seed: 77)..simWeek(liveUserGame: true);
    final g = l.games.firstWhere((g) => g.involves(l.userSchoolId));
    final playback = g.result.feed;
    expect(playback.any((e) => e.boxScore != null), isTrue);
    final events = playback.map((e) => (e.event, e.homeScore, e.awayScore)).toList();
    await tester.pumpWidget(
      AppScope(
        state: AppState()..league = l,
        child: MaterialApp(home: BoxScoreScreen(game: g, live: true)),
      ),
    );
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(g.result.feed.every((e) => e.boxScore == null && e.schoolStats == null), isTrue);
    expect(g.result.feed.map((e) => (e.event, e.homeScore, e.awayScore)).toList(), events);
    expect(g.result.playerBox.values.any((b) => b['points']! > 0), isTrue);
    expect(tester.takeException(), isNull);
  });
}
