import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/history.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/realignment.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/model/school.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });

  SchoolSeason row(School s, int season, {int round = 0, int conf = 8, int nat = 120}) => SchoolSeason(
    season: season,
    school: s.id,
    coach: 0,
    wins: 15,
    losses: 15,
    round: round,
    conferenceRound: 0,
    conferenceRank: conf,
    nationalRank: nat,
    prestigeBefore: s.prestige,
    prestigeAfter: s.prestige,
  );

  /// A league after season 5 where [riser] (from a weak conference) has been a top-10 team and the
  /// strongest conference's weakest member has finished last without a bid; everyone else is middling.
  (League, School riser, School faller) setUpLeague({int user = 7}) {
    final l = League.create(data, userSchoolId: user, seed: 5)..userSeason = 5;
    final confs = [...l.conferences]..sort((a, b) => b.prestige.compareTo(a.prestige));
    final top = confs.first;
    final weak = confs.firstWhere((c) => c.prestige <= top.prestige - 10);
    bool ok(School s) => s.id != user && s.nationalRival < 0;
    final riser = l.schools.firstWhere((s) => s.conference == weak.name && ok(s))..prestige = top.prestige + 2;
    final faller =
        (l.schools.where((s) => s.conference == top.name && ok(s)).toList()
              ..sort((a, b) => a.prestige.compareTo(b.prestige)))
            .first;
    for (var season = 3; season <= 5; season++) {
      for (final s in l.schools) {
        l.schoolHistory.add(
          s == riser
              ? row(s, season, round: 3, conf: 1, nat: 8)
              : s == faller
              ? row(s, season, conf: 16, nat: 200)
              : row(s, season),
        );
      }
    }
    return (l, riser, faller);
  }

  test('a winning program swaps places with a struggling member of a stronger conference', () {
    final (l, riser, faller) = setUpLeague();
    final swaps = l.realignmentCandidates();
    expect(swaps, hasLength(1));
    expect(swaps.single.$1, riser);
    expect(swaps.single.$2, faller);
  });

  test('moves are announced, wait a lame-duck season, then trade conferences and rivals', () {
    final (l, riser, faller) = setUpLeague();
    final up = riser.conference, down = faller.conference;
    final riserRival = l.schoolById[riser.conferenceRival]!, fallerRival = l.schoolById[faller.conferenceRival]!;
    final notes = l.notifications.length;
    l.announceRealignment(l.realignmentCandidates());
    expect(l.notifications.length, notes + 2);
    expect(l.news.last.story, contains('will leave the $down for the $up'));
    expect(l.pendingMove(riser.id)!.effective, 7);

    // season 6 is played in the old conferences; no new wave while moves are pending
    l.userSeason = 6;
    final count = l.realignments.length;
    l.offseasonRealignment();
    expect(riser.conference, down);
    expect(faller.conference, up);
    expect(l.realignments.length, count);
    expect(l.realignments.every((r) => r.done), isTrue);
    for (final c in l.conferences) {
      expect(l.schools.where((s) => s.conference == c.name).length, 16);
    }
    expect(riser.conferenceRival, fallerRival.id);
    expect(fallerRival.conferenceRival, riser.id);
    expect(faller.conferenceRival, riserRival.id);
    expect(riserRival.conferenceRival, faller.id);
    // the old arch rivals stay rivals across the conference line (national rivals)
    expect(riser.nationalRival, riserRival.id);
    expect(riserRival.nationalRival, riser.id);
    expect(faller.nationalRival, fallerRival.id);

    // history keeps each season's conference
    expect(l.conferenceIn(riser.id, 6), up);
    expect(l.conferenceIn(riser.id, 7), down);

    // the cooldown holds off the next wave
    l.userSeason = 8;
    l.offseasonRealignment();
    expect(l.realignments.length, count);

    // saved and loaded
    final back = leagueFromSave(data, jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>);
    expect(back.realignments.length, count);
    expect(back.conferenceIn(riser.id, 6), up);
  });

  test('the user can be invited up but is never pushed out', () {
    final (l, riser, faller) = setUpLeague();
    l.userSchoolId = faller.id;
    expect(l.realignmentCandidates(), isEmpty);
    l.userSchoolId = riser.id;
    expect(l.realignmentCandidates().single.$2, faller);
  });

  test('no wave in the first seasons', () {
    final (l, _, _) = setUpLeague();
    l.userSeason = 3;
    l.offseasonRealignment();
    expect(l.realignments, isEmpty);
  });
}
