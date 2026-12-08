import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/transfers.dart';
import 'package:flutter_test/flutter_test.dart';

/// Transfer calibration: entrants per team (target ~5), where they go, how many return.
void main() {
  test('transfer probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    for (var season = 1; season <= 2; season++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
      l
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel();
      final sw = Stopwatch()..start();
      l.offseasonPlayers(interactive: true);
      final ai = l.portalPlayers.length;
      final asks = l.nilAsks.length;
      l.startRecruiting();
      final entrants = l.recruits.where((r) => r.isTransfer).toList();
      // ignore: avoid_print
      print(
        'season $season: entrants ${entrants.length} (${(entrants.length / l.schools.length).toStringAsFixed(1)}/team; '
        'AI $ai) user listed $asks; top transfer rank ${entrants.map((r) => r.natrank).fold(9999, (a, b) => a < b ? a : b)}; '
        'transfers in top 100: ${entrants.where((r) => r.natrank <= 100).length}; ${sw.elapsedMilliseconds}ms',
      );
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      final signed = entrants.where((r) => r.isCommitted).length;
      final up = entrants
          .where((r) => r.isCommitted && l.schoolById[r.committed]!.prestige > l.schoolById[r.transferFrom]!.prestige)
          .length;
      l.coachRecruitingUpdate();
      final maxSch = l.schools.map((s) => l.scholarshipsUsed(s)).reduce((a, b) => a > b ? a : b);
      // ignore: avoid_print
      print(
        '  signed $signed (moving up $up), returned ${entrants.length - signed}; portal left ${l.portalPlayers.length}; max scholarships $maxSch',
      );
      l.newSeason();
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
