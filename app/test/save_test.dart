import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/carousel.dart';
import 'package:campus_dynasty/league/offseason.dart';
import 'package:campus_dynasty/league/recruiting.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/save_codec.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:campus_dynasty/news/news_ai.dart';
import 'package:campus_dynasty/engine/game_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GameData data;
  late Directory tmp;
  late SaveStore store;

  setUpAll(() async {
    data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
  });
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('cd_saves');
    store = SaveStore(() async => tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  League played(int weeks) {
    final l = League.create(
      data,
      userSchoolId: 7,
      seed: 99,
      coach: UserCoachSetup(firstname: 'Test', lastname: 'Coach', appearance: '1_1_1_0'),
    );
    for (var i = 0; i < weeks; i++) {
      l.simWeek(liveUserGame: true);
    }
    return l;
  }

  test('save -> load reproduces the league exactly', () async {
    final l = played(6);
    final userStory = l.news.firstWhere((n) => n.game != null, orElse: () => l.news.first);
    userStory.recap = const Recap('Headline', 'Lede text.', 'stats line', RecapSource.ai);

    await store.save(l);
    final back = await store.load(data, l.saveId!);

    // the restored league re-encodes to the identical JSON: every field survived
    final a = jsonEncode(leagueToSave(back)), b = jsonEncode(leagueToSave(l));
    if (a != b) {
      var i = 0;
      while (i < a.length && i < b.length && a[i] == b[i]) {
        i++;
      }
      fail(
        're-encoded save differs at $i: ...${b.substring(i - 120 < 0 ? 0 : i - 120, i + 40)} vs ...${a.substring(i, i + 40)}',
      );
    }
    expect(back.userSchool.school, l.userSchool.school);
    expect(back.userCoach.name, 'Test Coach');
    expect(back.userWeek, 7);
    expect(back.games.length, l.games.length);
    // user's games keep play-by-play, others keep box scores only
    final mine = back.games.where((g) => g.involves(back.userSchoolId));
    expect(mine.every((g) => g.result.feed.isNotEmpty), isTrue);
    // object identity is rebuilt: archived rosters point at the live roster players
    final g = mine.first;
    expect(
      identical(
        g.result.homeRoster.first,
        back.rosters[g.home.id]!.firstWhere((p) => p.id == g.result.homeRoster.first.id),
      ),
      isTrue,
    );
    expect(identical(g.home, back.schoolById[g.home.id]), isTrue);
    final story = back.news[l.news.indexOf(userStory)];
    expect((story.recap as Recap?)?.headline, 'Headline');
  });

  test('a loaded league keeps simulating to the end of the season', () async {
    final l = played(3);
    await store.save(l);
    final back = await store.load(data, l.saveId!);
    while (!back.regularSeasonOver) {
      back.simWeek();
    }
    final s = back.userSchool;
    expect(s.ssnw + s.ssnl, back.games.where((g) => g.involves(s.id)).length);
  });

  test('slots: list newest first, ids increase, delete removes', () async {
    final a = played(1), b = played(2);
    final ma = await store.save(a);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final mb = await store.save(b);
    expect(ma.id, 1);
    expect(mb.id, 2);
    expect((await store.list()).map((m) => m.id), [2, 1]);
    expect((await store.list()).first.week, 3);

    // saving again keeps the slot and moves it to the top
    a.simWeek();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await store.save(a);
    final rows = await store.list();
    expect(rows.map((m) => m.id), [1, 2]);
    expect(rows.first.week, 3);
    expect(rows.first.progw + rows.first.progl, 2);

    await store.delete(1);
    expect((await store.list()).map((m) => m.id), [2]);
    // a new save never reuses a live id
    expect((await store.save(played(1))).id, 3);
  });

  test('a half-written save does not break the list', () async {
    await store.save(played(1));
    File('${tmp.path}/saves/9.meta.json').writeAsStringSync('{"id": 9, "trunc');
    File('${tmp.path}/saves/8.meta.json')
        .writeAsStringSync(jsonEncode((await store.list()).first.toJson()..['id'] = 8));
    // 9 is corrupt, 8 has no data file: only slot 1 is listed
    expect((await store.list()).map((m) => m.id), [1]);
  });

  test('season save size', () async {
    final l = played(0);
    while (!l.regularSeasonOver) {
      l.simWeek();
    }
    await store.save(l);
    final size = File('${tmp.path}/saves/${l.saveId}.save.gz').lengthSync();
    // ignore: avoid_print
    print('full regular season save: ${(size / 1024).round()} KB');
    expect(size, lessThan(3 * 1024 * 1024));
  });

  test('the cached, spliced save is exactly leagueToSave, through a season change', () {
    final l = played(10);
    void same() {
      final parts = leagueSaveParts(l);
      final spliced = jsonDecode(spliceSave(jsonEncode(parts.rest), parts.games, parts.formerPlayers));
      expect(spliced, jsonDecode(jsonEncode(leagueToSave(l))));
    }

    same();
    for (var i = 0; i < 25; i++) {
      l.simWeek(); // the earlier games now come from the cache
    }
    same();
    while (l.canSimWeek) {
      l.simWeek();
    }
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
    same(); // last season's games are now archived (other schools' player lines dropped)
    l.simWeek();
    same();
  });

  test('trimming games in memory changes nothing a save keeps (and frees the rest)', () {
    final l = League.create(data, userSchoolId: 3, seed: 12);
    while (l.canSimWeek) {
      l.simWeek();
    }
    final me = l.userSchoolId;
    // other schools' play-by-play is gone once played; the user's stays
    expect(l.games.where((g) => !g.involves(me)).every((g) => g.result.feed.isEmpty), isTrue);
    expect(l.games.where((g) => g.involves(me)).every((g) => g.result.feed.isNotEmpty), isTrue);
    final before = jsonEncode(leagueToSave(l));
    // next season: last season's other games lose their player lines in memory, as in the save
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
    final saved = jsonEncode(leagueToSave(l));
    l.simWeek();
    final old = l.games.where((g) => g.season == 1 && !g.involves(me));
    expect(old.every((g) => g.result.playerBox.values.every((b) => identical(b, zeroBox))), isTrue);
    // a save of the trimmed league holds exactly the old games it held before the trim
    final after = leagueToSave(l)['games'] as List;
    final was = (jsonDecode(saved) as Map<String, dynamic>)['games'] as List;
    expect(jsonEncode(after.take(was.length).toList()), jsonEncode(was));
    expect(before.isNotEmpty, isTrue);
  });
}
