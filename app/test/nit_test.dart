import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/archive.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/midseason.dart';
import 'package:campus_dynasty/league/nit.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/league/selection.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/conference_tournament_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League atSelection({int seed = 21, int user = 0, GameOptions options = const GameOptions()}) {
    final l = League.create(data, userSchoolId: user, seed: seed, options: options);
    while (l.userWeek <= conferenceChampionshipWeek) {
      l.simWeek();
    }
    return l;
  }

  Set<int> ncaaIds(League l) => {
    for (final m in l.nationalTournament.first) ...[m.home.id, m.away.id],
    for (final m in l.firstFour) ...[m.home.id, m.away.id],
  };

  test('selection: 32 schools outside the National Tournament, power conferences first, seeded 1-8', () {
    final l = atSelection();
    expect(l.nit, hasLength(1));
    expect(l.nit.first, hasLength(16));
    final ids = {
      for (final m in l.nit.first) ...[m.home.id, m.away.id],
    };
    expect(ids, hasLength(32));
    expect(ids.intersection(ncaaIds(l)), isEmpty);
    expect(l.nitSeeds.keys.toSet(), ids);
    // four of each seed line, and round 1 is 1-8, 4-5, 2-7, 3-6 at the better seed's gym
    for (var seed = 1; seed <= 8; seed++) {
      expect(l.nitSeeds.values.where((v) => v == seed), hasLength(4), reason: 'seed $seed');
    }
    for (final m in l.nit.first) {
      expect(l.nitSeeds[m.home.id]! + l.nitSeeds[m.away.id]!, 9);
      expect(l.nitSeeds[m.home.id], lessThan(l.nitSeeds[m.away.id]!));
      expect(l.isNeutralSite(Nit.firstWeek, m.home.id, m.away.id), isFalse);
    }
    // the five strongest conferences' two best outside the field are in
    final pool = l.schools.where((s) => !ncaaIds(l).contains(s.id)).toList()
      ..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    final power = ([...l.conferences]..sort((a, b) => b.prestige.compareTo(a.prestige))).take(5);
    for (final c in power) {
      for (final s in pool.where((s) => s.conference == c.name).take(2)) {
        expect(ids, contains(s.id), reason: '${s.school} (${c.name})');
      }
    }
    expect(Nit.seedOrder(8), [1, 8, 4, 5, 2, 7, 3, 6]);
  });

  test('the NIT plays out alongside the National Tournament: five rounds, one champion, neutral semifinals', () {
    final l = atSelection();
    final field = l.nitSeeds.keys.toSet();
    final ncaa = ncaaIds(l);
    while (l.canSimWeek) {
      l.simWeek();
    }
    expect(l.nit.map((r) => r.length).toList(), [16, 8, 4, 2, 1]);
    // the semifinals and the championship are on a neutral floor, the rounds before at the better seed's
    for (final m in l.nit[3]) {
      expect(l.isNeutralSite(Nit.firstWeek + 3, m.home.id, m.away.id), isTrue);
    }
    for (final m in l.nit[2]) {
      expect(l.isNeutralSite(Nit.firstWeek + 2, m.home.id, m.away.id), isFalse);
    }
    final finalGame = l.playedGame(l.nit.last.single.home.id, Nit.firstWeek + 4)!;
    final champ = finalGame.result.winner;
    expect(
      l.news.any((n) => n.story == '${champ.school} wins the NIT.' || n.story.startsWith('You won the NIT')),
      isTrue,
    );
    // NIT schools only play NIT games, one a week, and never meet a National Tournament school
    for (final s in field) {
      for (final g in l.seasonGames(s).where((g) => g.week > conferenceChampionshipWeek)) {
        expect(l.isNitGame(g), isTrue);
        expect(ncaa.contains(g.home.id) || ncaa.contains(g.away.id), isFalse);
      }
    }
    // the history: an NIT run is not a National Tournament appearance
    l.offseasonRecords();
    final rows = {for (final h in l.schoolHistory.where((h) => h.season == l.userSeason)) h.school: h};
    for (final s in field) {
      expect(rows[s]!.round, 0, reason: l.schoolById[s]!.school);
      expect(rows[s]!.nit, inInclusiveRange(1, 6));
    }
    expect(rows[champ.id]!.nit, 6);
    expect(rows[champ.id]!.resultName, 'NIT Champions');
    final loserInRound1 = l.nit.first.map((m) => l.playedGame(m.home.id, Nit.firstWeek)!.result.loser).first;
    expect(rows[loserInRound1.id]!.resultName, 'NIT First Round');
  });

  test('the bracket survives save -> load mid-tournament, and the archive keeps which games were the NIT', () {
    final l = atSelection(seed: 22);
    l.simWeek(); // First Four
    l.simWeek(); // round 1
    l.simWeek(); // round 2
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(
      [
        for (final r in back.nit)
          for (final m in r) '${m.home.id}-${m.away.id}',
      ],
      [
        for (final r in l.nit)
          for (final m in r) '${m.home.id}-${m.away.id}',
      ],
    );
    expect(back.nitSeeds, l.nitSeeds);
    while (back.canSimWeek) {
      back.simWeek();
    }
    expect(back.nit, hasLength(5));
    final someone = back.nit.first.first.home.id;
    final nitWeeks = {
      for (final g in back.seasonGames(someone))
        if (back.isNitGame(g)) g.week,
    };
    back
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    while (back.inRecruiting) {
      back.advanceRecruitingWeek();
    }
    back
      ..coachRecruitingUpdate()
      ..newSeason();
    expect(back.nit, isEmpty);
    final archived = back.resultsOf(someone, seasons: {back.userSeason - 1}).toList();
    expect({for (final g in archived.where((g) => g.nit)) g.week}, nitWeeks);
    expect(archived.where((g) => g.nit && g.week <= conferenceChampionshipWeek), isEmpty);
  });

  test('the user can decline the bid before the first round; the next school takes the seed', () {
    final l = atSelection(seed: 23);
    final mine = l.nit.first[3].away; // a 7 seed
    l.userSchoolId = mine.id;
    expect(l.canDeclineNit, isTrue);
    final seed = l.nitSeeds[mine.id];
    l.declineNit();
    expect(l.userInNit, isFalse);
    final ids = {
      for (final m in l.nit.first) ...[m.home.id, m.away.id],
    };
    expect(ids, hasLength(32));
    expect(ids, isNot(contains(mine.id)));
    final newcomer = l.nit.first[3].away;
    expect(l.nitSeeds[newcomer.id], seed);
    expect(ncaaIds(l), isNot(contains(newcomer.id)));
    expect(l.news.last.story, contains('declined your NIT bid'));
    expect(l.canDeclineNit, isFalse);
  });

  test('a small universe plays a 16-school NIT in four rounds', () {
    final l = atSelection(seed: 24, options: const GameOptions(liteMode: true));
    expect(l.nitSize, 16);
    expect(l.nit.first, hasLength(8));
    expect(l.nitRoundNames, ['First Round', 'Quarterfinals', 'Semifinals', 'Championship']);
    while (l.canSimWeek) {
      l.simWeek();
    }
    expect(l.nit.map((r) => r.length).toList(), [8, 4, 2, 1]);
    // no First Four in a 64-school field: NIT first-round games are not mistaken for it
    for (final m in l.nit.first) {
      expect(l.isFirstFourGame(l.playedGame(m.home.id, Nit.firstWeek)!), isFalse);
    }
  });

  testWidgets('NIT screen: brackets by 1 seed, the invitation card, Decline', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = atSelection(seed: 21);
    l.simWeek(); // the First Four
    final mine = l.nit.first[1].home; // a 4 seed
    l.userCoach.userCoach = 0;
    l.userSchoolId = mine.id;
    l.coachBySchool[mine.id]!.userCoach = 1;
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const NitScreen()));
    await settle(tester);
    expect(find.widgetWithText(Tab, 'Quarterfinals'), findsOneWidget);
    expect(find.textContaining('${l.nit.first.first.home.school} Bracket · First Round'), findsWidgets);
    expect(find.text("You're in as a 4 seed"), findsOneWidget);
    await tester.tap(find.text('Decline'));
    await settle(tester);
    await tester.tap(find.text('Decline').last);
    await settle(tester);
    expect(l.userInNit, isFalse);
    expect(find.text("You're in as a 4 seed"), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an NIT school plays its first round straight away: the First Four is simulated before it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = atSelection(seed: 21);
    expect(l.firstFourPending, isTrue);
    final mine = l.nit.first[2].home;
    l.userCoach.userCoach = 0;
    l.userSchoolId = mine.id;
    l.coachBySchool[mine.id]!.userCoach = 1;
    expect(l.userNitGameAfterFirstFour, isTrue);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    // the usual buttons, not "Sim First Four"
    expect(find.text('Sim First Four'), findsNothing);
    expect(find.text('Play Game'), findsOneWidget);
    expect(find.text('NIT First Round'), findsOneWidget);
    await tester.tap(find.text('Sim Game'));
    await settle(tester);
    expect(l.firstFourPlayed, isTrue);
    final g = l.playedGame(mine.id, Nit.firstWeek);
    expect(g, isNotNull);
    expect(l.isNitGame(g!), isTrue);
    expect(l.userWeek, Nit.firstWeek + 1);
  });

  test('job security: an NIT bid is not a National Tournament bid', () {
    final l = atSelection(seed: 21);
    final s = l.nit.first.first.home;
    expect(l.firstFourOf(s.id), isNull);
    expect(l.nationalTournament.first.any((m) => m.home.id == s.id || m.away.id == s.id), isFalse);
    // the carousel's tournament check and the season's tournament round both ignore the NIT
    while (l.canSimWeek) {
      l.simWeek();
    }
    expect(l.tournamentRound(s), 0);
    expect(l.coachFireRating(l.coachBySchool[s.id]!), isA<int>());
  });
}
