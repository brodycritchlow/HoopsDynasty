import '../model/school.dart';

/// A program's place in college basketball, for its non-conference schedule (not in the original).
enum ProgramType {
  blueBlood('Blue blood'),
  elitePower('Elite power conference'),
  power('Power conference'),
  eliteMid('Elite mid-major'),
  mid('Mid-major'),
  low('Low-major');

  const ProgramType(this.label);
  final String label;

  /// A typical 14-game non-conference schedule: home, away, neutral (the mid-season tournament's three
  /// games are neutral). Blue bloods buy home games and play showcases; low-majors take road guarantees.
  ({int home, int away, int neutral}) get targets => switch (this) {
    blueBlood => (home: 8, away: 1, neutral: 5),
    elitePower => (home: 8, away: 2, neutral: 4),
    power => (home: 9, away: 2, neutral: 3),
    eliteMid => (home: 6, away: 4, neutral: 4),
    mid => (home: 5, away: 6, neutral: 3),
    low => (home: 4, away: 8, neutral: 2),
  };

  /// The share of its home-or-away non-conference games a school hosts.
  double get homeShare => targets.home / (targets.home + targets.away);
}

/// Sorts schools into [ProgramType]s: the six strongest conferences are the power conferences (their top
/// 2% of programs nationally the blue bloods, prestige 75+ elite); other conferences of prestige 45+ are
/// mid-majors (prestige 62+ elite); the rest low-majors. Conference prestige from [conferencePrestige],
/// else the members' average.
class ProgramTypes {
  ProgramTypes(List<School> schools, {Map<String, int>? conferencePrestige}) {
    final members = <String, List<School>>{};
    for (final s in schools) {
      members.putIfAbsent(s.conference, () => []).add(s);
    }
    final prestige = {
      for (final e in members.entries)
        e.key: conferencePrestige?[e.key] ?? (e.value.fold<int>(0, (a, s) => a + s.prestige) / e.value.length).round(),
    };
    final order = prestige.keys.toList()..sort((a, b) => prestige[b]!.compareTo(prestige[a]!));
    _power = order.take(powerConferences).toSet();
    _mid = {
      for (final c in order.skip(powerConferences))
        if (prestige[c]! >= midMajorPrestige) c,
    };
    final all = schools.map((s) => s.prestige).toList()..sort((a, b) => b.compareTo(a));
    _blueBlood = all.isEmpty ? 100 : all[((all.length * blueBloodShare).ceil() - 1).clamp(0, all.length - 1)];
  }

  static const powerConferences = 6;
  static const midMajorPrestige = 45;
  static const blueBloodShare = 0.02;
  static const elitePowerPrestige = 75;
  static const eliteMidPrestige = 62;

  late final Set<String> _power, _mid;
  late final int _blueBlood;

  ProgramType of(School s) {
    if (_power.contains(s.conference)) {
      if (s.prestige >= _blueBlood) return ProgramType.blueBlood;
      return s.prestige >= elitePowerPrestige ? ProgramType.elitePower : ProgramType.power;
    }
    if (_mid.contains(s.conference)) return s.prestige >= eliteMidPrestige ? ProgramType.eliteMid : ProgramType.mid;
    return ProgramType.low;
  }
}
