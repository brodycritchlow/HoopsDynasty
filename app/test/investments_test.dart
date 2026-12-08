import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/investments.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/nil.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/league/transfers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  /// A league at Upgrade Coach (week 42) with [points] to spend.
  League atUpgrade({int points = 30, int age = 50}) {
    final l = League.create(data, userSchoolId: 7, seed: 9);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l.userCoach.age = age - 1;
    l.offseasonRecords();
    l.userUpgradePoints = points;
    return l;
  }

  test('investing spends points, can be taken back, stops at its limit', () {
    final l = atUpgrade();
    l.invest('boosters');
    expect(l.userUpgradePoints, 29);
    expect(l.investmentLevel('boosters'), 1);
    l.divest('boosters');
    expect(l.userUpgradePoints, 30);
    expect(l.userInvestments, isEmpty);
    for (var i = 0; i < 12; i++) {
      l.invest('boosters');
    }
    expect(l.investmentLevel('boosters'), 10);
    expect(l.userUpgradePoints, 20);
    // not enough points
    l.userUpgradePoints = 1;
    expect(l.canInvest('camp'), isFalse);
  });

  test('facilities raise prestige now, never past the conference ceiling', () {
    final l = atUpgrade();
    final me = l.userSchool;
    final conf = l.conferences.firstWhere((c) => c.name == me.conference);
    me.prestige = conf.upper - 1;
    l.invest('facilities');
    expect(me.prestige, conf.upper);
    expect(l.canInvest('facilities'), isFalse);
    l.divest('facilities');
    expect(me.prestige, conf.upper - 1);
    expect(l.userUpgradePoints, 30);
  });

  test('boosters, camp and staff pay off at retention, training and recruiting; cleared next season', () {
    final l = atUpgrade();
    l
      ..invest('boosters')
      ..invest('boosters')
      ..invest('camp')
      ..invest('staff')
      ..invest('staff');
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.userInvestments, l.userInvestments);
    l
      ..offseasonCoaches()
      ..finishCarousel();
    final base = l.nilIncome(l.userSchool);
    l.offseasonPlayers(interactive: true);
    expect(
      l.nilFund[l.userSchoolId]! + l.nilAsks.where((a) => a.paid == true).fold<int>(0, (a, x) => a + x.raise),
      base.base + base.gate + base.buyGames + base.carry + 200,
    );
    for (final p in l.trainingPlayers()) {
      expect(l.trainingPoints[p.id], greaterThanOrEqualTo(1)); // progressFactors + 1
    }
    l.startRecruiting();
    expect(l.staffBoost, closeTo(1.1, 1e-9));
    expect(l.userBudget, lessThanOrEqualTo((225 * 1.1).round()));
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l
      ..coachRecruitingUpdate()
      ..newSeason();
    expect(l.userInvestments, isEmpty);
  });

  test('the user loses ratings with age past 70: 1 a year at 71-73, 2 at 74-76', () {
    expect(ProgramInvestments.ageDecline(70), 0);
    expect(ProgramInvestments.ageDecline(71), 1);
    expect(ProgramInvestments.ageDecline(73), 1);
    expect(ProgramInvestments.ageDecline(74), 2);
    expect(ProgramInvestments.ageDecline(77), 3);
    final young = League.create(data, userSchoolId: 7, seed: 9);
    while (young.canSimWeek) {
      young.simWeek();
    }
    final c = young.userCoach..age = 73;
    c
      ..off = 99
      ..def = 99
      ..dev = 41
      ..rec = 99;
    young.offseasonRecords(); // turns 74
    expect(c.age, 74);
    expect([c.off, c.def, c.dev, c.rec], [97, 97, 40, 97]);
    final mid = atUpgrade(age: 50);
    expect(mid.userCoach.age, 50);
  });
}
