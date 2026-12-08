import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/legacy.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/main.dart';
import 'package:campus_dynasty/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test.dart' show settle;

void main() {
  late GameData data;
  late League l;
  late Set<int> titleTeam;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    l = League.create(data, userSchoolId: 0, seed: 5);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel();
    final champ = l.leagueHistory.last.champion;
    titleTeam = {for (final p in l.rosters[champ]!) p.id};
    l.offseasonPlayers();
  });

  test('school award codes: champions, final four and conference champions', () {
    final champ = l.leagueHistory.last.champion;
    final hof = l.hallOfFame.values.where((h) => h.schoolid == champ);
    final anyChampPlayer = [...l.rosters[champ]!, ...hof.map((h) => l.formerPlayers[h.id]).whereType()];
    // the title team's returning players (transfers who arrived since don't have the award)
    final returning = l.rosters[champ]!.where((p) => titleTeam.contains(p.id)).toList();
    expect(anyChampPlayer.isEmpty || returning.every((p) => p.awards.contains('nc 1 ,')), isTrue);
    expect(returning.first.awards, contains('ff 1 ,'));
  });

  test('legacy rating: awards and wins raise it; the Hall of Fame takes 11000+ or school 100+', () {
    final p = l.rosters.values.expand((r) => r).firstWhere((p) => p.carg > 0);
    final (base, _) = l.legacyRating(p, 10);
    expect(l.legacyRating(p, 30).$1, greaterThan(base));
    final saved = p.awards;
    p.awards = '${p.awards}yaismith 1,';
    expect(l.legacyRating(p, 10).$1 - base, (0.7 * 1000 * 5.2).round());
    p.awards = saved;
    expect(l.hallOfFame, isNotEmpty);
    expect(l.hallOfFame.values.every((h) => h.nationalLegacy >= 11000 || h.schoolLegacy >= 100), isTrue);
  });

  test('school records: game <= season <= career, all held by real players', () {
    expect(l.schoolRecords, hasLength(l.schools.length));
    for (final m in l.schoolRecords.values) {
      for (final k in Legacy.recordStats) {
        final g = m['g$k'], s = m['s$k'], c = m['c$k'];
        if (g == null) continue;
        expect(g.value, lessThanOrEqualTo(s!.value));
        expect(s.value, lessThanOrEqualTo(c!.value));
        expect(g.name, isNotEmpty);
      }
    }
  });

  test('Hall of Fame and records survive a save', () {
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.hallOfFame.length, l.hallOfFame.length);
    expect(
      jsonEncode(back.schoolRecords[3]!.map((k, v) => MapEntry(k, v.toJson()))),
      jsonEncode(l.schoolRecords[3]!.map((k, v) => MapEntry(k, v.toJson()))),
    );
  });

  testWidgets('History: champions, POTY, Hall of Fame, GOAT List, Records', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..seenTutorials.add('dashboard')
      ..startLeague(l);
    await tester.pumpWidget(CampusDynastyApp(state: state));
    await settle(tester);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('History'));
    await settle(tester);
    final champ = l.schoolById[l.leagueHistory.last.champion]!;
    expect(find.text(champ.school), findsWidgets);
    expect(find.text('${l.userSeason + 2018}'), findsWidgets);
    await tester.tap(find.text('POTY'));
    await settle(tester);
    final poy = l.seasonAwards.firstWhere((a) => a.conference == null).poy;
    expect(
      find.text(
        l.hallOfFame[poy]?.name ??
            l.formerPlayers[poy]?.name ??
            l.rosters.values.expand((r) => r).firstWhere((p) => p.id == poy).name,
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('GOAT List'));
    await settle(tester);
    await tester.tap(find.text('GOAT List'));
    await settle(tester);
    final goat = (l.hallOfFame.values.toList()..sort((a, b) => b.nationalLegacy.compareTo(a.nationalLegacy))).first;
    expect(find.text(goat.name), findsOneWidget);
    await tester.tap(find.text(goat.name));
    await settle(tester);
    expect(find.text('PPG'), findsOneWidget);
    await tester.tapAt(const Offset(20, 60));
    await settle(tester);
    await tester.ensureVisible(find.text('Records'));
    await settle(tester);
    await tester.tap(find.text('Records'));
    await settle(tester);
    expect(find.text('Player Records'), findsOneWidget);
    expect(find.text('Points'), findsOneWidget);
  });
}
