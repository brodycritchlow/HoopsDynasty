import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/news/game_facts.dart';
import 'package:campus_dynasty/news/news_ai.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/story_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const channel = MethodChannel('campus_dynasty/news_ai');

void mockModel(
  WidgetTester? tester, {
  required String availability,
  Map<String, String> Function()? recap,
  List<MethodCall>? calls,
}) {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls?.add(call);
    if (call.method == 'availability') return availability;
    if (call.method == 'recap') return recap!();
    return null;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late League league;
  late GameFacts facts;

  setUpAll(() async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    league = League.create(data, userSchoolId: 1, seed: 21);
    for (var w = 0; w < 12; w++) {
      league.simWeek();
    }
    facts = GameFacts.build(league, league.news.lastWhere((n) => n.game != null).game!);
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
  );

  test('regular-season games produce news stories', () {
    expect(league.news.where((n) => n.game != null), isNotEmpty);
    // (a Top 25 story has no game)
    expect(league.news.every((n) => n.week <= 12), isTrue);
  });

  test('fact sheet for the model contains no numbers', () {
    for (final n in league.news.where((n) => n.game != null)) {
      expect(GameFacts.build(league, n.game!).toPrompt(), isNot(matches(RegExp(r'\d'))));
    }
  });

  test('stat line comes straight from the box score', () {
    final top = facts.winnerLines.first;
    final b = facts.game.result.playerBox[top.player.id]!;
    expect(facts.statLine(), contains('${top.player.name} had ${b['points']} point'));
    expect(facts.statLine(), contains(facts.winner.record));
  });

  group('isFaithful', () {
    late String w, l, star;
    setUp(() {
      w = facts.winner.school;
      l = facts.loser.school;
      star = facts.winnerLines.first.player.name;
    });

    test('accepts a clean story', () {
      expect(facts.isFaithful('$w Takes Down $l. $star led $w past $l in a lively game.'), isTrue);
    });
    test('rejects digits and number words', () {
      expect(facts.isFaithful('$w beats $l 81-78.'), isFalse);
      expect(facts.isFaithful('$w wins its fifth straight.'), isFalse);
      expect(facts.isFaithful('$star scored twenty points.'), isFalse);
      expect(facts.isFaithful('$star scored thirty-four points.'), isFalse);
      expect(facts.isFaithful('$w was much better from three-point range.'), isTrue);
      expect(facts.isFaithful('$w Stuns Top-Ten $l. $w beat a top ten team.'), isTrue);
    });
    test('rejects misnamed players and wrong-team credit', () {
      final p = facts.winnerLines.first.player;
      expect(facts.isFaithful('Gabriel ${p.lastname} starred for $w.'), p.firstname == 'Gabriel');
      expect(facts.isFaithful('$star was strong for $l.'), isFalse);
    });
    test('rejects other schools and unsupported claims', () {
      final other = league.schools.firstWhere(
        (s) => s.id != facts.winner.id && s.id != facts.loser.id && !w.contains(s.school) && !l.contains(s.school),
      );
      expect(facts.isFaithful('$w beat ${other.school}.'), isFalse);
      expect(facts.isFaithful('Undefeated $w rolls on Saturday.'), isFalse);
      expect(facts.isFaithful('$w State State wins.'), isFalse);
      expect(facts.isFaithful('USC beats $l.'), facts.winner.abbr == 'USC' || facts.loser.abbr == 'USC');
      if (facts.overtimes == 0) expect(facts.isFaithful('$w wins in overtime.'), isFalse);
    });
  });

  group('NewsAi', () {
    test('uses the model when available and its story is faithful', () async {
      final calls = <MethodCall>[];
      mockModel(
        null,
        availability: 'available',
        calls: calls,
        recap: () => {
          'headline': '${facts.winner.school} Wins Again.',
          'lede': '${facts.winnerLines.first.player.name} carried ${facts.winner.school} past ${facts.loser.school}.',
        },
      );
      final r = await NewsAi(isIOS: true).recap(facts);
      expect(r.source, RecapSource.ai);
      expect(r.headline, '${facts.winner.school} Wins Again'); // trailing period trimmed
      expect(r.stats, facts.statLine());
      final recapCall = calls.firstWhere((c) => c.method == 'recap');
      expect((recapCall.arguments as Map)['facts'], facts.toPrompt());
    });

    test('falls back to the template after three unfaithful stories', () async {
      var n = 0;
      mockModel(
        null,
        availability: 'available',
        recap: () {
          n++;
          return {'headline': 'Big win', 'lede': '${facts.winner.school} won by twenty points.'};
        },
      );
      final r = await NewsAi(isIOS: true).recap(facts);
      expect(n, 3);
      expect(r.source, RecapSource.template);
      expect(r.headline, facts.templateStory().headline);
    });

    test('template when Apple Intelligence is off, disabled, or not iOS', () async {
      mockModel(null, availability: 'appleIntelligenceNotEnabled');
      final ai = NewsAi(isIOS: true);
      expect(await ai.availability(), AiAvailability.appleIntelligenceNotEnabled);
      expect((await ai.recap(facts)).source, RecapSource.template);
      mockModel(null, availability: 'available', recap: () => throw StateError('should not be called'));
      expect((await NewsAi(isIOS: true).recap(facts, enabled: false)).source, RecapSource.template);
      expect(await NewsAi(isIOS: false).availability(), AiAvailability.unsupportedPlatform);
    });

    test('a misspelled school is rejected', () {
      final name = facts.loser.school.split(' ').firstWhere((w) => w.length >= 5, orElse: () => '');
      if (name.isEmpty) return;
      final typo = '${name.substring(0, 2)}${name[2] == 'x' ? 'z' : 'x'}${name.substring(3)}'; // one letter off
      expect(facts.isFaithful('${facts.winner.school} beats $typo. ${facts.winner.school} won.'), isFalse);
    });

    test('template stories are faithful too', () {
      for (final n in league.news.where((n) => n.game != null)) {
        final f = GameFacts.build(league, n.game!);
        final t = f.templateStory();
        expect(f.isFaithful('${t.headline}. ${t.lede}'), isTrue, reason: '${t.headline}. ${t.lede}');
      }
    });
  });

  testWidgets('story screen shows the on-device story and exact stats', (tester) async {
    mockModel(
      tester,
      availability: 'available',
      recap: () => {
        'headline': '${facts.winner.school} Rolls On',
        'lede': '${facts.winnerLines.first.player.name} powered ${facts.winner.school} past ${facts.loser.school}.',
      },
    );
    final state = AppState()
      ..league = league
      ..newsAi = NewsAi(isIOS: true);
    final story = league.news.last;
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: state.style.theme(league.userSchool),
          home: StoryScreen(story: story),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('${facts.winner.school} Rolls On'), findsOneWidget);
    expect(find.text(facts.statLine()), findsOneWidget);
    expect(find.text('Written on-device by Apple Intelligence'), findsOneWidget);
    expect(find.text('Rewrite'), findsOneWidget);
    expect(story.recap, isA<Recap>());
  });
}
