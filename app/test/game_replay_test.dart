import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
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

  test('school archive index follows appended games and archive replacement', () {
    final l = League.create(data, userSchoolId: 7, seed: 77);
    l.simWeek();
    final first = l.games.first;
    expect(l.gamesOf(first.home.id), l.games.where((g) => g.involves(first.home.id)).toList());
    l.simWeek();
    expect(l.gamesOf(first.home.id), l.games.where((g) => g.involves(first.home.id)).toList());
    final replacement = l.games.last;
    final count = l.games.length;
    l.games
      ..clear()
      ..addAll(List.filled(count, replacement));
    expect(l.gamesOf(replacement.home.id), hasLength(count));
    l.games.clear();
    expect(l.gamesOf(replacement.home.id), isEmpty);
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
