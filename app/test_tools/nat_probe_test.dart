// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('probe', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 0, seed: 8);
    while (l.userWeek <= 34) {
      l.simWeek();
    }
    final r1 = l.nationalTournament.first;
    for (var i = 0; i < 32; i++) {
      final m = r1[i];
      print(
        '${League.nationalGameTitle(1, i).padRight(16)} [${m.home.seed}] ${m.home.school} #${m.home.nationalRanking} vs [${m.away.seed}] ${m.away.school} #${m.away.nationalRanking}${l.conferences.any((c) => l.conferenceChampion(c.name) == m.away) ? ' (auto bid)' : ''}',
      );
    }
    l.simNationalTournamentToEnd();
    for (var r = 1; r < 6; r++) {
      print(
        'round ${r + 1}: ${[for (var i = 0; i < l.nationalTournament[r].length; i++) '${League.nationalGameTitle(r + 1, i)}: ${l.nationalTournament[r][i].home.seed}v${l.nationalTournament[r][i].away.seed}'].join(' | ')}',
      );
    }
    final c = l.nationalChampion!;
    print('champion ${c.school} (${c.seed} seed) now #${c.nationalRanking}, week ${l.userWeek}');
    print(l.news.where((n) => n.week >= 34 && !n.story.contains(',')).map((n) => '[${n.week}] ${n.story}').join('\n'));
  });
}
