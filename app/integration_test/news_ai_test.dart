// Runs on a real iOS simulator/device: exercises the Swift Foundation Models bridge end to end.
// flutter test integration_test/news_ai_test.dart -d <simulator id>
// ignore_for_file: avoid_print
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/news/game_facts.dart';
import 'package:campus_dynasty/news/news_ai.dart';
import 'package:campus_dynasty/news/tournament_facts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('on-device model writes faithful recaps', (tester) async {
    final data = await GameData.load((n) => rootBundle.loadString('assets/data/$n.json', cache: false));
    final league = League.create(data, userSchoolId: 1, seed: 33);
    for (var w = 0; w < 10; w++) {
      league.simWeek();
    }
    final ai = NewsAi();
    await ai.prewarm();
    final availability = await ai.availability();
    print('availability: $availability');
    expect(availability, AiAvailability.available);
    var aiCount = 0;
    for (final n in league.news.reversed.take(4)) {
      final facts = GameFacts.build(league, n.game!);
      final sw = Stopwatch()..start();
      final r = await ai.recap(facts);
      print('[${r.source.name} ${sw.elapsedMilliseconds}ms] ${r.headline} | ${r.lede}');
      if (r.source == RecapSource.ai) {
        aiCount++;
        expect(facts.isFaithful('${r.headline}. ${r.lede}'), isTrue);
      }
      expect(r.stats, facts.statLine());
    }
    expect(aiCount, greaterThan(0));
  });

  testWidgets('on-device model writes faithful tournament stories', (tester) async {
    final data = await GameData.load((n) => rootBundle.loadString('assets/data/$n.json', cache: false));
    var accepted = 0, total = 0;
    await NewsAi().prewarm();
    for (final seed in [8, 21, 34]) {
      final league = League.create(data, userSchoolId: 0, seed: seed);
      while (league.canSimWeek) {
        league.simWeek();
      }
      for (final facts in [
        TournamentFacts.build(league)!,
        TournamentFacts.build(league, conference: league.userSchool.conference)!,
      ]) {
        final ai = NewsAi();
        final sw = Stopwatch()..start();
        final r = await ai.recap(facts);
        total++;
        print('[${facts.name} ${r.source.name} ${sw.elapsedMilliseconds}ms] ${r.headline} | ${r.lede}');
        if (r.source == RecapSource.ai) {
          accepted++;
          expect(facts.isFaithful('${r.headline}. ${r.lede}'), isTrue);
        }
        expect(r.stats, facts.statLine());
      }
    }
    print('AI stories accepted: $accepted / $total');
    expect(accepted, greaterThan(0));
  });
}
