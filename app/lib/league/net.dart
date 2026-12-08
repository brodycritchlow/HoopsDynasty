import 'dart:math' as math;

import 'league.dart';

/// NET (not in the original): a results-only rating modelled on the NCAA Evaluation Tool. From
/// [netFirstWeek] it is the national ranking (league/rankings.dart updateRankings), so selection,
/// seeding, the quadrants, prestige, job security and recruiting all go by results. Half of it is
/// adjusted net efficiency (points scored and allowed per 100 possessions, adjusted for the opponent and
/// the venue), half a team value index (each result weighed by the opponent's strength and where it was
/// played). Coach, roster and program ratings play no part.
///
/// Before [netFirstWeek] there are too few games: the preseason poll (schoolRating) ranks, as the real
/// NET isn't published before December.
const netFirstWeek = 6;

/// Home court: about 3.5 points a game, ~5 per 100 possessions, split between offense and defense.
const _homeEdge = 2.5;

class _Game {
  _Game(this.home, this.away, this.homePts, this.awayPts, this.poss, this.neutral);
  final int home, away;
  final double homePts, awayPts, poss;
  final bool neutral;
}

extension Net on League {
  double _possessions(Map<String, num> b) =>
      (b['fga'] ?? 0) - (b['offensiveRebounds'] ?? 0) + (b['turnovers'] ?? 0) + 0.475 * (b['fta'] ?? 0);

  /// Each school's NET score this season (higher is better); empty before any game.
  Map<int, double> netScores() {
    final games = <_Game>[];
    for (final g in thisSeasonGames) {
      final r = g.result;
      final poss = math.max(50.0, (_possessions(r.homeBox) + _possessions(r.awayBox)) / 2);
      games.add(
        _Game(
          r.home.id,
          r.away.id,
          r.homeScore.toDouble(),
          r.awayScore.toDouble(),
          poss,
          g.week > regularSeasonFinaleWeek,
        ),
      );
    }
    if (games.isEmpty) return const {};

    // adjusted efficiency: each game's offensive / defensive efficiency, corrected for the venue and
    // for how good the opponent's defense / offense is against the league average; iterated to settle
    final byTeam = <int, List<(_Game, bool)>>{};
    var total = 0.0;
    for (final g in games) {
      (byTeam[g.home] ??= []).add((g, true));
      (byTeam[g.away] ??= []).add((g, false));
      total += (g.homePts + g.awayPts) / g.poss * 100;
    }
    final avg = total / (games.length * 2);
    final adjO = {for (final id in byTeam.keys) id: avg};
    final adjD = {for (final id in byTeam.keys) id: avg};
    for (var it = 0; it < 12; it++) {
      final o = <int, double>{}, d = <int, double>{};
      for (final e in byTeam.entries) {
        var so = 0.0, sd = 0.0;
        for (final (g, home) in e.value) {
          final opp = home ? g.away : g.home;
          var off = (home ? g.homePts : g.awayPts) / g.poss * 100;
          var def = (home ? g.awayPts : g.homePts) / g.poss * 100;
          if (!g.neutral) {
            off += home ? -_homeEdge : _homeEdge;
            def += home ? _homeEdge : -_homeEdge;
          }
          so += off - (adjD[opp]! - avg);
          sd += def - (adjO[opp]! - avg);
        }
        o[e.key] = so / e.value.length;
        d[e.key] = sd / e.value.length;
      }
      adjO.addAll(o);
      adjD.addAll(d);
    }
    final em = {for (final id in byTeam.keys) id: adjO[id]! - adjD[id]!};

    // team value index: a win is worth the opponent's strength (its efficiency percentile, raised away
    // and lowered at home), a loss costs what is left of it, so a road win over a top team counts most
    // and a home loss to a weak one costs most
    final order = em.keys.toList()..sort((a, b) => em[a]!.compareTo(em[b]!));
    final pct = {for (var i = 0; i < order.length; i++) order[i]: order.length == 1 ? 0.5 : i / (order.length - 1)};
    final tvi = <int, double>{};
    for (final e in byTeam.entries) {
      var v = 0.0;
      for (final (g, home) in e.value) {
        final opp = home ? g.away : g.home;
        final p = (pct[opp]! + (g.neutral ? 0.0 : (home ? -0.1 : 0.1))).clamp(0.0, 1.0);
        final won = home ? g.homePts > g.awayPts : g.awayPts > g.homePts;
        v += won ? p : p - 1;
      }
      tvi[e.key] = v / e.value.length;
    }

    double sd(Iterable<double> xs) {
      final list = xs.toList();
      final m = list.reduce((a, b) => a + b) / list.length;
      final s = math.sqrt(list.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) / list.length);
      return s == 0 ? 1 : s;
    }

    final emSd = sd(em.values), tviSd = sd(tvi.values);
    return {for (final id in byTeam.keys) id: 0.5 * em[id]! / emSd + 0.5 * tvi[id]! / tviSd};
  }
}
