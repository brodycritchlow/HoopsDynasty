import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/ui/screens/page_sections.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("records (the original's): school = the user's school, coach = his coach, user = all his coaches", () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = League.create(data, userSchoolId: 4, seed: 3);
    for (var w = 0; w < 10; w++) {
      l.simWeek();
    }
    expect(l.userCoachIds, {l.userCoach.id});
    final g = l.games.firstWhere((g) => g.involves(l.userSchoolId));
    final opp = g.home.id == l.userSchoolId ? g.away.id : g.home.id;
    final meetings = l.games.where((x) => x.involves(l.userSchoolId) && x.involves(opp)).toList();
    final wins = meetings.where((x) => x.wonBy(l.userSchoolId)).length;
    final h = headToHead(l, opp);
    // one coach, one school, one season: all three agree
    expect(h.program, (wins, meetings.length - wins));
    expect(h.coach, h.program);
    expect(h.user, h.program);
    // against his own school nobody has a record
    final own = headToHead(l, l.userSchoolId);
    expect([own.program, own.coach, own.user], everyElement((0, 0)));
    // only the opponent coach's games count against a coach (a coach who never coached them: none)
    expect(headToHead(l, opp, vsCoach: -99).program, (0, 0));
    // a former user coach still counts towards the User Record, not the Coach Record
    l.userCoachIds.add(-5);
    expect(headToHead(l, opp).user, h.user);
  });
}
