// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Read-only: loads an exported save and times a recruiting week against a save (to a temp folder).
void main() {
  const directory = String.fromEnvironment('SAVE_BACKUP');
  const slot = int.fromEnvironment('SAVE_SLOT', defaultValue: 2);
  test('recruiting week vs save timing', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = await SaveStore(() async => Directory(directory)).load(data, slot);
    print('season ${l.userSeason} week ${l.userWeek} inRecruiting ${l.inRecruiting} games ${l.games.length}');
    final out = await Directory.systemTemp.createTemp('probe');
    final store = SaveStore(() async => out);
    final sw = Stopwatch()..start();
    if (l.inRecruiting) {
      l.advanceRecruitingWeek();
      print('advanceRecruitingWeek ${sw.elapsedMilliseconds}ms');
    }
    for (var i = 0; i < 2; i++) {
      sw.reset();
      final parts = leagueSaveParts(l);
      final p = sw.elapsedMilliseconds;
      await store.save(l);
      print('save ${sw.elapsedMilliseconds}ms (parts ${p}ms)');
    }
    await out.delete(recursive: true);
  }, skip: directory.isEmpty);
}
