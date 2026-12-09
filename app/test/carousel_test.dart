import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/archive.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/history.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/rankings.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/util/helpers.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  League atCarousel({int seed = 8, int user = 0, int seasons = 1}) {
    final l = League.create(data, userSchoolId: user, seed: seed);
    for (var i = 0; i < seasons; i++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
      l
        ..offseasonRecords()
        ..offseasonCoaches();
      if (i == seasons - 1) break;
      l
        ..finishCarousel()
        ..offseasonPlayers();
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      l
        ..coachRecruitingUpdate()
        ..newSeason();
    }
    return l;
  }

  SchoolSeason row(int school, int coach, int season, int wins, {int round = 0}) => SchoolSeason(
    season: season,
    school: school,
    coach: coach,
    wins: wins,
    losses: 30 - wins,
    round: round,
    conferenceRound: 0,
    conferenceRank: 10,
    nationalRank: 150,
    prestigeBefore: 50,
    prestigeAfter: 50,
  );

  test('improvement, stagnation and tournament misses read the tenure', () {
    final l = atCarousel();
    final s = l.schools[40];
    final c = l.coachBySchool[s.id]!;
    l.schoolHistory.removeWhere((h) => h.school == s.id);
    c.schoolExperience = 5;
    for (var i = 0; i < 6; i++) {
      l.schoolHistory.add(row(s.id, c.id, i - 5, 3)); // three wins a year, never in the tournament
    }
    expect(l.coachImprovement(c), isTrue); // never went down
    expect(l.coachStagnation(c), isTrue); // fewer wins than years at the school every season
    l.schoolHistory.add(row(s.id, c.id, 2, 2));
    expect(l.coachImprovement(c), isFalse);
    final missed = l.coachTournamentMiss(c);
    expect(missed, l.conferencePrestige(s) >= 50);
  });

  test('retirement: the user at 75 unless Unlimited Age', () {
    final l = atCarousel();
    final me = l.userCoach..age = 75;
    expect(l.coachRetired(me), isTrue);
    l.options = l.options.copyWith(unlimitedAge: true);
    expect(l.coachRetired(me), isFalse);
    final other = l.coaches.firstWhere((c) => c.id != me.id)..age = 40;
    expect(l.coachRetired(other), isFalse);
    other.age = 74;
    expect(l.coachRetired(other), isTrue); // 65 + rand(5) + rand(5) <= 73
  });

  test('after the carousel every school has exactly one coach; vacancies were filled', () {
    final l = atCarousel(seasons: 3);
    final week = l.carousel!;
    final before = l.news.length;
    final schoolBefore = {for (final c in l.coaches) c.id: c.schoolid};
    l.finishCarousel();
    expect(l.carousel, isNull);
    for (final s in l.schools) {
      expect(l.coachBySchool[s.id], isNotNull, reason: s.school);
      expect(l.coaches.where((c) => c.schoolid == s.id).length, 1, reason: s.school);
    }
    if (week.vacancies.isNotEmpty) expect(l.news.length, greaterThan(before));
    expect(l.userWeek, coachProgressWeek + 2);
    for (final id in week.hotSeat) {
      final c = l.coaches.where((c) => c.id == id).firstOrNull;
      // still at the same school: on the hot seat now (a coach who moved on starts fresh)
      if (c != null && c.schoolid == schoolBefore[id]) expect(c.hotseat, isTrue);
    }
  });

  test('the user can take another job: old school opens up, new school is theirs', () {
    final l = atCarousel(seasons: 2);
    final week = l.carousel!;
    final open = week.vacancies.where((id) => id != l.userSchoolId).toList();
    if (open.isEmpty) return;
    final old = l.userSchool, target = l.schoolById[open.first]!, me = l.userCoach;
    week.offer = target.id;
    l.acceptOffer();
    expect(l.userSchoolId, target.id);
    expect(l.userCoach.id, me.id);
    expect(me.schoolExperience, 0);
    expect(me.schools.split(',').last, '${target.id}');
    expect(week.vacancies, contains(old.id));
    expect(l.news.last.story, '${target.school} hires ${me.name} away from ${old.school}.');
    expect(l.userFormerSchoolId, old.id); // his players there may follow him (startRetention)
    l.finishCarousel();
    expect(l.coachBySchool[old.id], isNotNull);
    expect(l.coachBySchool[old.id]!.id, isNot(me.id));
  });

  test('applying: a 100% chance always offers; a declined school cannot be asked again', () {
    final l = atCarousel(seasons: 2);
    final week = l.carousel!;
    final target = l.schools.firstWhere((s) => s.id != l.userSchoolId);
    week.vacancies
      ..clear()
      ..add(target.id);
    week.chances
      ..clear()
      ..[target.id] = 100;
    expect(l.applyForJob(target.id), isTrue);
    expect(week.offer, target.id);
    l.declineOffer();
    expect(week.offer, isNull);
    expect(week.applied, contains(target.id));
    expect(l.applyForJob(target.id), isFalse);
  });

  test('an unemployed coach is offered by program: bind((55 - program) x 4, 0, 100)', () {
    final l = atCarousel(seasons: 2);
    final week = l.carousel!..userFired = true;
    week.vacancies
      ..clear()
      ..addAll([
        for (final s in l.schools.take(30))
          if (s.id != l.userSchoolId) s.id,
      ]);
    l.computeJobChances();
    for (final id in week.vacancies) {
      expect(week.chances[id], bind((55 - l.programRating(l.schoolById[id]!)) * 4, 0, 100));
    }
  });

  test('saving mid-carousel', () {
    final l = atCarousel(seasons: 2);
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(jsonEncode(leagueToSave(back)), jsonEncode(leagueToSave(l)));
    expect(back.carousel!.vacancies, l.carousel!.vacancies);
    back.finishCarousel();
    expect(back.draft, isNotEmpty);
  });

  test('rivalry: the record against the rivals over the tenure weighs on the fire rating and the hot seat', () {
    final l = atCarousel(seasons: 3);
    for (final c in l.coaches.where((c) => c.schoolid >= 0).take(40)) {
      final s = l.schoolById[c.schoolid]!;
      final rivals = {s.conferenceRival, s.nationalRival}..removeWhere((id) => id < 0);
      final r = l.rivalryRecord(c);
      // every game counted is against a rival, in a season he coached there
      final seasons = {
        for (final h in l.historyOf(s.id))
          if (h.coach == c.id) h.season,
        l.userSeason,
      };
      // every season's results (earlier seasons are in the archive)
      final expected = l
          .resultsOf(s.id)
          .where((g) => seasons.contains(g.season) && rivals.contains(g.opponentOf(s.id)));
      expect(r.wins + r.losses, expected.length, reason: s.school);
      // postseason meetings weigh more
      var ww = 0, wl = 0;
      for (final g in expected) {
        final k = Carousel.rivalryWeight(g.week);
        g.wonBy(s.id) ? ww += k : wl += k;
      }
      expect(l.weightedRivalryRecord(c), (wins: ww, losses: wl), reason: s.school);
      expect(l.rivalryPressure(c), bind((ww - wl) * 25, -300, 300));
      final losing = c.schoolExperience >= 3 && ww + wl >= 6 && ww * 4 <= ww + wl && s.ssnw < 25;
      expect(l.coachLosingRivalry(c), losing, reason: s.school);
      if (losing && !l.coachImprovement(c)) expect(l.coachHotSeated(c), isTrue, reason: s.school);
    }
  });

  test('job security: the carousel rules read as a status for the user', () {
    final l = atCarousel(seasons: 2);
    final c = l.userCoach;
    final job = l.jobSecurity();
    expect(job.level, inInclusiveRange(0, 4));
    expect(job.reasons, isNotEmpty);
    // on the hot seat it says so; fired-if-today wins over everything
    c.hotseat = true;
    final hot = l.jobSecurity();
    expect(hot.level, l.coachFired(c) ? 4 : 3);
    expect(
      hot.reasons.first,
      l.coachFired(c) ? 'Fired if the season ended today' : 'On the hot seat since last season',
    );
    c.hotseat = false;
    if (!l.coachHotSeated(c) && !l.coachFired(c)) expect(l.jobSecurity().level, lessThan(2));
  });
}
