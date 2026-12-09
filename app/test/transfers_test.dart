import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/create/recruit_create.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/nil.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/sanity.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/league/transfers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  /// A league at the Retention screen (after the draft and graduation).
  League toRetention({int seed = 77, int user = 7}) {
    final l = League.create(data, userSchoolId: user, seed: seed);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers(interactive: true);
    return l;
  }

  test('retention: the user\'s players at risk, with a reason; paying cuts the risk', () {
    final l = toRetention();
    expect(l.inRetention, isTrue);
    expect(l.userWeek, lessThan(Recruiting.recruitingWeek));
    expect(l.nilAsks, isNotEmpty);
    for (final a in l.nilAsks) {
      final p = l.playerById(a.player)!;
      expect(p.schoolid, l.userSchoolId);
      expect(p.onScholarship, 1);
      expect(a.risk, inInclusiveRange(2, 90));
      expect(a.paidRisk, lessThan(a.risk));
      expect(['nil', 'noNil', 'minutes'], contains(a.reason));
      expect(a.raise, greaterThan(0));
    }
    // computer schools' leavers are already in the portal (off their rosters)
    expect(l.portalPlayers, isNotEmpty);
    for (final p in l.portalPlayers.values) {
      expect(l.rosters[p.schoolid]!.contains(p), isFalse);
    }
  });

  test('paying: comes out of the fund, can be undone, never beyond the fund', () {
    final l = toRetention();
    final a = l.nilAsks.first;
    l.nilFund[l.userSchoolId] = a.raise + 10;
    expect(l.setUserRetention(a, true), isTrue);
    expect(l.nilFund[l.userSchoolId], 10);
    expect(l.setUserRetention(a, false), isTrue);
    expect(l.nilFund[l.userSchoolId], a.raise + 10);
    l.nilFund[l.userSchoolId] = a.raise - 5;
    expect(l.setUserRetention(a, true), isFalse);
    expect(a.paid, isNot(true));
  });

  test('transfers join the recruiting class (TR), ranked in; ~3-7 a team', () {
    final l = toRetention();
    l.startRecruiting();
    expect(l.inRetention, isFalse);
    expect(l.userWeek, Recruiting.recruitingWeek);
    final tr = l.recruits.where((r) => r.isTransfer).toList();
    expect(tr.length / l.schools.length, inInclusiveRange(3.0, 7.0));
    final ranks = l.recruits.map((r) => r.natrank).toList()..sort();
    expect(ranks, List.generate(l.recruits.length, (i) => i + 1)); // one national ranking
    for (final r in tr) {
      final p = l.portalPlayers[r.transferPlayer]!;
      expect(r.overall, p.overall);
      expect(r.highSchool, l.schoolById[r.transferFrom]!.school);
      // his old school doesn't recruit him back
      expect(l.targetsOf(r).any((t) => t.school == r.transferFrom), isFalse);
    }
  });

  test('a transfer commit moves the player himself; unsigned ones go home on signing day', () {
    final l = toRetention(seed: 21, user: 3);
    l.startRecruiting();
    final tr = l.recruits.where((r) => r.isTransfer).toList();
    final before = {for (final r in tr) r.transferPlayer: l.portalPlayers[r.transferPlayer]!};
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l.coachRecruitingUpdate();
    expect(l.portalPlayers, isEmpty);
    var moved = 0;
    for (final r in tr) {
      final p = before[r.transferPlayer]!;
      if (r.isCommitted) {
        moved++;
        expect(p.schoolid, r.committed);
        expect(l.rosters[r.committed]!.contains(p), isTrue);
        expect(p.gradeid, greaterThan(1)); // he keeps his class
      } else {
        expect(l.recruits.contains(r), isFalse);
        final home = l.rosters[r.transferFrom]!.contains(p);
        expect(home || l.formerPlayers.containsKey(p.id), isTrue);
      }
    }
    expect(moved, greaterThan(tr.length ~/ 2));
    for (final s in l.schools) {
      expect(l.scholarshipsUsed(s), lessThanOrEqualTo(13), reason: s.school);
      expect(l.nilFund[s.id]!, greaterThanOrEqualTo(0));
    }
  });

  test('the user can recruit a transfer with points and NIL', () {
    final l = toRetention();
    l.startRecruiting();
    final r =
        (l.recruits.where((r) => r.isTransfer && r.transferFrom != l.userSchoolId).toList()
              ..sort((a, b) => b.natrank.compareTo(a.natrank)))
            .first; // a modest one
    l.setUserQuota(r, l.userBudget);
    l.nilFund[l.userSchoolId] = 5000;
    l.setUserNil(r, l.nilValue(r) * 2);
    expect(l.userPursued(r), isTrue);
    expect(l.recruitTargetRating(r, l.target(r, l.userSchoolId)!, projected: true), greaterThan(0));
  });

  test('retention and portal players survive save -> load', () {
    final l = toRetention();
    l.setUserRetention(l.nilAsks.first, true);
    var back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.inRetention, isTrue);
    expect(back.nilAsks.length, l.nilAsks.length);
    expect(back.nilAsks.first.paid, isTrue);
    expect(back.portalPlayers.keys.toSet(), l.portalPlayers.keys.toSet());
    l.startRecruiting();
    back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    final tr = back.recruits.where((r) => r.isTransfer).toList();
    expect(tr.length, l.recruits.where((r) => r.isTransfer).length);
    expect(tr.every((r) => back.portalPlayers.containsKey(r.transferPlayer)), isTrue);
  });

  test("the user's transfers out are listed with where they stand", () {
    final l = toRetention();
    for (final a in [...l.nilAsks]) {
      a.paid = false; // nobody paid: likelier to lose someone
    }
    l.startRecruiting();
    for (final id in l.userTransfersOut) {
      expect(l.transferOutStatus(id), 'In the portal');
      expect(l.recruits.any((r) => r.transferPlayer == id && r.transferFrom == l.userSchoolId), isTrue);
    }
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l.coachRecruitingUpdate();
    for (final id in l.userTransfersOut) {
      expect(l.transferOutStatus(id), isNot('In the portal'));
    }
  });

  test('every transfer out of the user\'s school is a notification, and the summary flag is saved', () {
    // a seed and school where someone leaves
    League? l;
    for (var seed = 1; seed < 40 && l == null; seed++) {
      final c = toRetention(seed: seed, user: 7);
      for (final a in [...c.nilAsks]) {
        a.paid = false;
      }
      c.startRecruiting();
      if (c.userTransfersOut.isNotEmpty) l = c;
    }
    final league = l!;
    expect(league.transferSummaryPending, isTrue);
    final notified = [for (final i in league.notifications) league.news[i].story];
    for (final id in league.userTransfersOut) {
      final p = league.playerById(id)!;
      expect(notified, contains('${p.position} ${p.name} entered the transfer portal.'));
    }
    var back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(league))) as Map<String, dynamic>);
    expect(back.transferSummaryPending, isTrue);
    league.transferSummaryPending = false;
    back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(league))) as Map<String, dynamic>);
    expect(back.transferSummaryPending, isFalse);

    // where each one ends up is a notification too
    league.notifications.clear();
    while (league.inRecruiting) {
      league.advanceRecruitingWeek();
    }
    league.coachRecruitingUpdate();
    final later = [for (final i in league.notifications) league.news[i].story];
    for (final id in league.userTransfersOut) {
      final name = (league.playerById(id) ?? league.formerPlayers[id])!.name;
      expect(later.where((s) => s.contains(name)), isNotEmpty, reason: '$name: $later');
    }
    expect(league.sanityIssues(), isEmpty);
  });

  test('the consistency checks pass through a season and offseason, and catch a broken roster', () {
    final l = League.create(data, userSchoolId: 7, seed: 5);
    expect(l.sanityIssues(), isEmpty);
    while (l.canSimWeek) {
      l.simWeek();
    }
    expect(l.sanityIssues(), isEmpty);
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers(interactive: true);
    expect(l.sanityIssues(), isEmpty);
    l.startRecruiting();
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
      expect(l.sanityIssues(), isEmpty, reason: 'week ${l.userWeek}');
    }
    l.coachRecruitingUpdate();
    expect(l.sanityIssues(), isEmpty);
    l.newSeason();
    expect(l.sanityIssues(), isEmpty);

    final p = l.rosters[l.userSchoolId]!.first;
    l.rosters[l.schools.firstWhere((s) => s.id != l.userSchoolId).id]!.add(p);
    expect(l.sanityIssues().join('\n'), contains('on two rosters'));
  });

  test('transfers are rated on their own scale: a few 5-stars, mostly 2-3 stars, none below 2', () {
    final l = toRetention();
    l.startRecruiting();
    final tr = l.recruits.where((r) => r.isTransfer).toList();
    final count = <int, int>{};
    for (final r in tr) {
      count.update(RecruitFactory.recruitStars(r), (v) => v + 1, ifAbsent: () => 1);
    }
    expect(count.keys.every((k) => k >= 2), isTrue, reason: '$count');
    expect(count[5]! / tr.length, lessThanOrEqualTo(0.01));
    expect((count[5]! + count[4]!) / tr.length, closeTo(0.06, 0.01));
    expect(count[2]! / tr.length, closeTo(0.60, 0.02));
    // better transfers never rate below worse ones
    tr.sort((a, b) => RecruitFactory.recruitComposite(b).compareTo(RecruitFactory.recruitComposite(a)));
    for (var i = 1; i < tr.length; i++) {
      expect(tr[i].transferStars, lessThanOrEqualTo(tr[i - 1].transferStars));
    }
    // saved; an older save without them is rated on load
    var back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect([for (final r in back.recruits) r.transferStars], [for (final r in l.recruits) r.transferStars]);
    final json = jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>;
    for (final r in json['recruits'] as List) {
      (r as Map).remove('transferStars');
    }
    back = leagueFromSave(data, json);
    expect([for (final r in back.recruits) r.transferStars], [for (final r in l.recruits) r.transferStars]);
  });

  test('players from the school the user left may follow him: told, keener on his school, still recruited', () {
    final l = League.create(data, userSchoolId: 7, seed: 77);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel();
    // as if the user had just been hired away from the weakest program (acceptOffer sets this)
    final old = ([...l.schools]..removeWhere((s) => s.id == l.userSchoolId))
      ..sort((a, b) => a.prestige.compareTo(b.prestige));
    final from = old.first;
    final coached = {for (final p in l.rosters[from.id]!) p.id};
    l.userFormerSchoolId = from.id;
    l.offseasonPlayers(interactive: true);
    expect(l.userFormerSchoolId, -1);
    expect(l.coachFollowers, isNotEmpty);
    final followers = l.recruits.where((r) => l.coachFollowers.contains(r.id)).toList();
    expect(followers, hasLength(l.coachFollowers.length));
    final me = l.userSchool;
    for (final r in followers) {
      expect(r.transferFrom, from.id);
      expect(coached, contains(r.transferPlayer));
      expect(r.isCommitted, isFalse);
      expect(l.isFollowing(r, me), isTrue);
      expect(l.isFollowing(r, from), isFalse);
      expect(l.news.any((n) => n.story.contains('${r.name} entered the transfer portal from ${from.school}')), isTrue);
      // keener on the user's school than he would be otherwise
      final keen = l.recruitInterestInSchool(r, me);
      l.coachFollowers.remove(r.id);
      expect(keen, greaterThan(l.recruitInterestInSchool(r, me)));
      l.coachFollowers.add(r.id);
    }
    // not on the user's board automatically: he still has to be recruited
    l.startRecruiting();
    for (final r in followers) {
      expect(l.target(r, me.id)?.quota ?? 0, 0);
    }
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.coachFollowers, l.coachFollowers);
  });

  test('a follow chance: more for a step up and for starters, 3..30', () {
    final l = toRetention();
    final weakest = ([...l.schools]..sort((a, b) => a.prestige.compareTo(b.prestige))).first;
    final p = l.rosters[weakest.id]!.first;
    final stepUp = l.followChance(p, weakest);
    expect(stepUp, inInclusiveRange(3, 30));
    final best = ([...l.schools]..sort((a, b) => b.prestige.compareTo(a.prestige))).first;
    final q = l.rosters[best.id]!.first;
    expect(l.followChance(q, best), lessThanOrEqualTo(stepUp + 5));
  });
}
