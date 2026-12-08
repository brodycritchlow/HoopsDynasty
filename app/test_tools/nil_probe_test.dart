import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/nil.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Prints NIL funds, buy games and where the top recruits go by prestige band (balance probe).
void main() {
  test('nil probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    for (var season = 1; season <= 3; season++) {
      // ignore: avoid_print
      print('season $season buy games: ${l.buyGames.length}');
      while (l.canSimWeek) {
        l.simWeek();
      }
      l
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel()
        ..offseasonPlayers();
      final byPrestige = [...l.schools]..sort((a, b) => b.prestige.compareTo(a.prestige));
      for (final s in [
        byPrestige[0],
        byPrestige[20],
        byPrestige[60],
        byPrestige[128],
        byPrestige[200],
        byPrestige.last,
      ]) {
        final i = l.nilIncome(s);
        // ignore: avoid_print
        print(
          '  p${s.prestige} ${s.school}: fund ${nilMoney(l.nilFund[s.id]!)} '
          '(base ${nilMoney(i.base)} gate ${nilMoney(i.gate)} buy ${nilMoney(i.buyGames)})',
        );
      }
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      l.coachRecruitingUpdate();
      final bands = <String, List<int>>{};
      var won = 0, contested = 0;
      final top25 = <String, int>{};
      for (final r in l.recruits.where((r) => r.natrank <= 100 && r.isCommitted)) {
        final offers = l.targetsOf(r).where((t) => t.nil > 0).toList()..sort((a, b) => b.nil.compareTo(a.nil));
        if (offers.length > 1) {
          contested++;
          if (offers.first.school == r.committed) won++;
        }
        final pp = l.schoolById[r.committed]!.prestige;
        if (r.natrank <= 25) {
          final b = pp >= 80
              ? '80+'
              : pp >= 65
              ? '65-79'
              : '<65';
          top25[b] = (top25[b] ?? 0) + 1;
        }
        final p = l.schoolById[r.committed]!.prestige;
        final band = p >= 80
            ? '80+'
            : p >= 65
            ? '65-79'
            : p >= 50
            ? '50-64'
            : '<50';
        bands.putIfAbsent(band, () => []).add(r.natrank);
      }
      final schoolsIn = <String, int>{};
      for (final s in l.schools) {
        final p = s.prestige;
        final band = p >= 80
            ? '80+'
            : p >= 65
            ? '65-79'
            : p >= 50
            ? '50-64'
            : '<50';
        schoolsIn[band] = (schoolsIn[band] ?? 0) + 1;
      }
      for (final e in bands.entries) {
        // ignore: avoid_print
        print('  top-100 to ${e.key} (${schoolsIn[e.key]} schools): ${e.value.length}');
      }
      // ignore: avoid_print
      print('  top-25 $top25; top offer won $won of $contested');
      // ignore: avoid_print
      print('  deals ${l.nilDeals.length}, total ${nilMoney(l.nilDeals.values.fold(0, (a, b) => a + b))}');
      l.newSeason();
    }
  }, timeout: const Timeout(Duration(minutes: 30)));
}
