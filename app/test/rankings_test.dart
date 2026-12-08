import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/engine/game_engine.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/net.dart';
import 'package:campus_dynasty/league/rankings.dart';
import 'package:campus_dynasty/model/school.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  // a finished game with only the fields the ranking code reads
  PlayedGame game(League l, School home, School away, int hs, int as, int week) => PlayedGame(
    l.userSeason,
    week,
    GameResult(
      home: home,
      away: away,
      homeScore: hs,
      awayScore: as,
      homeBox: {},
      awayBox: {},
      homeRoster: const [],
      awayRoster: const [],
      playerBox: {},
      feed: const [],
      overtimes: 0,
    ),
  );

  test('roundTo matches the original round(x, places)', () {
    expect(roundTo(0.12345, 3), 0.123);
    expect(roundTo(0.4996, 3), 0.5);
    expect(roundTo(-0.0125, 2), -0.01);
  });

  test('per / recent / sov / wol / rpi on hand-checked results', () {
    final l = League.create(data, userSchoolId: 0, seed: 1);
    final s = l.schools[0], a = l.schools[1], b = l.schools[2], c = l.schools[3];
    for (final x in [s, a, b, c]) {
      x.ssnw = 0;
      x.ssnl = 0;
    }
    a.nationalRanking = 10;
    b.nationalRanking = 100;
    c.nationalRanking = 40;
    // s: beat a (wk1), lost to b (wk2), beat c (wk3)
    l.games.addAll([game(l, s, a, 70, 60, 1), game(l, b, s, 80, 75, 2), game(l, c, s, 50, 66, 3)]);
    s
      ..ssnw = 2
      ..ssnl = 1;
    a
      ..ssnw = 3
      ..ssnl = 1;
    b
      ..ssnw = 1
      ..ssnl = 3;
    c
      ..ssnw = 2
      ..ssnl = 2;
    l.userWeek = 4;
    final idx = SeasonIndex(l);

    // per: (+(256-10)/63 - 100/63 + (256-40)/63) / 256
    expect(l.per(s, idx), roundTo(((256 - 10) / 63 - 100 / 63 + (256 - 40) / 63) / 256, 3));
    // recent: 3 games, weights 1/3, 2/3, 3/3
    final expected = (512 - 10) / 256 * (1 / 3) - (256 + 100) / 256 * (2 / 3) + (512 - 40) / 256 * (3 / 3);
    expect(l.recent(s, idx), closeTo(expected, 1e-12));
    // sov: a and c combined 5-3; wol: b 1-3
    expect(l.sov(s, idx), roundTo(5 / 8, 3));
    expect(l.wol(s, idx), roundTo(1 / 4, 3));
    // rpi: own 2/3, opponents 6-6, opponents' opponents = s's record once per opponent game (2-1 x3)
    expect(l.rpi(s, idx), roundTo((2 / 3 + 6 / 12 + 6 / 9) / 4.0, 3));
    // nothing counts once the offseason starts
    l.userWeek = coachProgressWeek;
    expect(l.per(s, SeasonIndex(l)), 0);
    expect(l.recent(s, SeasonIndex(l)), 0);
  });

  test('weekly rankings: valid order, results matter more as the season goes on', () {
    final l = League.create(data, userSchoolId: 7, seed: 11);
    while (!l.regularSeasonOver) {
      l.simWeek();
      final ranks = l.schools.map((s) => s.nationalRanking).toList()..sort();
      expect(ranks, List.generate(l.schools.length, (i) => i + 1));
    }
    for (final c in l.conferences) {
      final members = l.schools.where((s) => s.conference == c.name).toList();
      final ranks = members.map((s) => s.conferenceRanking).toList()..sort();
      expect(ranks, List.generate(members.length, (i) => i + 1), reason: c.name);
      // conference standings follow conference win %
      final idx = SeasonIndex(l);
      members.sort((a, b) => a.conferenceRanking.compareTo(b.conferenceRanking));
      for (var i = 1; i < members.length; i++) {
        expect(l.conferenceWinPercentage(members[i - 1], idx) >= l.conferenceWinPercentage(members[i], idx), isTrue);
      }
    }
    // at season's end the Top 25 are winning teams
    final top25 = l.schools.where((s) => s.nationalRanking <= 25);
    final pct = top25.fold<double>(0, (a, s) => a + s.ssnw / (s.ssnw + s.ssnl)) / 25;
    expect(pct, greaterThan(0.75));
  });

  test('Top 25 news for the user school', () {
    final l = League.create(data, userSchoolId: 7, seed: 2);
    final me = l.userSchool;
    l.simWeek();
    final rank = me.nationalRanking;
    // pretend the user came from outside / inside the Top 25 and re-rank
    me.nationalRanking = rank <= 25 ? 200 : 1;
    final before = l.news.length;
    l.updateRankings();
    final story = l.news.skip(before).single.story;
    expect(story, rank <= 25 ? 'You entered the Top 25 at #$rank' : 'You fell out of the Top 25');
  });

  test('the preseason poll stays frozen during a national tournament; the NET does not', () {
    final l = League.create(data, userSchoolId: 7, seed: 4);
    for (var i = 0; i < 3; i++) {
      l.simWeek();
    }
    expect(l.userWeek, lessThan(netFirstWeek));
    final before = {for (final s in l.schools) s.id: (s.nationalRanking, s.conferenceRanking)};
    l.schools.first.ssnw += 20; // would move it if rankings ran
    l.updateRankings(national: true);
    expect({for (final s in l.schools) s.id: (s.nationalRanking, s.conferenceRanking)}, before);
    l.updateRankings(conference: true); // national ranks move, conference standings don't
    expect(l.schools.every((s) => s.conferenceRanking == before[s.id]!.$2), isTrue);
  });

  test('from week 6 the national ranking is the NET: results, not the coach', () {
    final l = League.create(data, userSchoolId: 7, seed: 4);
    while (l.userWeek <= regularSeasonFinaleWeek) {
      l.simWeek();
    }
    final scores = l.netScores();
    final byNet = [...l.schools]..sort((a, b) => scores[b.id]!.compareTo(scores[a.id]!));
    expect([for (final s in l.schools) s.nationalRanking]..sort(), [for (var i = 1; i <= l.schools.length; i++) i]);
    for (final s in byNet.take(10)) {
      expect(s.nationalRanking, byNet.indexOf(s) + 1);
    }
    // a coach's ratings no longer rank a team: the best and worst coaches' ranks follow their records
    final top25 = l.schools.where((s) => s.nationalRanking <= 25);
    expect(top25.every((s) => s.ssnw > s.ssnl), isTrue);
  });
}
