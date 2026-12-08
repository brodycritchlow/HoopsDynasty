import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/create/recruit_create.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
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

  test('class: three per school, three quality tiers, ranked by composite', () {
    final f = RecruitFactory(data, Rng(3));
    final c = f.createRecruitingClass(liteMode: false, firstId: 1);
    expect(c.length, 768);
    expect(f.createRecruitingClass(liteMode: true, firstId: 1).length, 384);
    final byRank = [...c]..sort((a, b) => a.natrank.compareTo(b.natrank));
    expect(byRank.map((r) => r.natrank), List.generate(768, (i) => i + 1));
    for (var i = 1; i < byRank.length; i++) {
      expect(RecruitFactory.recruitComposite(byRank[i - 1]) >= RecruitFactory.recruitComposite(byRank[i]), isTrue);
    }
    for (var pos = 1; pos <= 5; pos++) {
      final ranks = c.where((r) => r.positionid == pos).map((r) => r.posrank).toList()..sort();
      expect(ranks, List.generate(ranks.length, (i) => i + 1));
    }
    for (final r in c) {
      for (final v in [r.overall, r.pot, r.ins, r.blk]) {
        expect(v, inInclusiveRange(40, 99));
      }
    }
  });

  test('normal quantile matches known values', () {
    expect(RecruitFactory.normalQuantile(0.5), closeTo(0, 1e-9));
    expect(RecruitFactory.normalQuantile(0.975), closeTo(1.959964, 1e-4));
    expect(RecruitFactory.normalQuantile(0.01), closeTo(-2.326348, 1e-4));
  });

  test('targets: every recruit chased by at most five schools; user quotas start at zero', () {
    final l = toRecruiting();
    expect(l.userWeek, Recruiting.recruitingWeek);
    expect(l.userBudget, greaterThan(0));
    for (final r in l.uncommittedRecruits) {
      expect(l.targetsOf(r).length, lessThanOrEqualTo(5));
      for (final t in l.targetsOf(r)) {
        expect(t.bonus, inInclusiveRange(0, 60));
        if (t.school == l.userSchoolId) expect(t.quota, 0);
      }
    }
    expect(l.targets.values.fold<int>(0, (a, t) => a + t.length), greaterThan(l.recruits.length));
  });

  test('user quota comes out of the budget and goes back when he commits elsewhere', () {
    final l = toRecruiting();
    final budget = l.userBudget;
    final r = (l.uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank)))[200];
    l.setUserQuota(r, 10);
    expect(l.userBudget, budget - 10);
    expect(l.target(r, l.userSchoolId)!.quota, 10);
    l.setUserQuota(r, 4);
    expect(l.userBudget, budget - 4);
    l.setUserQuota(r, budget + 100); // capped at what is available
    expect(l.userBudget, 0);
    l.setUserQuota(r, 0);
    expect(l.userBudget, budget);
  });

  test('three weeks: almost everyone commits, rosters refill, scholarships respected', () {
    final l = toRecruiting();
    final before = {for (final s in l.schools) s.id: l.rosters[s.id]!.length};
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    expect(l.userWeek, Recruiting.recruitingReviewWeek);
    expect(l.userBudget, 0);
    // high-school recruits (a quarter of the transfers find no school, by design; transfers also take
    // scholarships that freshmen used to get, so fewer high-schoolers sign than before the portal)
    final hs = l.recruits.where((r) => !r.isTransfer).toList();
    expect(hs.where((r) => r.isCommitted).length / hs.length, greaterThan(0.75));
    // signing day: walk-ons fill any position the class left short (a whole position can be signed out)
    l.signWalkOns();
    for (final s in l.schools) {
      final roster = l.rosters[s.id]!;
      expect(roster.length, greaterThanOrEqualTo(before[s.id]!));
      for (var pos = 1; pos <= 5; pos++) {
        expect(roster.where((p) => p.positionid == pos).length, greaterThanOrEqualTo(2), reason: s.school);
      }
      final scholarship = roster.where((p) => p.onScholarship == 1).length;
      expect(scholarship, lessThanOrEqualTo(13 + 5), reason: '${s.school} $scholarship'); // seniors had left already
    }
    // new players are freshmen with the recruit's ratings, give or take
    final r = l.recruits.firstWhere((r) => r.isCommitted && r.natrank > 0 && r.natrank <= 768);
    final p = l.rosters[r.committed]!.firstWhere((p) => p.name == r.name);
    expect(p.gradeid, 1);
    expect((p.overall - r.overall).abs(), lessThanOrEqualTo(8));
  });

  test('the best recruits mostly go to strong programs', () {
    final l = toRecruiting(seed: 13);
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    final top = (l.recruits.where((r) => r.isCommitted && r.natrank <= 25).toList());
    final avg = top.fold<int>(0, (a, r) => a + l.schoolById[r.committed]!.prestige) / top.length;
    final all = l.schools.fold<int>(0, (a, s) => a + s.prestige) / l.schools.length;
    expect(avg, greaterThan(all + 10));
  });

  test('review, new season with a new class, and saving mid-recruiting', () {
    final l = toRecruiting();
    l.advanceRecruitingWeek();
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    final a = jsonEncode(leagueToSave(back)), b = jsonEncode(leagueToSave(l));
    if (a != b) {
      var i = 0;
      while (i < a.length && a[i] == b[i]) {
        i++;
      }
      fail('differs at $i: ...${b.substring(i - 150, i + 40)} vs ...${a.substring(i - 20, i + 40)}');
    }
    while (back.inRecruiting) {
      back.advanceRecruitingWeek();
    }
    final recs = {for (final c in back.coaches) c.id: c.rec};
    back.coachRecruitingUpdate();
    expect(back.userWeek, 49);
    expect(back.coaches.every((c) => c.rec >= 40 && c.rec <= 99), isTrue);
    expect(back.coaches.any((c) => c.rec != recs[c.id]), isTrue);
    back.newSeason();
    expect(back.userSeason, 2);
    expect(back.recruits.length, 768);
    expect(back.recruits.every((r) => !r.isCommitted), isTrue);
    expect(back.targets, isEmpty);
  });

  test('the recruiting cache changes nothing: same commits, targets and funds with it off', () {
    final base = toRecruiting(seed: 31, user: 5);
    final json = jsonEncode(leagueToSave(base));
    Map<String, Object> run(bool cache) {
      League.useRecruitingCache = cache;
      try {
        final l = leagueFromSave(data, jsonDecode(json) as Map<String, dynamic>);
        while (l.inRecruiting) {
          l.advanceRecruitingWeek();
        }
        l.coachRecruitingUpdate();
        return {
          'commits': {for (final r in l.recruits) '${r.id}': r.committed},
          'funds': {for (final e in l.nilFund.entries) '${e.key}': e.value},
          'totals': [
            for (final list in l.targets.values)
              for (final t in list) '${t.school}:${t.recruit}:${t.total}',
          ],
        };
      } finally {
        League.useRecruitingCache = true;
      }
    }

    final on = run(true), off = run(false);
    expect(on['commits'], off['commits']);
    expect(on['funds'], off['funds']);
    expect(on['totals'], off['totals']);
  });
}
