// Calibration against results recorded from the original app (test/calibration/original_games.json).
//
// The original and the port use different random number streams, so single games can't match; the
// test checks distributions instead:
//  * mean total points and mean margin of the original games vs. a full simulated season
//    (difference must be within 2.5 standard errors of the original sample),
//  * each recorded starting five's combined line must fall inside the 0.1-99.9th percentile range of
//    starting fives in the simulated season (fail), and is reported as a warning outside 1st-99th.
//    With only a few recorded games a single 1%-tail value is expected now and then; repeated warnings
//    on the same stat across games point at a real difference.
// A report is printed so drift is visible even when the test passes.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/engine/game_engine.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

double meanOf(List<num> xs) => xs.fold<double>(0, (a, b) => a + b) / xs.length;
double sdOf(List<num> xs) {
  final m = meanOf(xs);
  return math.sqrt(xs.fold<double>(0, (a, b) => a + (b - m) * (b - m)) / (xs.length - 1));
}

double pct(List<num> sorted, double p) => sorted[((sorted.length - 1) * p).round()].toDouble();

void main() {
  late Map<String, dynamic> original;
  late List<GameResult> sim;

  setUpAll(() async {
    original = jsonDecode(File('test/calibration/original_games.json').readAsStringSync()) as Map<String, dynamic>;
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final league = League.create(data, userSchoolId: 0, seed: 2026);
    sim = [];
    while (!league.regularSeasonOver) {
      sim.addAll(league.simWeek());
    }
  });

  test('final scores match the original (mean total and margin)', () {
    final scores = (original['scores'] as List).cast<Map<String, dynamic>>();
    final oTotal = [for (final s in scores) (s['w'] as int) + (s['l'] as int)];
    final oMargin = [for (final s in scores) (s['w'] as int) - (s['l'] as int)];
    final sTotal = [for (final r in sim) r.homeScore + r.awayScore];
    final sMargin = [for (final r in sim) (r.homeScore - r.awayScore).abs()];

    final n = scores.length;
    final seTotal = sdOf(sTotal) / math.sqrt(n);
    final seMargin = sdOf(sMargin) / math.sqrt(n);
    print('\n=== Calibration vs original app ($n recorded games, ${sim.length} simulated)');
    print(
      'total points : original ${meanOf(oTotal).toStringAsFixed(1)}   port ${meanOf(sTotal).toStringAsFixed(1)}'
      '   (z = ${((meanOf(oTotal) - meanOf(sTotal)) / seTotal).toStringAsFixed(2)})',
    );
    print(
      'margin       : original ${meanOf(oMargin).toStringAsFixed(1)}   port ${meanOf(sMargin).toStringAsFixed(1)}'
      '   (z = ${((meanOf(oMargin) - meanOf(sMargin)) / seMargin).toStringAsFixed(2)})',
    );
    print(
      'winner pts   : original ${meanOf([for (final s in scores) s['w'] as int]).toStringAsFixed(1)}'
      '   port ${meanOf([for (final r in sim) math.max(r.homeScore, r.awayScore)]).toStringAsFixed(1)}',
    );
    print(
      'loser pts    : original ${meanOf([for (final s in scores) s['l'] as int]).toStringAsFixed(1)}'
      '   port ${meanOf([for (final r in sim) math.min(r.homeScore, r.awayScore)]).toStringAsFixed(1)}',
    );

    expect((meanOf(oTotal) - meanOf(sTotal)).abs(), lessThan(2.5 * seTotal));
    expect((meanOf(oMargin) - meanOf(sMargin)).abs(), lessThan(2.5 * seMargin));
  });

  test('starting-five lines fall inside the simulated range', () {
    const keys = ['p', 'a', 'r', 's', 'b', 'to', 'f', 'fga', 'tpa', 'fta'];
    const boxKey = {
      'p': 'points',
      'a': 'assists',
      'r': 'rebounds',
      's': 'steals',
      'b': 'blocks',
      'to': 'turnovers',
      'f': 'fouls',
      'fga': 'fga',
      'tpa': 'tpa',
      'fta': 'fta',
    };
    // simulated starting fives (lineup == 1)
    final simFives = <String, List<num>>{for (final k in keys) k: []};
    for (final r in sim) {
      for (final roster in [r.homeRoster, r.awayRoster]) {
        for (final k in keys) {
          simFives[k]!.add(
            roster.where((p) => p.lineup == 1).fold<num>(0, (a, p) => a + r.playerBox[p.id]![boxKey[k]]!),
          );
        }
      }
    }
    for (final k in keys) {
      simFives[k]!.sort();
    }

    final fives = (original['starters'] as List).cast<Map<String, dynamic>>();
    print('\nstarting five      ${keys.map((k) => k.toUpperCase().padLeft(5)).join()}');
    print('port p1..p99 lo    ${keys.map((k) => pct(simFives[k]!, 0.01).toStringAsFixed(0).padLeft(5)).join()}');
    print('port median        ${keys.map((k) => pct(simFives[k]!, 0.5).toStringAsFixed(0).padLeft(5)).join()}');
    print('port p1..p99 hi    ${keys.map((k) => pct(simFives[k]!, 0.99).toStringAsFixed(0).padLeft(5)).join()}');
    final outside = <String>[];
    final warnings = <String>[];
    for (final f in fives) {
      final players = (f['players'] as List).cast<Map<String, dynamic>>();
      final line = {for (final k in keys) k: players.fold<num>(0, (a, p) => a + (p[k] as num))};
      print('${(f['source'] as String).padRight(19)}${keys.map((k) => '${line[k]}'.padLeft(5)).join()}');
      for (final k in keys) {
        final v = line[k]!;
        if (v < pct(simFives[k]!, 0.001) || v > pct(simFives[k]!, 0.999)) {
          outside.add('${f['source']} $k=$v');
        } else if (v < pct(simFives[k]!, 0.01) || v > pct(simFives[k]!, 0.99)) {
          final tail =
              simFives[k]!.where((x) => v > pct(simFives[k]!, 0.5) ? x >= v : x <= v).length / simFives[k]!.length;
          warnings.add('${f['source']} $k=$v (${(tail * 100).toStringAsFixed(2)}% of simulated games)');
        }
      }
    }
    if (warnings.isNotEmpty) print('WARN (1% tail): $warnings');
    if (outside.isNotEmpty) print('FAIL (0.1% tail): $outside');
    expect(outside, isEmpty);
  });
}
