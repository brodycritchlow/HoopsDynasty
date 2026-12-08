import 'dart:math' as math;

import '../data/game_data.dart';
import '../model/school.dart';

/// National (out-of-conference) rivals, not in the original's custom universes (which left a school
/// without one unless the file named it).
///
/// Modelled on the built-in universe: 104 of its 256 schools (~40%) have a national rival, two in three
/// of those pairs share a state (a Kentucky-Louisville) and the rest are neighbours. So pairs are drawn
/// nearest first, then closest in prestige, always across conferences, until ~40% of schools have one;
/// nobody further than [maxMiles] is paired. Deterministic (no random draws).
class NationalRivals {
  static const share = 0.4;
  static const maxMiles = 450.0;

  /// Miles between two states' centres (0 for the same state or an unknown one).
  static double miles(GameData data, String a, String b) {
    if (a == b) return 0;
    final la = data.stateLocations[a], lb = data.stateLocations[b];
    if (la == null || lb == null) return maxMiles;
    const rad = math.pi / 180;
    final dLat = (lb.lat - la.lat) * rad, dLon = (lb.lon - la.lon) * rad;
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(la.lat * rad) * math.cos(lb.lat * rad) * math.pow(math.sin(dLon / 2), 2);
    return 2 * 3958.8 * math.asin(math.sqrt(h));
  }

  /// How unlikely a rivalry is: 1 per 100 miles, 1 per 4 prestige apart (76% of pairs share a state; built-in 65%).
  static double cost(GameData data, School a, School b) =>
      miles(data, a.homeState, b.homeState) / 100 + (a.prestige - b.prestige).abs() / 4;

  /// Pairs schools without a national rival until [share] of the universe has one. Returns the pairs.
  static List<(School, School)> assign(List<School> schools, GameData data) {
    var have = schools.where((s) => s.nationalRival >= 0).length;
    final target = (schools.length * share).round();
    final free = [
      for (final s in schools)
        if (s.nationalRival < 0) s,
    ];
    final pairs = <(double, School, School)>[];
    for (var i = 0; i < free.length; i++) {
      for (var j = i + 1; j < free.length; j++) {
        final a = free[i], b = free[j];
        if (a.conference == b.conference) continue;
        if (miles(data, a.homeState, b.homeState) > maxMiles) continue;
        pairs.add((cost(data, a, b), a, b));
      }
    }
    pairs.sort((x, y) {
      final c = x.$1.compareTo(y.$1);
      if (c != 0) return c;
      final i = x.$2.id.compareTo(y.$2.id);
      return i != 0 ? i : x.$3.id.compareTo(y.$3.id);
    });
    final made = <(School, School)>[];
    for (final (_, a, b) in pairs) {
      if (have + 2 > target) break;
      if (a.nationalRival >= 0 || b.nationalRival >= 0) continue;
      a.nationalRival = b.id;
      b.nationalRival = a.id;
      have += 2;
      made.add((a, b));
    }
    return made;
  }

  /// Makes [rival] (null: none) [s]'s national rival; their old rivals are left without one.
  static void set(Map<int, School> byId, School s, School? rival) {
    if (rival?.id == s.nationalRival) return;
    void drop(School x) {
      final old = byId[x.nationalRival];
      if (old != null && old.nationalRival == x.id) old.nationalRival = -1;
      x.nationalRival = -1;
    }

    drop(s);
    if (rival == null || rival == s || rival.conference == s.conference) return;
    drop(rival);
    s.nationalRival = rival.id;
    rival.nationalRival = s.id;
  }

  /// Candidates for [s]'s national rival: schools in other conferences, nearest (then closest in
  /// prestige) first.
  static List<School> candidates(List<School> schools, GameData data, School s) =>
      [
        for (final o in schools)
          if (o.conference != s.conference) o,
      ]..sort((a, b) {
        final c = cost(data, s, a).compareTo(cost(data, s, b));
        return c != 0 ? c : a.school.compareTo(b.school);
      });
}
