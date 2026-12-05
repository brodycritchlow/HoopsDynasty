import 'dart:math' as math;

import '../data/game_data.dart';
import '../model/player.dart';
import '../model/school.dart';
import '../util/helpers.dart';

/// Ports of functions/player.dart + functions/create.dart (player generation).
class PlayerFactory {
  PlayerFactory(this.data, this.rng);
  final GameData data;
  final Rng rng;

  // ------------------------------------------------------------------------------------- names

  ({String firstName, String lastName, String suffixName, String name}) getRandomName() {
    while (true) {
      final a = rng.nextInt(9);
      final b = rng.nextInt(6);
      final first = rng.shuffleList(
        a > 5
            ? data.firstNames1
            : a > 2
            ? data.firstNames2
            : a > 0
            ? data.firstNames3
            : data.firstNames4,
      )[0];
      List<String> lastPool() => b > 2 ? data.lastNames1 : (b > 0 ? data.lastNames2 : data.lastNames3);
      var last = rng.shuffleList(lastPool())[0];
      if (rng.nextInt(50) == 0) last = '$last-${rng.shuffleList(lastPool())[0]}';
      final suffix = rng.nextInt(300) == 0
          ? 'IV'
          : rng.nextInt(70) == 0
          ? 'III'
          : rng.nextInt(40) == 0
          ? 'Jr.'
          : '';
      final full = '$first $last${suffix.isNotEmpty ? ' $suffix' : ''}';
      final ok =
          (first != last && full.length < 19) ||
          (data.lightFirstNames.contains(first) &&
              (data.mediumLastNames.contains(last) || data.darkLastNames.contains(last))) ||
          (data.mediumFirstNames.contains(first) &&
              (data.lightLastNames.contains(last) || data.darkLastNames.contains(last))) ||
          (data.darkFirstNames.contains(first) &&
              (data.mediumLastNames.contains(last) || data.lightFirstNames.contains(last)));
      if (ok) return (firstName: first, lastName: last, suffixName: suffix, name: full);
    }
  }

  /// 1 light, 2 medium, 3 dark, or null when the name says nothing.
  int? skinFromName(String first, String last) {
    if (data.lightFirstNames.contains(first) || data.lightLastNames.contains(last)) return 1;
    if (data.mediumFirstNames.contains(first) || data.mediumLastNames.contains(last)) return 2;
    if (data.darkFirstNames.contains(first) || data.darkLastNames.contains(last)) return 3;
    return null;
  }

  /// "skin_hair_style_facial"
  String getRandomAppearance({int? skinColor, bool coach = false}) {
    final skin = skinColor ?? rng.nextInt(3) + 1;
    int hair;
    if (skin == 1) {
      final r = rng.nextInt(10);
      hair = coach ? (r < 6 ? 2 : (r < 8 ? 3 : 1)) : (r < 4 ? 3 : (r < 6 ? 2 : (r < 8 ? 4 : 1)));
    } else {
      hair = coach ? 3 : 4;
    }
    final s = rng.nextInt(50);
    final style = s < 8
        ? 0
        : s < 16
        ? 1
        : s < 24
        ? 2
        : s < 32
        ? 3
        : s < 37
        ? 4
        : s < 41
        ? 5
        : s < 44
        ? 6
        : s < 46
        ? 7
        : s < 48
        ? 8
        : 9;
    final f = rng.nextInt(20);
    final facial = f < 12 ? 0 : (f < 15 ? 1 : (f < 17 ? 2 : (f < 19 ? 3 : 4)));
    return '${skin}_${hair}_${style}_$facial';
  }

  static const _jerseyMax = {1: 20, 2: 30, 3: 40, 4: 50, 5: 56};

  int getJerseyNumber(int positionid, List<int> taken) {
    final n = _jerseyMax[positionid > 5 ? 5 : positionid]!;
    final free = List.generate(n, (i) => i + 1).where((j) => !taken.contains(j)).toList();
    return rng.randomFromList(free) ?? 0;
  }

  // ----------------------------------------------------------------------------------- ratings

