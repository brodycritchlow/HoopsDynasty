// Dumps fact sheets for a few real simulated games (used to check AI recap prompts).
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/news/game_facts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dump facts', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final league = League.create(data, userSchoolId: 1, seed: 21);
    for (var w = 0; w < 12; w++) {
      league.simWeek();
    }
    final out = Directory(const String.fromEnvironment('OUT'))..createSync(recursive: true);
    var i = 0;
    for (final n in league.news.reversed.take(8)) {
      final f = GameFacts.build(league, n.game!);
      File('${out.path}/facts_$i.txt').writeAsStringSync(f.toPrompt());
      i++;
    }
  });
}
