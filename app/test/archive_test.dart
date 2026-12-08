import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/archive.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// The season archive (league/archive.dart): a finished season leaves memory and the main save, and
/// everything that reads it still works.
void main() {
  late GameData data;
  late Directory tmp;
  late SaveStore store;

  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cd_archive');
    store = SaveStore(() async => tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void playSeason(League l) {
    while (l.canSimWeek) {
      l.simWeek();
    }
  }

  void offseason(League l) {
    l
      ..offseasonRecords()
      ..offseasonCoaches()
      ..finishCarousel()
      ..offseasonPlayers();
    while (l.inRecruiting) {
      l.advanceRecruitingWeek();
    }
    l
      ..coachRecruitingUpdate()
      ..newSeason();
  }

  Map<int, (int, int)> recordsOf(League l, int school) {
    final out = <int, (int, int)>{};
    for (final g in l.resultsOf(school)) {
      final (w, lo) = out[g.opponentOf(school)] ?? (0, 0);
      out[g.opponentOf(school)] = g.wonBy(school) ? (w + 1, lo) : (w, lo + 1);
    }
    return out;
  }

  test('a finished season is sealed: games leave memory, results and box scores stay reachable', () async {
    final l = League.create(data, userSchoolId: 7, seed: 31);
    playSeason(l);
    final me = l.userSchoolId;
    final before = recordsOf(l, me);
    final count = l.games.length;
    final myGame = l.games.lastWhere((g) => g.involves(me));
    final myLines = {for (final e in myGame.result.playerBox.entries) e.key: Map.of(e.value)};

    offseason(l);
    expect(l.userSeason, 2);
    expect(l.games, isEmpty, reason: 'season 1 left memory');
    expect(l.archivedResults[1]!.length, count);
    expect(l.pendingArchives.map((a) => a.season), [1]);
    expect(l.formerPlayers, isEmpty, reason: 'the departed went into the archive');
    final ids = [
      for (final r in l.rosters.values)
        for (final p in r) p.id,
    ];
    expect(ids.toSet().length, ids.length, reason: 'player ids are never reused');
    expect(recordsOf(l, me), before);
    expect(l.news.every((n) => n.season == 2), isTrue);
    expect(l.notifications.every((i) => i >= 0 && i < l.news.length), isTrue);

    // a box score of the sealed season, from memory before it is written
    final record = l.meetings(myGame.home.id, myGame.away.id).firstWhere((r) => r.sameGame(myGame));
    final back = (await l.loadGame(record))!;
    expect(back.result.homeScore, myGame.result.homeScore);
    for (final e in myLines.entries) {
      if (e.value.values.every((v) => v == 0)) continue;
      // saves keep minutes to two decimals
      for (final k in e.value.keys) {
        expect(back.result.playerBox[e.key]![k], closeTo(e.value[k]!, 0.01));
      }
    }

    // an archived award winner opens with his history
    final ref = l.playerRefs.values.first;
    final p = (await l.loadPlayer(ref.id))!;
    expect(p.name, ref.name);
    expect(l.historyRows(ref.id), isNotEmpty);

    // the save writes the season once; loading reads its results and box scores from disk
    await store.save(l);
    expect(l.pendingArchives, isEmpty);
    expect(File('${tmp.path}/saves/${l.saveId}.archive/season-1.json.gz').existsSync(), isTrue);
    final loaded = await store.load(data, l.saveId!);
    expect(loaded.archivedResults[1]!.data, l.archivedResults[1]!.data);
    expect(recordsOf(loaded, me), before);
    expect(loaded.careerRecordTally, l.careerRecordTally);
    final fromDisk = (await loaded.loadGame(record))!;
    expect(fromDisk.result.awayScore, myGame.result.awayScore);
    expect((await loaded.loadPlayer(ref.id))!.name, ref.name);
    expect(loaded.playerCard(ref.id)!.name, ref.name);

    // the next season adds to the same records, and the save holds only its own games
    playSeason(loaded);
    offseason(loaded);
    expect(loaded.archivedResults.keys.toSet(), {1, 2});
    expect(loaded.games, isEmpty);
    await store.save(loaded);
    final again = await store.load(data, loaded.saveId!);
    expect(recordsOf(again, me).values.fold<int>(0, (a, r) => a + r.$1 + r.$2), greaterThan(count ~/ 100));
    expect(jsonEncode(leagueToSave(again)), jsonEncode(leagueToSave(loaded)));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a format 1 save (every season in the file) is sealed when loaded', () async {
    final l = League.create(data, userSchoolId: 5, seed: 8);
    playSeason(l);
    offseason(l);
    for (var i = 0; i < 4; i++) {
      l.simWeek();
    }
    // rebuild what format 1 wrote: the sealed season's games, departed players and history back in the file
    final sealed = l.pendingArchives.single.json;
    final v1 = jsonDecode(jsonEncode(leagueToSave(l))) as Map<String, dynamic>;
    v1
      ..['version'] = 1
      ..remove('archivedSeasons')
      ..remove('playerRefs')
      ..remove('careerRecords')
      ..remove('careerRecordGames');
    final currentGames = v1['games'] as List;
    for (final n in v1['news'] as List) {
      final m = n as Map<String, dynamic>;
      if ((m['game'] as int) >= 0) m['game'] = (m['game'] as int) + (sealed['games'] as List).length;
    }
    v1['games'] = [...sealed['games'] as List, ...currentGames];
    v1['formerPlayers'] = [...v1['formerPlayers'] as List, ...sealed['players'] as List];
    v1['playerHistory'] = [...v1['playerHistory'] as List, ...sealed['playerHistory'] as List];

    final back = leagueFromSave(data, v1);
    expect(back.migratedSave, isTrue);
    expect(back.archivedResults.keys, [1]);
    expect(back.archivedResults[1]!.length, l.archivedResults[1]!.length);
    expect(back.games.length, currentGames.length);
    expect(back.games.every((g) => g.season == 2), isTrue);
    // format 1 rebuilt the career tally from the file on every load (it kept no old player lines for
    // other schools' games); from now on the tally is saved as counted
    expect(back.careerRecordTally, isNotEmpty);
    expect(back.careerRecordLength, back.games.length);
    // its first save keeps the old file and writes the archive
    back.saveId = 1;
    final dir = Directory('${tmp.path}/saves')..createSync(recursive: true);
    File('${dir.path}/1.save.gz').writeAsBytesSync(gzip.encode(utf8.encode(jsonEncode(v1))));
    await store.save(back);
    expect(File('${dir.path}/1.v1-backup.save.gz').existsSync(), isTrue);
    expect(File('${dir.path}/1.archive/results-1.bin').existsSync(), isTrue);
    final reloaded = await store.load(data, 1);
    expect(reloaded.migratedSave, isFalse);
    expect(reloaded.archivedResults[1]!.data, back.archivedResults[1]!.data);
    await store.delete(1);
    expect(Directory('${dir.path}/1.archive').existsSync(), isFalse);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
