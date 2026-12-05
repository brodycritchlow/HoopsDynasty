import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/news/news_ai.dart';
import 'package:campus_dynasty/news/tournament_facts.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/story_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'news_test.dart' show channel, mockModel;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late League league;
  late TournamentFacts nat, conf;

  setUpAll(() async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    league = League.create(data, userSchoolId: 0, seed: 8);
    while (league.canSimWeek) {
      league.simWeek();
    }
    nat = TournamentFacts.build(league)!;
    conf = TournamentFacts.build(league, conference: league.userSchool.conference)!;
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
  );

  test("the champion's run: every round, in order, ending with the title game", () {
    expect(nat.champion, league.nationalChampion);
    expect(nat.run.map((g) => g.round), [1, 2, 3, 4, 5, 6]);
    expect(nat.run.every((g) => g.game.wonBy(nat.champion.id)), isTrue);
    expect(nat.run.last.opponent, nat.runnerUp);
    expect(nat.run.last.title, 'Terrific Two');
    expect(conf.run.map((g) => g.title), ['First Round', 'Quarterfinal', 'Semifinal', 'Final']);
    expect(conf.champion, league.conferenceChampion(league.userSchool.conference));
    // the star's total is the sum of their points over the run
    final s = nat.star!;
    final total = nat.run.fold<int>(0, (a, g) => a + (g.game.result.playerBox[s.id]?['points']?.toInt() ?? 0));
    expect(nat.starPoints, total);
  });

  test('upsets: seed gap of 5 or more, biggest first, at most three', () {
    expect(nat.upsets.length, lessThanOrEqualTo(3));
    for (final u in nat.upsets) {
      expect(u.gap, greaterThanOrEqualTo(TournamentFacts.upsetGap));
    }
    for (var i = 1; i < nat.upsets.length; i++) {
      expect(nat.upsets[i - 1].gap >= nat.upsets[i].gap, isTrue);
    }
    // nothing bigger was left out
    final biggest = [
      for (var r = 0; r < 6; r++)
        for (final m in league.nationalTournament[r])
          () {
            final g = league.playedGame(m.home.id, 35 + r)!.result;
            return g.winner.seed - g.loser.seed;
          }(),
    ].reduce((a, b) => a > b ? a : b);
    if (biggest >= TournamentFacts.upsetGap) expect(nat.upsets.first.gap, biggest);
  });

  test('the fact sheet has no numbers; the stats have every score', () {
    for (final f in [nat, conf]) {
      final prompt = f.toPrompt();
      expect(RegExp(r'\d').hasMatch(prompt), isFalse, reason: prompt);
      expect(prompt, contains(f.champion.school));
      final stats = f.statLine();
      for (final g in f.run) {
        expect(
          stats,
          contains(
            '${f.champion.school} ${g.championScore}, (${f.seedOf(g.opponent)}) ${g.opponent.school} ${g.opponentScore}',
          ),
        );
      }
      for (final u in f.upsets) {
        expect(stats, contains('(${u.winnerSeed}) ${u.winner.school} ${u.winnerScore}'));
      }
      final t = f.templateStory();
      expect(t.headline, contains(f.champion.school));
      expect(t.lede, contains('${f.title.championScore}-${f.title.opponentScore}'));
    }
  });

  test('validator: accepts a faithful story, rejects invented or numeric ones', () {
    final c = nat.champion.school, ru = nat.runnerUp.school;
    final star = nat.star!;
    final good =
        '$c cuts down the nets. ${star.name} carried $c through the Finishing Four and past $ru in the Terrific Two'
        '${nat.upsets.isEmpty ? '' : ', while ${nat.upsets.first.winner.school} delivered the biggest shock of the bracket'}.';
    expect(nat.isFaithful(good), isTrue, reason: good);
    expect(nat.isFaithful('$c wins its 2nd title. $ru fell short.'), isFalse); // digit
    expect(nat.isFaithful('$c wins a third title in a row. $ru fell short.'), isFalse); // number word
    expect(nat.isFaithful('$ru falls short in the final. A great run ends.'), isFalse); // not about the champion
    final outsider = league.schools.firstWhere(
      (s) =>
          !nat.semifinalists.contains(s) &&
          !nat.run.any((g) => g.opponent == s) &&
          !nat.upsets.any((u) => u.winner == s || u.loser == s) &&
          s != nat.champion,
    );
    expect(nat.isFaithful('$c beat ${outsider.school} on the way to the title.'), isFalse); // a school not in the story
    expect(nat.isFaithful('$c won after Zed ${star.lastname} took over.'), isFalse); // wrong first name
    expect(nat.isFaithful('$c won as the crowd roared.'), isFalse); // banned claim
    expect(nat.isFaithfulRecap('Wildcats win it all', '$c beat $ru.'), isFalse); // headline must name the champion
    expect(nat.isFaithfulRecap('$c wins', '$c won each game easily.'), isFalse); // sweeping claim
    expect(nat.isFaithfulRecap('$c wins', '$c won. No other games were listed as upsets.'), isFalse); // meta talk
    expect(nat.isFaithfulRecap('$c wins', '$c won. A. B. C. D.'), isFalse); // too long
    expect(nat.isFaithfulRecap('$c wins it all', '$c beat $ru in the Terrific Two.'), isTrue);
    final wrong = league.schools.firstWhere((s) => s.mascot.split(' ').first != nat.champion.mascot.split(' ').first);
    expect(nat.isFaithfulRecap('$c wins it all', '$c ${wrong.mascot} beat $ru.'), isFalse); // someone else's mascot
    expect(
      nat.isFaithfulRecap('$c wins it all', 'Star of the tournament: ${nat.star!.name}.'),
      isFalse,
    ); // copied label
    // a misspelled school ("Tucson" for Tuscon)
    final name = nat.runnerUp.school.split(' ').firstWhere((w) => w.length >= 5, orElse: () => '');
    if (name.isNotEmpty) {
      final typo = '${name.substring(0, 2)}${name[2] == 'x' ? 'z' : 'x'}${name.substring(3)}'; // one letter off
      expect(nat.isFaithfulRecap('$c wins it all', '$c beat $typo in the Terrific Two.'), isFalse);
    }
    // the title game's tone has to match its margin
    if (nat.title.margin >= 10 && nat.title.game.result.overtimes == 0) {
      expect(nat.isFaithfulRecap('$c wins it all', 'The Terrific Two was a very close game.'), isFalse);
    }
  });

  testWidgets('the champion story shows the AI run recap, exact stats and the bracket button', (tester) async {
    final calls = <MethodCall>[];
    final c = nat.champion.school;
    mockModel(
      tester,
      availability: 'available',
      calls: calls,
      recap: () => {
        'headline': '$c Cuts Down the Nets',
        'lede': '${nat.star!.name} carried $c past ${nat.runnerUp.school} in the Terrific Two.',
      },
    );
    final state = AppState()
      ..league = league
      ..newsAi = NewsAi(isIOS: true);
    final story = league.news.lastWhere((n) => n.tournament == 'national');
    expect(story.game, nat.title.game);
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
    expect(find.text('$c Cuts Down the Nets'), findsOneWidget);
    expect(find.text(nat.statLine()), findsOneWidget);
    expect(find.text('Bracket'), findsOneWidget);
    expect(find.text('Final'), findsOneWidget);
    final recapCall = calls.firstWhere((m) => m.method == 'recap');
    expect((recapCall.arguments as Map)['kind'], 'tournament');
    expect((recapCall.arguments as Map)['facts'], nat.toPrompt());
  });

  testWidgets('a champion story saved before this change is recognised from its text', (tester) async {
    mockModel(tester, availability: 'osTooOld');
    final state = AppState()
      ..league = league
      ..newsAi = NewsAi(isIOS: true);
    final old = NewsStory(
      season: league.userSeason,
      week: nationalChampionshipWeek,
      story: '${nat.champion.school} won the National Tournament.',
      link: nat.champion.id,
      linktype: 'School',
    );
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: MaterialApp(
          theme: state.style.theme(league.userSchool),
          home: StoryScreen(story: old),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final t = nat.templateStory();
    expect(find.text(t.headline), findsOneWidget);
    expect(find.text(t.lede), findsOneWidget);
    expect(find.text(nat.statLine()), findsOneWidget);
  });
}
