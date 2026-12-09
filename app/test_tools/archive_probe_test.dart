// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/archive.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Converts a copy of an exported format 1 save to the season archive and times it:
/// flutter test test_tools/archive_probe_test.dart --dart-define=SAVE_BACKUP=`<Documents dir>` [--dart-define=SAVE_SLOT=2]
/// The source folder is only read; everything is written to a temp copy.
void main() {
  const directory = String.fromEnvironment('SAVE_BACKUP');
  const slot = int.fromEnvironment('SAVE_SLOT', defaultValue: 2);
  test(
    'format 1 dynasty -> season archive',
    () async {
      final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
      final tmp = await Directory.systemTemp.createTemp('cd_archive_probe');
      await Directory('${tmp.path}/saves').create();
      for (final name in ['$slot.save.gz', '$slot.meta.json']) {
        await File('$directory/saves/$name').copy('${tmp.path}/saves/$name');
      }
      final store = SaveStore(() async => tmp);
      int mb() => ProcessInfo.currentRss ~/ (1024 * 1024);
      int size(String path) => File(path).lengthSync() ~/ 1024;

      // head-to-head straight from the old file
      final raw = jsonDecode(utf8.decode(gzip.decode(File('${tmp.path}/saves/$slot.save.gz').readAsBytesSync())));
      final me = raw['userSchoolId'] as int;
      final expected = <int, (int, int)>{};
      for (final g in raw['games'] as List) {
        if (g['home'] != me && g['away'] != me) continue;
        final opp = g['home'] == me ? g['away'] as int : g['home'] as int;
        final won = (g['home'] == me) == ((g['hs'] as int) > (g['as'] as int));
        final (w, l) = expected[opp] ?? (0, 0);
        expected[opp] = won ? (w + 1, l) : (w, l + 1);
      }

      final sw = Stopwatch()..start();
      final l = await store.load(data, slot);
      print(
        'load + convert: ${sw.elapsedMilliseconds} ms; season ${l.userSeason} week ${l.userWeek}; '
        '${l.archivedResults.length} seasons sealed, ${l.games.length} games in memory; rss ${mb()} MB',
      );
      final got = <int, (int, int)>{};
      for (final g in l.resultsOf(me)) {
        final (w, lo) = got[g.opponentOf(me)] ?? (0, 0);
        got[g.opponentOf(me)] = g.wonBy(me) ? (w + 1, lo) : (w, lo + 1);
      }
      expect(got, expected);
      print('head-to-head matches the old file (${expected.length} opponents)');

      sw.reset();
      await store.save(l);
      print(
        'first save (writes the archive): ${sw.elapsedMilliseconds} ms; main ${size('${tmp.path}/saves/$slot.save.gz')} KB',
      );
      for (var i = 0; i < 2; i++) {
        sw.reset();
        await store.save(l);
        print('save: ${sw.elapsedMilliseconds} ms');
      }
      final archive = Directory('${tmp.path}/saves/$slot.archive').listSync().whereType<File>();
      print('archive: ${archive.length} files, ${archive.fold<int>(0, (a, f) => a + f.lengthSync()) ~/ 1024} KB');

      sw.reset();
      final back = await store.load(data, slot);
      print('reload: ${sw.elapsedMilliseconds} ms; rss ${mb()} MB');

      // an old box score of the user's, and a whole new season on top
      final old = back.resultsOf(me).first;
      sw.reset();
      final g = await back.loadGame(old);
      print('box score from ${old.season + 2018}: ${g != null} in ${sw.elapsedMilliseconds} ms');
      expect(g, isNotNull);
      if (back.userWeek >= 49) back.newSeason();
      while (back.canSimWeek) {
        back.simWeek();
      }
      back
        ..offseasonRecords()
        ..offseasonCoaches()
        ..finishCarousel()
        ..offseasonPlayers();
      while (back.inRecruiting) {
        back.advanceRecruitingWeek();
      }
      back
        ..coachRecruitingUpdate()
        ..newSeason();
      sw.reset();
      await store.save(back);
      print(
        'after another season: save ${sw.elapsedMilliseconds} ms, main ${size('${tmp.path}/saves/$slot.save.gz')} KB, '
        '${back.archivedResults.length} seasons sealed; rss ${mb()} MB',
      );
      await tmp.delete(recursive: true);
    },
    skip: directory.isEmpty ? 'Pass --dart-define=SAVE_BACKUP=<exported Documents directory>' : false,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
