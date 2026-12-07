// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('save timing', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final tmp = Directory.systemTemp.createTempSync('cd');
    final store = SaveStore(() async => tmp);
    final l = League.create(data, userSchoolId: 7, seed: 1);
    while (!l.regularSeasonOver) {
      l.simWeek();
    }
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      var maxGap = 0, last = 0;
      final ticker = Stream.periodic(const Duration(milliseconds: 1)).listen((_) {
        final t = sw.elapsedMilliseconds;
        if (t - last > maxGap) maxGap = t - last;
        last = t;
      });
      await store.save(l);
      await ticker.cancel();
      print('save ${sw.elapsedMilliseconds} ms total, longest main-thread block $maxGap ms');
    }
    final sw = Stopwatch()..start();
    await store.load(data, l.saveId!);
    print('load ${sw.elapsedMilliseconds} ms, file ${File('${tmp.path}/saves/1.save.gz').lengthSync() ~/ 1024} KB');
    tmp.deleteSync(recursive: true);
  });
}
