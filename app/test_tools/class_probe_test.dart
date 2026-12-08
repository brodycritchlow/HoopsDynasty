import 'dart:io';

import 'package:campus_dynasty/create/recruit_create.dart';
import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/model/recruit.dart';
import 'package:campus_dynasty/ui/screens/recruit_page.dart' show starThresholds;
import 'package:flutter_test/flutter_test.dart';

int stars(Recruit r) {
  final c = RecruitFactory.recruitComposite(r);
  return starThresholds.where((t) => c >= t).length;
}

void main() {
  test('class probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 7, seed: 77);
    while (l.canSimWeek) {
      l.simWeek();
    }
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    final hs = l.recruits.where((r) => !r.isTransfer).toList();
    final tr = l.recruits.where((r) => r.isTransfer).toList();
    String dist(List<Recruit> list) =>
        [for (var s = 5; s >= 0; s--) '$s★ ${list.where((r) => stars(r) == s).length}'].join(', ');
    // ignore: avoid_print
    print('HS ${hs.length}: ${dist(hs)}\nTR ${tr.length}: ${dist(tr)}');
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l.coachRecruitingUpdate();
    final by = [...l.schools]..sort((a, b) => l.recruitingClassRating(b.id).compareTo(l.recruitingClassRating(a.id)));
    for (final s in by.take(8)) {
      final c = l.committedTo(s.id);
      // ignore: avoid_print
      print(
        '${s.school} p${s.prestige} ${l.recruitingClassRating(s.id).toStringAsFixed(2)}: ${c.length} commits '
        '(${c.where((r) => l.walkOns.contains(r.id)).length} walk-ons, ${c.where((r) => r.isTransfer).length} TR) '
        'stars ${c.map(stars).toList()..sort((a, b) => b - a)}',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
