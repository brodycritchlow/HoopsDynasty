import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/midseason.dart';
import 'package:campus_dynasty/league/rankings.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:campus_dynasty/ui/screens/midseason_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  test('events: ~80% of schools, eight a field, no conference mates, tiered by prestige', () {
    final l = League.create(data, userSchoolId: 7, seed: 3);
    final ids = [for (final e in l.events) ...e.field];
    expect(ids.toSet().length, ids.length);
    expect(ids.length / l.schools.length, closeTo(MidseasonEvents.share, 0.03));
    for (final e in l.events) {
      expect(e.field.length, 8);
      final confs = e.field.map((id) => l.schoolById[id]!.conference).toSet();
      expect(confs.length, 8, reason: e.name);
      final p = [for (final id in e.field) l.schoolById[id]!.prestige];
      expect(p, [...p]..sort((a, b) => b.compareTo(a)), reason: 'seeded best first');
    }
    double avg(int tier) {
      final f = [for (final e in l.events.where((e) => e.tier == tier)) ...e.field];
      return f.fold<int>(0, (a, id) => a + l.schoolById[id]!.prestige) / f.length;
    }

    expect(avg(1), greaterThan(avg(2)));
    expect(avg(2), greaterThan(avg(3)));
    expect(avg(3), greaterThan(avg(4)));
    expect(l.events.first.name, MidseasonEvents.names.first);
  });

  test('a season: three neutral games each in weeks 5-7, winners meet winners, places 1-8', () {
    final l = League.create(data, userSchoolId: 7, seed: 4);
    final e = l.events.first;
    // round 2 isn't known before round 1 is played
    expect(l.eventRound(e, 2), isNull);
    while (l.userWeek <= MidseasonEvents.firstWeek) {
      l.simWeek();
    }
    // saved between rounds: the bracket carries on after loading
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.events.map((e) => e.field), l.events.map((e) => e.field));
    final r2 = l.eventRound(e, 2)!;
    final r1 = l.eventRound(e, 1)!;
    final w0 = l.playedGame(r1[0].home.id, MidseasonEvents.firstWeek)!.result.winner;
    final w1 = l.playedGame(r1[1].home.id, MidseasonEvents.firstWeek)!.result.winner;
    expect({r2[0].home.id, r2[0].away.id}, {w0.id, w1.id});
    while (l.userWeek <= regularSeasonFinaleWeek) {
      l.simWeek();
    }
    for (final ev in l.events) {
      final placing = l.eventPlacing(ev)!;
      expect(placing.toSet(), ev.field.toSet());
      for (final id in ev.field) {
        for (var w = MidseasonEvents.firstWeek; w < MidseasonEvents.firstWeek + MidseasonEvents.rounds; w++) {
          final g = l.playedGame(id, w)!;
          expect(ev.field.contains(g.home.id) && ev.field.contains(g.away.id), isTrue);
          expect(l.isNeutralGame(g), isTrue);
        }
      }
      // the champion won all three
      final champ = placing.first;
      for (var w = MidseasonEvents.firstWeek; w < MidseasonEvents.firstWeek + 3; w++) {
        expect(l.playedGame(champ, w)!.wonBy(champ), isTrue);
      }
    }
    // everyone plays at most once a week; event games count as neutral for the quads
    for (var w = 1; w <= regularSeasonFinaleWeek; w++) {
      final seen = <int>{};
      for (final m in l.weekGames(w)) {
        expect(seen.add(m.home.id) && seen.add(m.away.id), isTrue, reason: 'week $w');
      }
    }
    final idx = SeasonIndex(l);
    final first = l.schoolById[e.field.first]!;
    expect(
      idx.of(first).where((g) => g.neutral && g.week <= regularSeasonFinaleWeek).length,
      greaterThanOrEqualTo(3),
    ); // + showcases
    // the elite event's winner is news
    expect(l.news.any((n) => n.story.contains('won the ${e.name}')), isTrue);
  });

  test('the user picks from invitations: a swap with a similar school, no conference mates', () {
    final l = League.create(data, userSchoolId: 7, seed: 5);
    final planned = l.planEvents();
    final inv = l.eventInvitations(planned);
    expect(inv, isNotEmpty);
    final me = l.userSchool;
    final own = planned.where((e) => e.field.contains(me.id)).firstOrNull;
    if (own != null) expect(inv.first.event, own);
    final other = inv.firstWhere((i) => i.partner != null);
    final partner = l.schoolById[other.partner!]!;
    l.chooseEvent(planned, other);
    expect(other.event.field, contains(me.id));
    expect(other.event.field, isNot(contains(partner.id)));
    if (own != null) expect(own.field, contains(partner.id));
    for (final e in planned) {
      expect(e.field.length, 8);
    }
    expect(other.event.field.where((id) => l.schoolById[id]!.conference == me.conference).length, 1);
  });

  testWidgets('the events page lists every event by tier; a bracket shows its rounds and scores', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final l = League.create(data, userSchoolId: 7, seed: 4);
    while (l.userWeek <= MidseasonEvents.firstWeek) {
      l.simWeek();
    }
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const MidseasonEventsScreen()));
    await settle(tester);
    expect(find.text('Elite'), findsOneWidget);
    final e = l.events.first;
    await tester.tap(find.text(e.name));
    await settle(tester);
    // the shared bracket layout: a tab per round, opening on the current round (week 6: Semifinals)
    expect(find.text(e.name), findsOneWidget);
    expect(find.text('Semifinal'), findsNWidgets(2));
    expect(find.text('Consolation'), findsNWidgets(2));
    await tester.ensureVisible(find.widgetWithText(Tab, 'Quarterfinals'));
    await settle(tester);
    await tester.tap(find.widgetWithText(Tab, 'Quarterfinals'));
    await settle(tester);
    expect(find.text('Quarterfinal'), findsNWidgets(4));
    final g = l.playedGame(e.field.first, MidseasonEvents.firstWeek)!;
    expect(find.text('${g.result.homeScore}'), findsWidgets);
    expect(find.byTooltip('View Box Score'), findsNWidgets(4));
    await tester.ensureVisible(find.widgetWithText(Tab, 'Final Round'));
    await settle(tester);
    await tester.tap(find.widgetWithText(Tab, 'Final Round'));
    await settle(tester);
    expect(find.text('Championship'), findsOneWidget); // not set until round 2 is played
    expect(find.text('--'), findsNWidgets(8));
  });

  testWidgets('the dashboard shows the event seed and game of the next mid-season tournament game', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var seed = 4;
    var l = League.create(data, userSchoolId: 7, seed: seed);
    while (l.eventOf(7) == null) {
      l = League.create(data, userSchoolId: 7, seed: ++seed);
    }
    while (l.userWeek < MidseasonEvents.firstWeek) {
      l.simWeek();
    }
    final e = l.eventOf(7)!;
    final m = l.scheduledGame(7, MidseasonEvents.firstWeek)!;
    final opp = m.home.id == 7 ? m.away : m.home;
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    expect(find.text('(${e.field.indexOf(opp.id) + 1}) ${opp.school}'), findsOneWidget);
    expect(find.text('${e.name} · Quarterfinal'), findsOneWidget);
  });
}
