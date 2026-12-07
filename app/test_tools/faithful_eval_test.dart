// ignore_for_file: avoid_print
// Scores real on-device model outputs (from the Swift probe) with GameFacts.isFaithful.
import 'dart:convert';
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/news/game_facts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('eval', () async {
    final dir = const String.fromEnvironment('OUT');
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final league = League.create(data, userSchoolId: 1, seed: 21);
    for (var w = 0; w < 12; w++) {
      league.simWeek();
    }
    final facts = [for (final n in league.news.reversed.take(8)) GameFacts.build(league, n.game!)];
    var ok = 0, total = 0;
    var secs = 0.0;
    for (final line in File('$dir/outputs.jsonl').readAsLinesSync()) {
      final o = jsonDecode(line) as Map<String, dynamic>;
      final i = int.parse(RegExp(r'\d+').firstMatch(o['file'] as String)!.group(0)!);
      final f = facts[i];
      final pass = f.isFaithful('${o['headline']}. ${o['lede']}');
      total++;
      if (pass) ok++;
      secs += o['secs'] as num;
      print('${pass ? 'PASS' : 'FAIL'} [${f.winner.school} over ${f.loser.school}] ${o['headline']} | ${o['lede']}');
    }
    print('accepted $ok/$total, avg ${(secs / total).toStringAsFixed(1)}s');
  });
}
