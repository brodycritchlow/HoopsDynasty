// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/news/tournament_facts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 0, seed: 8);
    while (l.canSimWeek) {
      l.simWeek();
    }
    for (final f in [TournamentFacts.build(l)!, TournamentFacts.build(l, conference: l.userSchool.conference)!]) {
      print('===== PROMPT\n${f.toPrompt()}\n===== STATS\n${f.statLine()}\n===== TEMPLATE');
      final t = f.templateStory();
      print('${t.headline}\n${t.lede}');
      print('template passes validator (expected false: it has numbers): ${f.isFaithful('${t.headline}. ${t.lede}')}');
    }
  });
}
