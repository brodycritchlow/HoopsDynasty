// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 0, seed: 8);
    while (l.canSimWeek) {
      l.simWeek();
    }
    final conf = l.userSchool.conference;
    final rounds = l.conferenceTournament[conf]!;
    for (var r = 0; r < rounds.length; r++) {
      print(
        'round ${r + 1}: ${rounds[r].map((m) {
          final g = l.playedGame(m.home.id, 31 + r)!;
          return '${m.home.conferenceRanking}v${m.away.conferenceRanking}->${g.result.winner.conferenceRanking}';
        }).join('  ')}',
      );
    }
    print(
      'champions: ${l.conferences.map((c) => '${c.name}: #${l.conferenceChampion(c.name)!.conferenceRanking}').join(', ')}',
    );
    print(l.news.where((n) => n.week >= 30).map((n) => '[${n.week}] ${n.story}').join('\n'));
    print(
      'user ${l.userSchool.school} record ${l.userSchool.record}, week ${l.userWeek}, eliminated ${l.userEliminated}',
    );
  });
}