  static int shoRating(int ins, int mid, int tpt) {
    final r = [ins, mid, tpt]..sort((a, b) => b.compareTo(a));
    final sumSq = r.fold<num>(0, (a, x) => a + x * x);
    final w = r.map((x) => x * x / sumSq).toList();
    return [0, 1, 2].fold<double>(0.0, (a, i) => a + r[i] * w[i]).round();
  }

  static int offRating(int sho, int ins, int mid, int tpt, int pas, int drb, int reb, int pos) {
    List<num> l;
    double k;
    switch (pos) {
      case 1:
        l = [ins, mid, tpt, drb, pas, drb, pas];
        k = 1.065;
      case 2:
        l = [ins, mid, tpt, drb, pas, sho];
        k = 1.085;
      case 3:
        l = [ins, mid, tpt, drb, pas, sho];
        k = 1.11;
      case 4:
        l = [ins, mid, pas, sho, reb];
        k = 1.095;
      case 5:
        l = [ins, mid, pas, sho, reb, ins];
        k = 1.065;
      default:
        l = [ins, mid, tpt, pas, drb, reb];
        k = 1.1;
    }
    return (k * mean([...l, maxOf(l)])).round();
  }

  static int defRating(int reb, int stl, int ped, int blk, int ind, int pos) {
    List<num> l;
    double k;
    switch (pos) {
      case 1:
        l = [ped, ped, ped, stl, stl, ind, blk];
        k = 1.065;
      case 2:
        l = [ped, ped, ped, stl, ind, blk];
        k = 1.085;
      case 3:
        l = [ped, stl, ind, blk, reb];
        k = 1.11;
      case 4:
        l = [ind, ind, blk, ped, stl, reb, reb];
        k = 1.095;
      case 5:
        l = [ind, ind, ind, blk, blk, ped, stl, reb, reb];
        k = 1.065;
      default:
        return (1.1 * mean([reb, stl, ped, blk, ind])).round();
    }
    return (k * mean([...l, maxOf(l)])).round();
  }

  static int ovrRating(int off, int def) => ((off + def) / 2.0).round();

  static int proRating(int ovr, int pot, int prestige, int grade) {
    final v = ((ovr * 8 + pot) / 9.0 * (0.92 + (3 - grade) * 0.04) * (1.0 + (prestige - 55) * 0.05 / 30.0)).round();
    return v > 99 ? 99 : v;
  }

  /// Archetype name with the best fit for the position.
  static String buildMapArchetype(
    int off,
    int def,
    int sho,
    int ins,
    int mid,
    int tpt,
    int drb,
    int pas,
    int reb,
    int ped,
    int stl,
    int ind,
    int blk,
    int pos,
  ) {
    final m = <int, Map<String, double>>{
      1: {
        'Sharpshooter': mean([sho, mid, tpt, math.max(mid, tpt)]),
        'Floor General': mean([mid, drb, ped]),
        'Playmaker': mean([pas, drb, pas]),
        'Slasher': mean([ins, ped, stl, def / 1.065]),
        'Lockdown Defender': mean([ped, def / 1.065]),
      },
      2: {
        'Sharpshooter': mean([sho, mid, tpt, math.max(mid, tpt)]),
        'Swingman': mean([drb, mid, tpt]),
        'Combo Guard': mean([drb, pas]),
        'Slasher': mean([ins, ped, stl, def / 1.085]),
        'Lockdown Defender': mean([ped, stl, def, def / 1.085]),
      },
      3: {
        'Sharpshooter': mean([sho, mid, tpt]),
        'Swingman': mean([drb, mid, sho]),
        'Point Forward': mean([drb, pas]),
        'Slasher': mean([ins, reb, def / 1.11]),
        'Lockdown Defender': mean([ped, stl, ind, blk, def, def / 1.11]),
      },
      4: {
        'Stretch': mean([sho, mid, tpt]),
        'Point Forward': mean([drb, pas]),
        'Post Deadeye': mean([sho, ins]),
        'Slasher': mean([ins, reb, ind, blk, def / 1.095]),
        'Rim Protector': mean([ins, blk, def / 1.095]),
      },
      5: {
        'Rebounder': mean([reb]),
        'Stretch': mean([sho, mid, tpt]),
        'Post Deadeye': mean([sho, ins]),
        'Slasher': mean([ins, reb, ind, blk, def / 1.065]),
        'Rim Protector': mean([ins, blk, def / 1.065]),
      },
    }[pos]!;
    final best = m.values.reduce(math.max);
    return m.entries.firstWhere((e) => e.value == best).key;
  }

