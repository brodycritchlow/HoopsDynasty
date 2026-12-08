import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/create/schedule_create.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/nil.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/util/helpers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League toRecruiting({int seed = 8, int user = 0}) {
    final l = League.create(data, userSchoolId: user, seed: seed);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    return l;
  }

  test('money format', () {
    expect(nilMoney(450), r'$450K');
    expect(nilMoney(1250), r'$1.25M');
    expect(nilMoney(15500), r'$15.5M');
    expect(nilMoney(-90), r'-$90K');
  });

  test('buy games: non-conference, host 20+ prestige above, guarantee 60K-135K', () {
    final l = League.create(data, userSchoolId: 0, seed: 5);
    expect(l.buyGames, isNotEmpty);
    for (final b in l.buyGames) {
      final home = l.schoolById[b.home]!, away = l.schoolById[b.away]!;
      expect(b.week, lessThan(Nil.buyGameWeeks));
      expect(home.conference, isNot(away.conference));
      expect(home.prestige - away.prestige, greaterThanOrEqualTo(Nil.buyGameGap));
      expect(b.guarantee, inInclusiveRange(60, 135));
      expect(l.schedule[b.week].any((m) => m.home.id == b.home && m.away.id == b.away), isTrue);
    }
    // only big programs pay guarantees
    expect(l.buyGames.every((b) => l.schoolById[b.home]!.prestige >= ScheduleFactory.buyHostPrestige), isTrue);
  });

  test('a lost buy game makes the news (the user\'s, or a ranked host\'s)', () {
    final l = League.create(data, userSchoolId: 0, seed: 5);
    for (var w = 0; w < Nil.buyGameWeeks; w++) {
      l.simWeek();
    }
    final stories = l.news.where((n) => n.story.contains('in a buy game')).toList();
    final upsets = l.buyGames.where((b) {
      final g = l.playedGame(b.home, b.week + 1);
      return g != null && !g.wonBy(b.home); // (rankings have moved since, so every lost one bounds it)
    });
    expect(upsets, isNotEmpty);
    expect(stories, isNotEmpty);
    expect(stories.length, lessThanOrEqualTo(upsets.length));
    for (final n in stories) {
      final g = n.game!;
      expect(l.buyGameOf(g.week - 1, g.home.id), isNotNull);
      expect(g.wonBy(g.away.id), isTrue);
      expect(n.story, contains('guarantee'));
    }
  });

  test('custom schedule: the venue the user chose is kept', () {
    final l = League.create(data, userSchoolId: 0, seed: 3);
    final me = l.userSchool;
    final picks = l.schools
        .where((s) => s.conference != me.conference && s.id != me.nationalRival && s.id != me.id)
        .take(14)
        .toList();
    final home = [for (var i = 0; i < 14; i++) i < 10];
    final weeks = ScheduleFactory(Rng(11)).create(l.schools, user: me, custom: picks, customHome: home);
    for (var w = 0; w < 14; w++) {
      final m = weeks[w].firstWhere((m) => m.home.id == me.id || m.away.id == me.id);
      expect(m.home.id == me.id, home[w], reason: 'week $w venue');
    }
  });

  test('funds: bigger programs get more; income parts add up', () {
    final l = toRecruiting();
    final byPrestige = [...l.schools]..sort((a, b) => b.prestige.compareTo(a.prestige));
    final top = byPrestige.first, bottom = byPrestige.last;
    expect(l.nilBase(top), greaterThan(l.nilBase(bottom) * 10));
    expect(l.nilFund[top.id]!, greaterThan(l.nilFund[bottom.id]!));
    final r = l.userNilReport;
    final income = r['base']! + r['gate']! + r['buyGames']! + r['carry']!;
    expect(l.nilFund[l.userSchoolId], income < 0 ? 0 : income);
    // computer schools offer NIL to their targets, at most 1.5x the value
    var offers = 0;
    for (final rec in l.recruits) {
      for (final t in l.targetsOf(rec)) {
        if (t.school == l.userSchoolId) {
          expect(t.nil, 0);
        } else if (t.nil > 0) {
          offers++;
          expect(t.nil, lessThanOrEqualTo(l.nilValue(rec) * 1.5 + 5));
        }
      }
    }
    expect(offers, greaterThan(100));
  });

  test('market value falls with rank', () {
    final l = toRecruiting();
    final byRank = [...l.recruits]..sort((a, b) => a.natrank.compareTo(b.natrank));
    expect(l.nilValue(byRank.first), greaterThan(1000));
    expect(l.nilValue(byRank[49]), inInclusiveRange(350, 650));
    expect(l.nilValue(byRank.last), lessThan(40));
    for (var i = 1; i < byRank.length; i++) {
      expect(l.nilValue(byRank[i]), lessThanOrEqualTo(l.nilValue(byRank[i - 1])));
    }
  });

  test('user offers: limited by the fund and 2x value, raise his rating, paid only on commit', () {
    final l = toRecruiting();
    l.nilFund[l.userSchoolId] = 1000;
    final rs = l.uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank));
    final a = rs[30], b = rs[31];
    l.setUserNil(a, 999999);
    expect(l.target(a, l.userSchoolId)!.nil, (l.nilValue(a) * 2).clamp(0, 1000));
    l.setUserNil(b, 999999);
    expect(l.userNilOutstanding(), lessThanOrEqualTo(1000));
    expect(l.userNilAvailable, 1000 - l.userNilOutstanding());

    final t = l.target(a, l.userSchoolId)!..total = 100;
    final withNil = l.recruitTargetRating(a, t);
    final offer = t.nil;
    t.nil = 0;
    expect(withNil, greaterThan(l.recruitTargetRating(a, t) * 4));
    t.nil = offer;

    // he commits elsewhere: nothing is paid and the offer frees up
    final other = l.schools.firstWhere((s) => s.id != l.userSchoolId && l.scholarshipsUsed(s) < 13);
    final before = l.userNilAvailable;
    l.payNil(a, other, -1);
    a.committed = other.id;
    expect(l.nilFund[l.userSchoolId], 1000);
    expect(l.userNilAvailable, before + offer);
  });

  test('shares on the recruit page are the ones shown after Advance', () {
    final l = toRecruiting(seed: 77, user: 7);
    final r = (l.uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank)))[60];
    l.setUserQuota(r, l.userBudget ~/ 2);
    l.nilFund[l.userSchoolId] = 5000;
    l.setUserNil(r, l.nilValue(r));
    final ahead = {for (final t in l.targetsOf(r)) t.school: l.recruitTargetRating(r, t, nextWeek: true)};
    l.advanceRecruitingPhase(); // spend this week (no decisions), then look as the next week does
    l.userWeek++;
    for (final t in l.targetsOf(r)) {
      final after = l.recruitTargetRating(r, t, projected: true);
      expect(after, closeTo(ahead[t.school]!, ahead[t.school]!.abs() * 1e-9 + 1e-12));
    }
  });

  test('lost recruits: only ones the user put points or NIL on, never walk-ons', () {
    final l = toRecruiting(seed: 21, user: 3);
    final rs = l.uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank));
    l.setUserQuota(rs[5], 10);
    l.nilFund[l.userSchoolId] = 1000;
    l.setUserNil(rs[6], 100);
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l.coachRecruitingUpdate();
    // the automatic suitor entries (bonus points only) don't count
    final auto = l.recruits.where((r) => (l.target(r, l.userSchoolId)?.total ?? 0) > 0).length;
    expect(auto, greaterThan(2));
    expect(l.userRecruited, {rs[5].id, rs[6].id});
    expect(l.recruits.where(l.userPursued).length, 2);
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.userRecruited, l.userRecruited);
  });

  test('a commit to the user pays the offer and records the deal', () {
    final l = toRecruiting();
    l.nilFund[l.userSchoolId] = 3000;
    final r = (l.uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank)))[60];
    l.setUserNil(r, 300);
    final player = l.recruitToPlayer(r, l.userSchool);
    l.payNil(r, l.userSchool, player.id);
    expect(l.nilFund[l.userSchoolId], 2700);
    expect(l.nilDeals[player.id], 300);
  });

  test('a whole recruiting cycle: deals paid, no fund below zero, saved and loaded', () {
    final l = toRecruiting(seed: 21, user: 3);
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l.coachRecruitingUpdate();
    expect(l.nilDeals, isNotEmpty);
    for (final v in l.nilFund.values) {
      expect(v, greaterThanOrEqualTo(0));
    }
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.nilFund, l.nilFund);
    expect(back.nilDeals, l.nilDeals);
    expect(back.userNilReport, l.userNilReport);
    expect(back.buyGames.length, l.buyGames.length);
    final t = l.targets.values.expand((x) => x).firstWhere((t) => t.nil > 0);
    expect(back.targetsOf(back.recruits.firstWhere((r) => r.id == t.recruit)).any((x) => x.nil == t.nil), isTrue);

    l.newSeason();
    expect(l.buyGames, isNotEmpty);
    final active = {for (final roster in l.rosters.values) ...roster.map((p) => p.id)};
    expect(l.nilDeals.keys.every(active.contains), isTrue);
  });
}
