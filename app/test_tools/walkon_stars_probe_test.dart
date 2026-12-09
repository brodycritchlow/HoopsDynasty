// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/create/recruit_create.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Star ratings of signing-day walk-ons (pulled from the leftover pool vs. generated), by school prestige.
///   flutter test test_tools/walkon_stars_probe_test.dart [--dart-define=YEARS=8]
void main() {
  test('walk-on stars', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    const years = int.fromEnvironment('YEARS', defaultValue: 8);
    final l = League.create(data, userSchoolId: 40, seed: 77);
    final byStars = <int, int>{};
    final byBand = <String, Map<int, int>>{};
    var pooled = 0, generated = 0, classes = 0;
    final classStars = <int, int>{};
    for (var year = 1; year <= years; year++) {
      while (l.canSimWeek) {
        l.simWeek();
      }
      l.offseasonRecords();
      l.offseasonCoaches();
      l
        ..finishCarousel()
        ..offseasonPlayers();
      while (l.inRecruiting) {
        l.advanceRecruitingWeek();
      }
      final classSize = l.recruits.where((r) => !r.isTransfer).length;
      for (final r in l.recruits.where((r) => !r.isTransfer)) {
        classStars.update(RecruitFactory.recruitStars(r), (v) => v + 1, ifAbsent: () => 1);
      }
      classes += classSize;
      l.coachRecruitingUpdate();
      for (final r in l.recruits.where((r) => l.walkOns.contains(r.id))) {
        final st = RecruitFactory.recruitStars(r);
        final p = l.schoolById[r.committed]!.prestige;
        final band = p < 30 ? '<30' : (p < 50 ? '30-49' : (p < 70 ? '50-69' : '70+'));
        byStars.update(st, (v) => v + 1, ifAbsent: () => 1);
        byBand.putIfAbsent(band, () => {}).update(st, (v) => v + 1, ifAbsent: () => 1);
        if (r.natrank <= classSize) {
          pooled++;
        } else {
          generated++;
        }
      }
      l.newSeason();
    }
    final total = byStars.values.fold(0, (a, b) => a + b);
    String pct(int n, int of) => '${(100 * n / of).toStringAsFixed(1)}%';
    print('$years signing days, $total walk-ons ($pooled from the class, $generated generated)');
    print('class stars: ${[for (var s = 5; s >= 0; s--) '$s★ ${classStars[s] ?? 0}'].join(', ')} of $classes');
    for (var s = 5; s >= 0; s--) {
      print('$s★: ${byStars[s] ?? 0} (${pct(byStars[s] ?? 0, total)})');
    }
    for (final band in ['<30', '30-49', '50-69', '70+']) {
      final m = byBand[band] ?? {};
      final n = m.values.fold(0, (a, b) => a + b);
      if (n == 0) continue;
      print('prestige $band: $n walk-ons, ${[for (var s = 5; s >= 0; s--) '$s★ ${pct(m[s] ?? 0, n)}'].join(', ')}');
    }
  }, timeout: Timeout.none);
}
