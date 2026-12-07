import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:flutter_test/flutter_test.dart';

/// Times each part of six seasons, to find what grows with the save.
void main() {
  test('season timing', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    final sw = Stopwatch();
    int t(void Function() f) {
      sw
        ..reset()
        ..start();
      f();
      return sw.elapsedMilliseconds;
    }

    for (var season = 1; season <= 6; season++) {
      final weeks = <int>[];
      while (l.canSimWeek) {
        weeks.add(t(l.simWeek));
      }
      final reg = weeks.take(30).fold(0, (a, b) => a + b);
      final post = weeks.skip(30).fold(0, (a, b) => a + b);
      final parts = [t(l.offseasonRecords), t(l.offseasonCoaches), t(l.finishCarousel), t(l.offseasonPlayers)];
      final off = parts.fold(0, (a, b) => a + b);
      final rec = t(() {
        while (l.inRecruiting) {
          l.advanceRecruitingWeek();
        }
        l
          ..coachRecruitingUpdate()
          ..newSeason();
      });
      // ignore: avoid_print
      print(
        'season $season sizes: recruits ${l.recruits.length} uncommitted ${l.recruits.where((r) => !r.isCommitted).length} '
        'targets ${l.targets.values.fold(0, (a, b) => a + b.length)} roster ${l.rosters.values.fold(0, (a, b) => a + b.length)} '
        'coaches ${l.coaches.length} former ${l.formerPlayers.length} playerHist ${l.playerHistory.length} schoolHist ${l.schoolHistory.length} '
        'walkOns ${l.walkOns.length} weeklyRanks ${l.weeklyRanks.length}',
      );
      var saveLen = 0;
      leagueSaveParts(l); // warm, as the weekly autosaves would have
      late ({Map<String, dynamic> rest, String games, String formerPlayers}) sp;
      final build = t(() => sp = leagueSaveParts(l));
      final save = t(() => saveLen = spliceSave(jsonEncode(sp.rest), sp.games, sp.formerPlayers).length);
      // ignore: avoid_print
      print('season $season autosave: main-thread build ${build}ms, isolate encode ${save}ms');
      // ignore: avoid_print
      print(
        'season $season: regular ${reg}ms (max week ${weeks.reduce((a, b) => a > b ? a : b)}ms) '
        'post ${post}ms  offseason ${off}ms $parts  recruiting ${rec}ms  save ${save}ms ${saveLen ~/ 1024}KB  '
        'games ${l.games.length} news ${l.news.length}',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 30)));
}
