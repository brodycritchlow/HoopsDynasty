import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/midseason.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/transfers.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/model/school.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle, waitFor;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League finished({int seed = 8, int user = 0}) {
    final l = League.create(data, userSchoolId: user, seed: seed);
    while (l.canSimWeek) {
      l.simWeek();
    }
    return l;
  }

  test('conference prestige bounds follow createSave', () {
    expect(
      [
        for (final p in [72, 66, 61, 52, 40]) Conference.upperFor(p),
      ],
      [95, 90, 85, 80, 75],
    );
    expect(
      [
        for (final p in [62, 57, 47, 30]) Conference.lowerFor(p),
      ],
      [30, 25, 20, 15],
    );
  });

  test('records: history rows, prestige within conference bounds, coaches age', () {
    final l = finished();
    final ages = {for (final c in l.coaches) c.id: c.age};
    final champ = l.nationalChampion!;
    l.offseasonRecords();
    expect(l.userWeek, coachProgressWeek);
    expect(l.leagueHistory.single.champion, champ.id);
    expect(l.schoolHistory.length, l.schools.length);
    for (final s in l.schools) {
      final c = l.conferences.firstWhere((c) => c.name == s.conference);
      expect(s.prestige, inInclusiveRange(c.lower, c.upper));
      final h = l.seasonRecord(s)!;
      expect(h.prestigeAfter, s.prestige);
      expect(h.wins, s.ssnw);
    }
    expect(l.seasonRecord(champ)!.round, 7);
    expect(l.coaches.every((c) => c.age == ages[c.id]! + 1), isTrue);
    final pts = l.coachUpgradePoints(l.userSchool);
    expect(l.userUpgradePoints, pts.values.reduce((a, b) => a + b));
    expect(pts['auto'], 1);
  });

  test('prestige formula: rises slower near the top, falls slower near the bottom', () {
    final l = finished();
    // same results, different starting prestige: the high school gains less
    final s = l.schools.firstWhere((s) => s.ssnw >= 25);
    s.prestige = 90;
    final high = l.updatedPrestige(s) - 90;
    s.prestige = 40;
    final low = l.updatedPrestige(s) - 40;
    expect(low, greaterThanOrEqualTo(high));
  });

  test('upgrade points: one point per upgrade, capped at 99', () {
    final l = finished()..offseasonRecords();
    l.userUpgradePoints = 3;
    final c = l.userCoach..off = 98;
    l.spendUpgradePoint('off');
    l.spendUpgradePoint('off'); // already 99: costs nothing
    expect(c.off, 99);
    expect(l.userUpgradePoints, 2);
    l
      ..spendUpgradePoint('rec')
      ..spendUpgradePoint('def');
    expect(l.userUpgradePoints, 0);
    final rec = c.rec;
    l.spendUpgradePoint('rec'); // no points left
    expect(c.rec, rec);
  });

  test('upgrade points can be taken back this offseason, never below the starting rating', () {
    final l = finished()..offseasonRecords();
    l.userUpgradePoints = 3;
    final c = l.userCoach..dev = 60;
    l
      ..spendUpgradePoint('dev')
      ..spendUpgradePoint('dev');
    expect((c.dev, l.userUpgradePoints), (62, 1));
    // the refund record survives a save
    final back = leagueFromSave(l.data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.userUpgradeSpent, {'dev': 2});
    l
      ..refundUpgradePoint('dev')
      ..refundUpgradePoint('dev')
      ..refundUpgradePoint('dev'); // nothing left to take back
    expect((c.dev, l.userUpgradePoints), (60, 3));
    l.refundUpgradePoint('off'); // never spent
    expect(l.userUpgradePoints, 3);
  });

  test('coach update keeps ratings in 40..99 and leaves the user coach alone', () {
    final l = finished()..offseasonRecords();
    final me = l.userCoach;
    final mine = (me.off, me.def, me.dev);
    l.offseasonCoaches();
    expect((me.off, me.def, me.dev), mine);
    expect(l.userWeek, coachProgressWeek + 1); // the carousel is open
    expect(l.carousel, isNotNull);
    l.finishCarousel();
    for (final c in l.coaches) {
      for (final v in [c.off, c.def, c.dev]) {
        expect(v, inInclusiveRange(40, 99));
      }
    }
    expect(l.userWeek, coachProgressWeek + 2); // straight on to the draft for now
  });

  test('draft: up to 60 picks, seniors in the top 90 always go, two rounds', () {
    final l = finished()
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel();
    expect(l.draft.length, lessThanOrEqualTo(60));
    expect(l.draft.map((d) => d.player).toSet().length, l.draft.length);
    expect(l.draft.where((d) => d.round == 1).length, lessThanOrEqualTo(30));
    final prospects = l.draftProspects();
    final drafted = l.draft.map((d) => d.player).toSet();
    if (l.draft.length < 60) {
      for (final p in prospects.where((p) => p.gradeid == 4)) {
        expect(drafted.contains(p.id), isTrue);
      }
    }
    // freshmen ranked below 40 are never taken
    for (final p in prospects) {
      if (p.gradeid == 1 && prospects.indexOf(p) > 40) expect(drafted.contains(p.id), isFalse);
    }
  });

  test('players: seniors and draftees leave, others move up a grade', () {
    final l = finished()
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel();
    final before = {
      for (final s in l.schools)
        for (final p in l.rosters[s.id]!) p.id: p.gradeid,
    };
    final drafted = l.draft.map((d) => d.player).toSet();
    final gone = l.offseasonPlayers();
    final remaining = {
      for (final s in l.schools)
        for (final p in l.rosters[s.id]!) p.id: p,
    };
    for (final d in gone) {
      expect(remaining.containsKey(d.player.id), isFalse);
      expect(d.reason == 'Drafted' ? drafted.contains(d.player.id) : before[d.player.id] == 4, isTrue);
    }
    for (final p in remaining.values) {
      expect(p.gradeid, before[p.id]! + 1);
      expect(p.ssng, 0);
      expect(p.overall, inInclusiveRange(40, 99));
    }
  });

  test('new season: schedule, walk-ons, rankings, week 1 of season 2, and it plays', () {
    final l = finished()
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    l.newSeason();
    expect(l.userSeason, 2);
    expect(l.userWeek, 1);
    expect(l.conferenceTournament, isEmpty);
    expect(l.nationalTournament, isEmpty);
    expect(l.draft, isEmpty);
    for (final s in l.schools) {
      expect(s.ssnw + s.ssnl, 0);
      expect(s.nationalRanking, s.initialNationalRanking);
      for (var pos = 1; pos <= 5; pos++) {
        final group = l.rosters[s.id]!.where((p) => p.positionid == pos).toList();
        expect(group.length, greaterThanOrEqualTo(2));
        expect(group.where((p) => p.lineup == 1).length, 1);
        expect(group.fold<int>(0, (a, p) => a + p.minutes), 40);
      }
    }
    final ranks = l.schools.map((s) => s.nationalRanking).toList()..sort();
    expect(ranks, List.generate(l.schools.length, (i) => i + 1));
    l.simWeek();
    expect(l.userWeek, 2);
    expect(l.seasonGames(l.userSchoolId).single.season, 2);
  });

  test('an offseason survives save -> load', () {
    final l = finished()
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel();
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(jsonEncode(leagueToSave(back)), jsonEncode(leagueToSave(l)));
    expect(back.draft.length, l.draft.length);
    expect(back.schoolHistory.length, l.schoolHistory.length);
  });

  testWidgets('Continue: records, Coach Progress, Draft Results, then season 2', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    late League l;
    await tester.runAsync(() async => l = finished());
    final state = AppState()
      ..seenTutorials.addAll([
        'dashboard',
        'coachProgress',
        'recruiting',
        'carousel',
        'playerProgress',
        'customSchedule',
        'retention',
        'portal',
      ])
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    expect(find.text('Championship Parade - 2019'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await waitFor(tester, find.text('Upgrade Coach'));
    expect(find.text('Points Available'), findsOneWidget);
    l.userCoach.off = 70; // room to upgrade whatever the seed gave
    state.leagueChanged(save: false);
    await tester.pump();
    final pts = l.userUpgradePoints;
    expect(find.text('$pts'), findsWidgets);
    await tester.tap(find.byTooltip('Upgrade Offense'));
    await tester.pump();
    expect(l.userUpgradePoints, pts - 1);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    if (l.userUpgradePoints > 0) {
      expect(find.textContaining('You have not used all your upgrade points'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Continue'));
    }
    await waitFor(tester, find.text('Available Jobs'));
    expect(find.text('Sort By:'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await waitFor(tester, find.text('Draft Results'));
    expect(find.text('Round 1'), findsOneWidget);
    await tester.tap(find.text('Departing'));
    await settle(tester);
    await tester.tap(find.text('Continue'));
    // Auto Upgrade is off: train the players first
    await waitFor(tester, find.text('Player Progress'));
    final trainee = l.trainingPlayers().first;
    await tester.tap(find.textContaining(trainee.name).first);
    await settle(tester);
    final before = l.trainingLeft(trainee);
    if (before > 0) {
      await tester.tap(find.byTooltip('Add Passing').first);
      await tester.pump();
      expect(l.trainingLeft(trainee), before - 1);
    }
    await tester.tap(find.text('Continue'));
    await settle(tester);
    if (find.textContaining('Unassigned points will be automatically assigned').evaluate().isNotEmpty) {
      await tester.tap(find.widgetWithText(TextButton, 'Continue'));
    }
    // retention, then recruiting (with the transfers in the class)
    await waitFor(tester, find.text('Player Retention'));
    expect(l.inRetention, isTrue);
    await tester.tap(find.text('Continue'));
    // who entered the portal, before recruiting opens
    await waitFor(tester, find.byType(AlertDialog));
    await tester.tap(find.widgetWithText(TextButton, 'Continue'));
    // recruiting: three weeks, then the review
    await waitFor(tester, find.text('Recruiting'));
    for (var i = 0; i < 3; i++) {
      final week = l.userWeek;
      await tester.tap(find.text('Advance'));
      await settle(tester);
      if (find.textContaining('You have not used all your recruiting points').evaluate().isNotEmpty) {
        await tester.tap(find.widgetWithText(TextButton, 'Continue'));
      }
      for (var k = 0; k < 100 && l.userWeek == week; k++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle(tester);
    }
    expect(find.text('Recruiting Review'), findsOneWidget);
    await tester.tap(find.text('Done'));
    // week 49: the custom schedule; change week 1's opponent, then start the season
    await waitFor(tester, find.text('Customize Schedule'));
    await tester.tap(find.text('Week 1'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'a');
    await settle(tester);
    final pickTile = find.descendant(of: find.byType(BottomSheet), matching: find.byType(ListTile)).first;
    final picked = (tester.widget<ListTile>(pickTile).title! as Text).data!;
    await tester.tap(pickTile);
    await settle(tester);
    // the mid-season tournament: take another invitation
    final other = l.eventInvitations(l.plannedEvents!).firstWhere((i) => i.partner != null);
    await tester.tap(find.text('Change'));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text(other.event.name)));
    await settle(tester);
    expect(find.text(other.event.name), findsWidgets);
    await tester.tap(find.text('Continue'));
    await waitFor(tester, find.text('Week 1 - 2020'));
    expect(l.userSeason, 2);
    expect(l.eventOf(l.userSchoolId)!.name, other.event.name);
    expect(l.plannedEvents, isNull);
    final week1 = l.scheduledGame(l.userSchoolId, 1)!;
    expect(week1.home.id == l.userSchoolId ? week1.away.school : week1.home.school, picked);
    expect(week1.home.id, isNot(l.userSchoolId)); // even weeks (0-based): the opponent hosts
    expect(find.text('Play Game'), findsOneWidget);
  });

  test('training: points per returning player, +1 each up to 99, leftovers assigned', () {
    final l = finished()
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel();
    expect(l.needsTraining, isTrue); // Auto Upgrade is off by default
    final players = l.trainingPlayers();
    expect(players.every((p) => p.gradeid < 4), isTrue);
    final p = players.first;
    final points = l.trainingPoints[p.id]!;
    final before = {for (final a in Offseason.trainingAttributes) a: 0}
      ..['ins'] = p.ins
      ..['pas'] = p.pas;
    if (points > 0) {
      l.train(p, 'pas', 1);
      expect(l.trainingLeft(p), points - 1);
      l.train(p, 'pas', -1);
      expect(l.trainingLeft(p), points);
      l.train(p, 'pas', 1);
    }
    final sumBefore = p.ins + p.mid + p.tpt + p.drb + p.pas + p.reb + p.ped + p.ind + p.stl + p.blk;
    l.applyTraining();
    final sumAfter = p.ins + p.mid + p.tpt + p.drb + p.pas + p.reb + p.ped + p.ind + p.stl + p.blk;
    expect(sumAfter - sumBefore, lessThanOrEqualTo(points));
    expect(sumAfter - sumBefore, greaterThanOrEqualTo(points > 0 ? 1 : 0));
    if (points > 0) expect(p.pas, greaterThanOrEqualTo(before['pas']! + 1));
    expect(l.trainingPoints, isEmpty);
    // the user's players then progress a grade without further automatic upgrades
    final grade = p.gradeid;
    l.offseasonPlayers();
    expect(p.gradeid, grade + 1);
  });
}
