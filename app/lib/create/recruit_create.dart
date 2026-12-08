import 'dart:math' as math;

import '../data/game_data.dart';
import '../model/recruit.dart';
import '../util/helpers.dart';
import 'player_create.dart';

/// Recruiting class generation (functions/create.dart): createRecruitingClass, createRecruit,
/// createRecruitingRankings, recruitComposite. Constants checked against the machine code; see
/// docs/engine_constant_audit.md ("Recruiting").
class RecruitFactory {
  RecruitFactory(this.data, this.rng) : players = PlayerFactory(data, rng);
  final GameData data;
  final Rng rng;
  final PlayerFactory players;

  /// Inverse standard normal CDF (Acklam's approximation), for quant / quantInt.
  static double normalQuantile(double p) {
    const a = [
      -39.69683028665376,
      220.9460984245205,
      -275.9285104469687,
      138.3577518672690,
      -30.66479806614716,
      2.506628277459239,
    ];
    const b = [-54.47609879822406, 161.5858368580409, -155.6989798598866, 66.80131188771972, -13.28068155288572];
    const c = [
      -0.007784894002430293,
      -0.3223964580411365,
      -2.400758277161838,
      -2.549732539343734,
      4.374664141464968,
      2.938163982698783,
    ];
    const d = [0.007784695709041462, 0.3224671290700398, 2.445134137142996, 3.754408661907416];
    const low = 0.02425, high = 1 - low;
    if (p < low) {
      final q = math.sqrt(-2 * math.log(p));
      return (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
          ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1);
    }
    if (p > high) {
      final q = math.sqrt(-2 * math.log(1 - p));
      return -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
          ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1);
    }
    final q = p - 0.5, r = q * q;
    return (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) *
        q /
        (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1);
  }

  /// quant(mean, spread): mean + normal quantile of a uniform draw (0.01..0.99) x spread / 3.
  double quant(num mean, num spread) => mean + normalQuantile(bind(rng.nextDouble(), 0.01, 0.99)) * (spread / 3.0);
  int quantInt(num mean, num spread) => quant(mean, spread).round();

  /// recruitComposite: (6 x mean(8 x overall, potential) + 45)^2 / 360000, to 4 places.
  /// star1..star5 (functions/player.dart): composite thresholds for the five stars.
  static const starThresholds = [0.53, 0.59, 0.64, 0.71, 0.78];

  /// His stars, 0-5; a transfer's on the portal's own scale once rated ([rateTransfers]).
  static int recruitStars(Recruit r) {
    if (r.isTransfer && r.transferStars > 0) return r.transferStars;
    final c = recruitComposite(r);
    return starThresholds.where((t) => c >= t).length;
  }

  /// The share of each year's transfers rated 5, 4 and 3 stars or better (not in the original): like the
  /// real portal ratings, a handful of 5-stars, ~6% 4-stars or better, ~40% 3-stars or better, the rest 2.
  static const transferStarShares = [0.005, 0.06, 0.40];

  /// Rates the class's transfers against each other by composite ([transferStarShares]). On the high
  /// school scale a college player's composite reads 0-5 stars almost at random.
  static void rateTransfers(Iterable<Recruit> recruits) {
    final tr = recruits.where((r) => r.isTransfer).toList()
      ..sort((a, b) => recruitComposite(b).compareTo(recruitComposite(a)));
    for (var i = 0; i < tr.length; i++) {
      final top = (i + 1) / tr.length;
      tr[i].transferStars = top <= transferStarShares[0]
          ? 5
          : top <= transferStarShares[1]
          ? 4
          : top <= transferStarShares[2]
          ? 3
          : 2;
    }
  }

  static double recruitComposite(Recruit r) {
    final m = (r.overall * 8 + r.pot) / 9.0;
    final v = 6.0 * m + 45.0;
    return (v * v / 360000.0 * 10000).round() / 10000;
  }

  /// createRecruitingClass: three recruits per school (liteMode ? 128 : 256 schools x 3). Quality:
  /// 4% rand(10)+rand(10)+75, 16% rand(10)+rand(10)+60, 80% rand(25)+rand(25)+15. Sorted by
  /// composite, then ranked (createRecruitingRankings).
  /// [schools]: a custom universe's school count (three recruits each); null for the built-in sizes.
  List<Recruit> createRecruitingClass({required bool liteMode, required int firstId, int? schools}) {
    final count = (schools ?? (liteMode ? 128 : 256)) * 3;
    final out = <Recruit>[];
    for (var i = 0; i < count; i++) {
      final int quality;
      if (rng.nextInt(10) < 2) {
        quality = rng.nextInt(10) < 2 ? rng.nextInt(10) + rng.nextInt(10) + 75 : rng.nextInt(10) + rng.nextInt(10) + 60;
      } else {
        quality = rng.nextInt(25) + rng.nextInt(25) + 15;
      }
      out.add(createRecruit(firstId + i, quality));
    }
    out.sort((a, b) => recruitComposite(b).compareTo(recruitComposite(a)));
    return createRecruitingRankings(out);
  }

  /// createRecruitingRankings: national rank by composite order, then by position and by home state;
  /// the list comes back sorted by overall.
  List<Recruit> createRecruitingRankings(List<Recruit> byComposite) {
    final byPos = <int, List<Recruit>>{};
    final byState = <String, List<Recruit>>{};
    for (final r in byComposite) {
      byPos.putIfAbsent(r.positionid, () => []).add(r);
      byState.putIfAbsent(data.highSchoolList[r.highSchoolId]['state'] as String, () => []).add(r);
    }
    for (var i = 0; i < byComposite.length; i++) {
      final r = byComposite[i];
      r
        ..natrank = i + 1
        ..posrank = byPos[r.positionid]!.indexOf(r) + 1
        ..stateRank = byState[data.highSchoolList[r.highSchoolId]['state'] as String]!.indexOf(r) + 1;
    }
    return [...byComposite]..sort((a, b) => b.overall.compareTo(a.overall));
  }

  /// createRecruit(id, quality[, position]): like createPlayerInit, with quality / 3 + 36 in place of
  /// prestige / 4 + 35 and a rand(5)+rand(5)-6 offset; high-school stats from the ratings.
  Recruit createRecruit(int id, int quality, [int? position]) {
    final n = players.getRandomName();
    final hsIndex = rng.nextInt(data.highSchoolList.length);
    final hs = data.highSchoolList[hsIndex];
    final pos = position ?? rng.nextInt(5) + 1;
    final jersey = players.getJerseyNumber(pos, const []);
    final offset = rng.nextInt(5) + rng.nextInt(5) - 6;
    final height = rng.nextInt(5) + rng.nextInt(6) + 68 + pos;
    final weight = ((rng.nextDouble() + 2.3) * height).round();

    int rating(int heightTarget, int posTarget, int posWeight) => bind(
      (rng.nextInt(20) +
              rng.nextInt(20) +
              quality / 3.0 +
              36.0 +
              offset -
              (heightTarget - height).abs() -
              (pos - posTarget).abs() * posWeight)
          .round(),
      40,
      99,
    );

    final ins = rating(82, 5, 1);
    final mid = rating(76, 3, 1);
    final tpt = rating(72, 2, 1);
    final sho = PlayerFactory.shoRating(ins, mid, tpt);
    final drb = rating(70, 1, 4);
    final pas = rating(72, 1, 4);
    final reb = rating(82, 5, 4);
    final ped = rating(72, 1, 4);
    final ind = rating(84, 5, 4);
    final stl = rating(72, 1, 4);
    final blk = rating(84, 5, 4);
    final off = bind(PlayerFactory.offRating(sho, ins, mid, tpt, pas, drb, reb, pos), 40, 99);
    final def = bind(PlayerFactory.defRating(reb, stl, ped, blk, ind, pos), 40, 99);
    final ovr = bind(PlayerFactory.ovrRating(off, def), 40, 99);
    final arch = PlayerFactory.buildMapArchetype(off, def, sho, ins, mid, tpt, drb, pas, reb, ped, stl, ind, blk, pos);
    final pot = bind(quantInt(25, 25) + 50 - ((ovr - 40) / 10.0).round(), 40, 99);

    double stat(num base, double divisor) {
      final v = ((0.5 + rng.nextDouble() / 2.0) * base / divisor * 10.0).round();
      return math.max(v, 0) / 10.0;
    }

    final ppg = stat(sho - 40, 1.5);
    final apg = stat(pas + drb - 80, 8.0);
    final rpg = stat(reb + height - 50, 6.0);
    final spg = stat(ped + stl + stl - 120, 35.0);
    final bpg = stat(ind + blk + blk - 120, 30.0);
    final appearance = players.getRandomAppearance(skinColor: players.skinFromName(n.firstName, n.lastName));
    final personality = rng.nextInt(4);
    const keys = [
      'loyalty',
      'iq',
      'discipline',
      'ethic',
      'hype',
      'morale',
      'clutch',
      'leadership',
      'confidence',
      'stamina',
    ];
    final traits = {for (final k in keys) k: quant(50, 50).round(), 'durability': quant(25, 25).round()};

    return Recruit(
      id: id,
      firstname: n.firstName,
      lastname: n.lastName,
      suffixname: n.suffixName,
      highSchool: hs['school'] as String,
      highSchoolId: hsIndex,
      schoolcolor: (hs['color'] as String?) ?? '808080',
      jersey: '$jersey',
      position: data.positionMap[pos]!,
      positionid: pos,
      height: '$height',
      weight: '$weight',
      appearance: appearance,
      archetype: data.positionArchetypes[pos]!.keys.toList().indexOf(arch),
      overall: ovr,
      offense: off,
      defense: def,
      sho: sho,
      ins: ins,
      mid: mid,
      tpt: tpt,
      drb: drb,
      pas: pas,
      reb: reb,
      ped: ped,
      ind: ind,
      stl: stl,
      blk: blk,
      pot: pot,
      ppg: ppg,
      apg: apg,
      rpg: rpg,
      spg: spg,
      bpg: bpg,
      personalitytype: personality,
      traits: traits,
    );
  }
}
