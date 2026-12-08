import 'dart:math' as math;

import 'league.dart';

/// One thing upgrade points can buy for the program (not in the original, where points only went into
/// the coach's four ratings and piled up unused once they reached 99).
typedef Investment = ({String key, String label, String effect, int cost, int max});

/// Program investments and the user's age decline (not in the original). Bought on the Upgrade Coach
/// screen with this offseason's points (refundable until Continue), each paying off where it matters:
///  * Facilities: +1 school prestige now (never past the conference's upper bound);
///  * Booster Drive: +$100K in the NIL fund granted at retention;
///  * Development Camp: +1 training point for every returning player;
///  * Recruiting Staff: +5% weekly recruiting budget (and the budget's cap).
/// They last this offseason only (cleared when the season starts).
extension ProgramInvestments on League {
  static const List<Investment> all = [
    (key: 'facilities', label: 'Facilities', effect: '+1 prestige', cost: 4, max: 2),
    (key: 'boosters', label: 'Booster Drive', effect: '+\$100K NIL fund', cost: 1, max: 10),
    (key: 'camp', label: 'Development Camp', effect: '+1 training point per player', cost: 2, max: 3),
    (key: 'staff', label: 'Recruiting Staff', effect: '+5% recruiting budget', cost: 2, max: 4),
  ];

  int investmentLevel(String key) => userInvestments[key] ?? 0;

  static Investment _of(String key) => all.firstWhere((i) => i.key == key);

  bool canInvest(String key) {
    final i = _of(key);
    if (userUpgradePoints < i.cost || investmentLevel(key) >= i.max) return false;
    if (key == 'facilities') {
      final me = userSchool;
      final conf = conferences.where((c) => c.name == me.conference).firstOrNull;
      if (me.prestige >= (conf?.upper ?? 100)) return false;
    }
    return true;
  }

  void invest(String key) {
    if (!canInvest(key)) return;
    userUpgradePoints -= _of(key).cost;
    userInvestments[key] = investmentLevel(key) + 1;
    if (key == 'facilities') userSchool.prestige++;
  }

  void divest(String key) {
    final level = investmentLevel(key);
    if (level <= 0) return;
    userUpgradePoints += _of(key).cost;
    if (level == 1) {
      userInvestments.remove(key);
    } else {
      userInvestments[key] = level - 1;
    }
    if (key == 'facilities') userSchool.prestige--;
  }

  /// Extra training points per returning player (Development Camp).
  int get campBonus => investmentLevel('camp');

  /// Extra NIL money (thousands) from the Booster Drive.
  int get boosterNil => investmentLevel('boosters') * 100;

  /// The recruiting budget's multiplier from Recruiting Staff.
  double get staffBoost => 1.0 + 0.05 * investmentLevel('staff');

  /// A coach's yearly rating loss with age: none to 70, then 1 a year at 71-73, 2 at 74-76, 3 at 77-79...
  static int ageDecline(int age) => age <= 70 ? 0 : (age - 68) ~/ 3;

  /// The user's coach ages a year: each rating drops by [ageDecline] (never below 40). The computer
  /// coaches already lose (age - 70) a year in coachUpdate.
  void userAgeDecline() {
    final c = userCoach;
    final d = ageDecline(c.age);
    if (d == 0) return;
    c
      ..off = math.max(40, c.off - d)
      ..def = math.max(40, c.def - d)
      ..dev = math.max(40, c.dev - d)
      ..rec = math.max(40, c.rec - d);
  }
}