  // ------------------------------------------------------------------------------ createPlayer

  static const _gradeMod = {1: -5, 2: -4, 3: -2, 4: 0};

  /// createPlayerInit(school, position, grade, jersey, id, lineup, highSchool).
  /// [lineup] is the depth index used for the rating penalty (0 best, 1, 2).
  Player createPlayerInit(
    School school,
    int position,
    int grade,
    int jersey,
    int id,
    int lineup, {
    Map<String, dynamic>? highSchool,
  }) {
    final n = getRandomName();
    final lineupMod = lineup == 0 ? 0 : (lineup == 1 ? -5 : -10);
    final gradeMod = _gradeMod[grade]!;
    final height = rng.nextInt(5) + rng.nextInt(6) + 68 + position;
    final weight = ((rng.nextDouble() + 2.3) * height).round();

    int rating(int heightTarget, int posTarget, int posWeight) {
      final base = rng.nextInt(30) + rng.nextInt(30) + school.prestige / 4.0 + 35.0 + gradeMod;
      return bind(
        (base + lineupMod - (heightTarget - height).abs() - (position - posTarget).abs() * posWeight).round(),
        40,
        99,
      );
    }

    final ins = rating(82, 5, 1);
    final mid = rating(76, 3, 1);
    final tpt = rating(72, 2, 1);
    final sho = shoRating(ins, mid, tpt);
    final drb = rating(70, 1, 4);
    final pas = rating(72, 1, 4);
    final reb = rating(82, 5, 4);
    final ped = rating(72, 1, 4);
    final ind = rating(84, 5, 4);
    final stl = rating(72, 1, 4);
    final blk = rating(84, 5, 4);
    final off = bind(offRating(sho, ins, mid, tpt, pas, drb, reb, position), 40, 99);
    final def = bind(defRating(reb, stl, ped, blk, ind, position), 40, 99);
    final ovr = bind(ovrRating(off, def), 40, 99);
    final archetypeName = buildMapArchetype(off, def, sho, ins, mid, tpt, drb, pas, reb, ped, stl, ind, blk, position);
    final archetype = data.positionArchetypes[position]!.keys.toList().indexOf(archetypeName);
    final pot = bind(rng.nextInt(25) + rng.nextInt(25) + 50, 40, 99);
    final pro = bind(proRating(ovr, pot, school.prestige, grade), 40, 99);
    final hs = highSchool ?? data.highSchoolList[rng.nextInt(data.highSchoolList.length)];
    final appearance = getRandomAppearance(skinColor: skinFromName(n.firstName, n.lastName));
    final personality = rng.nextInt(4);
    final usage = math.max(sho - 50, 0);
    int trait() => rng.nextInt(50) + rng.nextInt(50);

    return Player(
      id: id,
      name: n.name,
      firstname: n.firstName,
      lastname: n.lastName,
      suffixname: n.suffixName,
      schoolid: school.id,
      jersey: jersey.toString(),
      position: data.positionMap[position]!,
      positionid: position,
      grade: data.gradeMap[grade]!,
      gradeid: grade,
      height: height.toString(),
      weight: weight.toString(),
      appearance: appearance,
      archetype: archetype,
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
      pro: pro,
      personalitytype: personality,
      usage: usage,
      homestate: hs['state'] as String,
      hometown: hs['city'] as String,
      loyalty: trait(),
      iq: trait(),
      discipline: trait(),
      ethic: trait(),
      hype: trait(),
      morale: trait(),
      clutch: trait(),
      leadership: trait(),
      confidence: trait(),
      stamina: trait(),
      durability: rng.nextInt(25) + 50 + rng.nextInt(25),
    );
  }
}
