import 'league.dart';
import 'transfers.dart';

/// Consistency checks on a league (not in the original), run after every change in the app so a bug
/// shows up in the log at the step that caused it instead of seasons later. Cheap: one pass over the
/// rosters. Returns the issues found (empty when all is well).
extension LeagueSanity on League {
  List<String> sanityIssues() {
    final issues = <String>[];
    if (userWeek < 0 || userWeek > 49) issues.add('user week $userWeek out of range');
    if (!schoolById.containsKey(userSchoolId)) issues.add('user school $userSchoolId missing');
    final coach = userCoach;
    if (coach.schoolid >= 0 && coach.schoolid != userSchoolId) {
      issues.add('user coach is at school ${coach.schoolid}, user school is $userSchoolId');
    }
    if (offseasonStep == 'retention' && userWeek != coachProgressWeek + 2) {
      issues.add('in retention at week $userWeek (expected ${coachProgressWeek + 2})');
    }
    final seen = <int, int>{};
    for (final s in schools) {
      final roster = rosters[s.id];
      if (roster == null) {
        issues.add('${s.school} has no roster');
        continue;
      }
      var scholarships = 0;
      for (final p in roster) {
        final other = seen[p.id];
        if (other != null) {
          issues.add('player ${p.id} (${p.name}) on two rosters: ${schoolById[other]?.school} and ${s.school}');
        }
        seen[p.id] = s.id;
        if (p.schoolid != s.id) issues.add('${p.name} on the ${s.school} roster but has school ${p.schoolid}');
        if (portalPlayers.containsKey(p.id)) issues.add('${p.name} on the ${s.school} roster and in the portal');
        if (p.onScholarship == 1) scholarships++;
      }
      if (scholarships > 13) issues.add('${s.school} has $scholarships scholarship players (max 13)');
    }
    for (final r in recruits) {
      if (r.isTransfer && !r.isCommitted && !portalPlayers.containsKey(r.transferPlayer)) {
        issues.add('transfer recruit ${r.name} has no portal player');
      }
    }
    for (final id in userTransfersOut) {
      if (userWeek <= coachProgressWeek + 2 || userWeek > 48) continue; // a new season may archive them
      if (playerById(id) == null && !formerPlayers.containsKey(id)) issues.add('transferred-out player $id is gone');
    }
    for (final i in notifications) {
      if (i < 0 || i >= news.length) issues.add('notification $i points past the news (${news.length})');
    }
    return issues;
  }
}
