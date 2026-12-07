import 'dart:math' as math;

import '../create/player_create.dart';
import '../create/recruit_create.dart';
import '../model/player.dart';
import '../model/recruit.dart';
import '../model/school.dart';
import '../util/helpers.dart';
import 'league.dart';
import 'rankings.dart';

/// One school's recruitment of one recruit (Save..SchoolsRecruiting: schoolid, playerid, quota,
/// bonus, total). [quota] is spent every recruiting week; [total] is what has been spent so far.
class Target {
  Target({required this.school, required this.recruit, this.quota = 0, this.bonus = 0, this.total = 0});
  final int school, recruit;
  int quota, bonus, total;

  Map<String, dynamic> toJson() => {
    'school': school,
    'recruit': recruit,
    'quota': quota,
    'bonus': bonus,
    'total': total,
  };
  factory Target.fromJson(Map<String, dynamic> j) => Target(
    school: j['school'] as int,
    recruit: j['recruit'] as int,
    quota: j['quota'] as int,
    bonus: j['bonus'] as int,
    total: j['total'] as int,
  );
}

/// Recruiting weeks (offseason.dart buildSchoolTargetsv2 / advanceRecruitingPhase / recruitingUpdatev2 /
/// coachRecruitingUpdate / recruitToPlayer, functions/player.dart interest functions). Week 45 is the
/// first recruiting week, 47 the last, 48 the review. Constants are the machine-code values; see
/// docs/engine_constant_audit.md ("Recruiting") for the few readings that are uncertain.
extension Recruiting on League {
  static const recruitingWeek = 45;
  static const recruitingReviewWeek = 48;

  /// recruitWeight (files/global_variables.dart).
  static const recruitWeight = 8;

  /// Calibration (deliberately not the decoded formula): the points term's denominator is scaled by
  /// 0.35. With the decoded `total / (phase·225 + 60)` a full budget rarely beats a school the recruit
  /// likes more, but the original played spend-heavy. 0.35 reproduces the original's own screenshot
  /// (2/3 of the budget on a rank-90 recruit showed 72% in week 1; median here 74%) and a full budget
  /// lands the recruit unless he really dislikes the school (docs/open_issues.md).
  static const pointsScale = 0.35;

  bool get inRecruiting => userWeek >= recruitingWeek && userWeek < recruitingReviewWeek;

  int get _classSize => math.max(recruits.length, 1);

  /// The phase (1..3) used by the points formulas.
  int get _phase => math.max(userWeek - recruitingWeek + 1, 1);

  List<Recruit> get uncommittedRecruits => recruits.where((r) => !r.isCommitted).toList();
  List<Recruit> committedTo(int school) => recruits.where((r) => r.committed == school).toList();
  List<Target> targetsOf(Recruit r) => targets[r.id] ?? const [];
  Target? target(Recruit r, int school) {
    for (final t in targetsOf(r)) {
      if (t.school == school) return t;
    }
    return null;
  }

  List<Recruit> targetedBy(int school) => [
    for (final r in recruits)
      if (!r.isCommitted && target(r, school) != null) r,
  ];

  /// Creates the class if there is none yet (a new save created before recruiting existed).
  void ensureRecruitingClass() {
    if (recruits.isNotEmpty) return;
    final firstId = _nextPlayerId() + 100000;
    recruits.addAll(
      RecruitFactory(data, rng).createRecruitingClass(
        liteMode: options.liteMode,
        firstId: firstId,
        schools: data.isCustom ? schools.length : null,
      ),
    );
  }

  int _nextPlayerId() => [for (final s in schools) ...rosters[s.id]!].fold<int>(0, (a, p) => math.max(a, p.id)) + 1;

  String _state(Recruit r) => data.highSchoolList[r.highSchoolId]['state'] as String;

  // ----------------------------------------------------------------------------------- interest

  /// The position's returning players (seniors leave before week 42), best first.
  List<Player> _positionRoster(School s, int pos) {
    final list = rosters[s.id]!.where((p) => p.positionid == pos).toList();
    if (userWeek <= 41) list.removeWhere((p) => p.gradeid == 4);
    return list..sort((a, b) => b.overall.compareTo(a.overall));
  }

  /// schoolPositionNeed: how far the top two returning players fall short of
  /// overall + 60 + (programRating - 15) / 80 x 30, weighted by sqrt(grade); 0 with nobody there.
  double schoolPositionNeed(School s, int pos) {
    final list = _positionRoster(s, pos);
    if (list.isEmpty) return 0;
    final target = s.overall + 60.0 + (programRating(s) - 15) / 80.0 * 30.0;
    final first = list.first;
    var need = math.sqrt(first.gradeid) + (target - first.overall) * math.sqrt(first.gradeid);
    if (list.length > 1) {
      final second = list[1];
      need += (target - second.overall) * math.sqrt(second.gradeid) / 2.0;
    } else {
      need += target - (first.overall * 2 - 10);
    }
    return need;
  }

  /// Minutes the recruit would play there right away (starter / backup), as a fraction of 40.
  double _minutesShare(School s, Recruit r, {required int cap, required bool withRecruits, int backup = 40}) {
    final list = <({int id, int overall})>[
      for (final p in _positionRoster(s, r.positionid)) (id: p.id, overall: p.overall),
      if (withRecruits && userWeek >= recruitingWeek)
        for (final c in recruits)
          if (c.positionid == r.positionid && c.id != r.id && (c.committed == s.id || target(c, s.id) != null))
            (id: c.id, overall: c.overall),
      (id: r.id, overall: r.overall),
    ]..sort((a, b) => b.overall.compareTo(a.overall));
    final gap = list.length > 1 ? list[0].overall - list[1].overall : list[0].overall;
    final starter = math.min((1.8 * gap).round() + 20, cap);
    final i = list.indexWhere((e) => e.id == r.id);
    final minutes = i == 0 ? starter : (i == 1 ? backup - starter : 0);
    return minutes / 40.0;
  }

  /// schoolInterestInRecruit: playing time, composite, location, rank fit; more with need, less with
  /// recruits already chased at the position.
  double schoolInterestInRecruit(Recruit r, School s, {double recruitsAtPosition = 0, double need = 0}) {
    final mins = _minutesShare(s, r, cap: 35, withRecruits: false);
    final state = _state(r);
    final location = s.homeState == state ? 1.0 : (s.pipelineStates.contains(state) ? 0.75 : 0.5);
    final n = _classSize;
    var v =
        3.0 +
        mins * 3.0 +
        RecruitFactory.recruitComposite(r) * 5.0 +
        location * 2.0 +
        ((n - r.natrank) / n - (rankScale - s.nationalRanking) / rankScale) * 2.0;
    v = (v + need / 100 * 5.0) * (2 / 3);
    return v / (1.0 + recruitsAtPosition / 100);
  }

  /// Great-circle distance between two states' centres, in metres (stateDistances).
  double stateDistance(String a, String b) {
    final la = data.stateLocations[a], lb = data.stateLocations[b];
    if (la == null || lb == null) return 0;
    const rad = math.pi / 180;
    final dLat = (lb.lat - la.lat) * rad, dLon = (lb.lon - la.lon) * rad;
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(la.lat * rad) * math.cos(lb.lat * rad) * math.pow(math.sin(dLon / 2), 2);
    return 2 * 6378137.0 * math.asin(math.sqrt(h));
  }

  /// recruitInterestInSchool: recent winning, playing time, program, coach recruiting and style fit,
  /// location and distance, rank fit; less with more recruits at the position (/ 50).
  double recruitInterestInSchool(Recruit r, School s, {double recruitsAtPosition = 0}) {
    final c = coachBySchool[s.id]!;
    var history = 0.0;
    for (final h in historyOf(s.id)) {
      if (userSeason - h.season >= 5) continue;
      final g = h.wins + h.losses;
      history += (5 - (userSeason - h.season)) * (g > 0 ? (h.wins / g * 1000).round() / 1000 : 0);
    }
    history /= 15;
    // recruitInterestInSchool: the backup's share is 20 - starter (40 - starter in schoolInterestInRecruit)
    final mins = _minutesShare(s, r, cap: 35, withRecruits: true, backup: 20);
    final program = (programRating(s) - 15) / 80.0;
    final rec = (c.rec - 60) / 40;
    final style = ((c.off - c.def - (r.offense - r.defense)) / 20).abs();
    final state = _state(r);
    // out of state and outside the pipeline: 0.0 (eor v0 in the original), not 0.5
    final location = s.homeState == state ? 1.0 : (s.pipelineStates.contains(state) ? 0.75 : 0.0);
    final distance = math.max((10000000.0 - stateDistance(s.homeState, state)) / 10000000.0, 0.0);
    final n = _classSize;
    final rank = (rankScale - s.nationalRanking) / rankScale - (n - r.natrank) / n;
    final v =
        (history * 2.0 + mins * 4.0 + program * 3.0 + rec + style * 0.5 + location * 0.5 + distance * 4 + rank * 2.0) *
        (2 / 3);
    return v / (1.0 + recruitsAtPosition / 50);
  }

  /// recruitPureInterest: 30 - recruit's interest - 1.5 x school's interest (lower is a better match).
  double recruitPureInterest(Recruit r, School s) {
    final atPos = targetedBy(s.id).where((o) => o.positionid == r.positionid && o.id != r.id).length.toDouble();
    return 30 - recruitInterestInSchool(r, s, recruitsAtPosition: atPos) - 1.5 * schoolInterestInRecruit(r, s);
  }

  /// recruitPrestigeThreshold: the lowest prestige a recruit will consider (15..80).
  int recruitPrestigeThreshold(Recruit r) {
    final share = r.natrank / _classSize;
    final root = math.sqrt(100.0 * share);
    return bind((140 / (root == 0 ? 1 : root) - share * 30.0).round(), 15, 80);
  }

  /// schoolRecruitingBudget: prestige x program / 500 x open spots, scaled by the coach's recruiting.
  int schoolRecruitingBudget(School s) {
    final c = coachBySchool[s.id]!;
    final perSpot = s.prestige * programRating(s) / 500.0;
    final raw = perSpot * (30 - rosters[s.id]!.length);
    final v = (raw * (1.0 + (c.rec - 75) / 75) / (1.0 + userSchool.prestige / 300.0) / 1.5).round();
    return math.max(v, s.prestige);
  }

  // ------------------------------------------------------------------------------ week 44 -> 45

  /// buildSchoolTargetsv2: every uncommitted recruit picks his best five fits among the schools he would
  /// consider; each of those schools spreads its budget over its targets as weekly quotas (the user's
  /// targets start at 0: the user sets them) and gets an interest bonus.
  void buildSchoolTargets() {
    ensureRecruitingClass();
    targets.clear();
    final need = {
      for (final s in schools) s.id: {for (var p = 1; p <= 5; p++) p: schoolPositionNeed(s, p)},
    };
    final count = {
      for (final s in schools) s.id: {for (var p = 1; p <= 5; p++) p: 0},
    };
    final weight = {
      for (final s in schools) s.id: {for (var p = 1; p <= 5; p++) p: 0.0},
    };
    final targetsOfSchool = {for (final s in schools) s.id: <Recruit>[]};
    final interestOf = <int, Map<int, double>>{};
    final byProgram = [...schools]..sort((a, b) => programRating(b).compareTo(programRating(a)));

    for (final r in uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank))) {
      final candidates = byProgram
          .where((s) => !(s.prestige < recruitPrestigeThreshold(r) || weight[s.id]![r.positionid]! > 50))
          .toList();
      final schoolInt = {
        for (final s in candidates)
          s.id: schoolInterestInRecruit(
            r,
            s,
            recruitsAtPosition: weight[s.id]![r.positionid]!,
            need: need[s.id]![r.positionid]!,
          ),
      };
      final recruitInt = {
        for (final s in candidates)
          s.id: recruitInterestInSchool(r, s, recruitsAtPosition: weight[s.id]![r.positionid]!),
      };
      interestOf[r.id] = recruitInt;
      candidates.removeWhere((s) => schoolInt[s.id]! < 3 || recruitInt[s.id]! < 3);
      double fit(School s) =>
          (schoolInt[s.id]! - recruitInt[s.id]!).abs() * 1.5 + (10 - schoolInt[s.id]!) + (10 - recruitInt[s.id]!);
      candidates.sort((a, b) => fit(a).compareTo(fit(b)));
      final top = candidates.take(5).toList();
      for (var i = 0; i < top.length; i++) {
        final s = top[i];
        targetsOfSchool[s.id]!.add(r);
        count[s.id]![r.positionid] = count[s.id]![r.positionid]! + 1;
        weight[s.id]![r.positionid] = weight[s.id]![r.positionid]! + (6 - (i + 1)) * (6 - (i + 1));
      }
    }

    final n = uncommittedRecruits.length;
    for (final s in schools) {
      final budget = schoolRecruitingBudget(s);
      final list = targetsOfSchool[s.id]!;
      int score(Recruit r) {
        final starter = _positionRoster(s, r.positionid);
        final best = starter.isEmpty ? 65 : starter.first.overall;
        final k = n / (r.natrank + 10);
        return (k * k * (1.0 + (r.overall - best) / 20.0)).floor();
      }

      final scores = {for (final r in list) r.id: score(r)};
      final sum = math.max(scores.values.fold<int>(0, (a, b) => a + b), 1);
      for (final r in list) {
        final quota = s.id == userSchoolId ? 0 : (scores[r.id]! / sum * budget).floor();
        final ri = interestOf[r.id]?[s.id] ?? 0;
        final bonus = bind((ri - 2) * 20 * ((n - r.natrank) / n / 2.0), 0.0, 60.0).round();
        targets.putIfAbsent(r.id, () => []).add(Target(school: s.id, recruit: r.id, quota: quota, bonus: bonus));
      }
    }
    // LoadingPlayerProgress: the user's budget gets a boost the lower the prestige, capped at 225
    final boost = math.pow((95 - userSchool.prestige) / 80.0, 3).toDouble();
    userBudget = bind((schoolRecruitingBudget(userSchool) * (1.0 + boost)).round(), 0, 225);
  }

  /// schoolRecruitingBonus: a school's bonus for a recruit it adds later (the user's Recruit button).
  int schoolRecruitingBonus(School s, Recruit r) {
    final atPos = targetedBy(s.id).where((o) => o.positionid == r.positionid && o.posrank < r.posrank).length;
    final v = (recruitInterestInSchool(r, s, recruitsAtPosition: atPos.toDouble()) - 2.0) * 10.0;
    final n = _classSize;
    return bind(v * ((n - r.natrank) / n / 2.0), 0.0, 60.0).round();
  }

  /// The user sets a weekly quota on a recruit (taken from, or returned to, the budget).
  void setUserQuota(Recruit r, int quota) {
    var t = target(r, userSchoolId);
    if (t == null) {
      t = Target(school: userSchoolId, recruit: r.id, bonus: schoolRecruitingBonus(userSchool, r));
      targets.putIfAbsent(r.id, () => []).add(t);
    }
    final available = userBudget + t.quota;
    final q = bind(quota, 0, available);
    userBudget = available - q;
    t.quota = q;
  }

  // ------------------------------------------------------------------------------ weeks 45-47

  /// advanceRecruitingPhase: each target's total grows by its quota, plus bonus / phase while the total
  /// is still below that.
  void advanceRecruitingPhase() {
    for (final list in targets.values) {
      for (final t in list) {
        final share = t.bonus / _phase;
        t.total += t.quota + (t.total < share ? share.round() : 0);
      }
    }
  }

  /// Scholarship players (grade 2+) plus commits: 13 is full.
  int scholarshipsUsed(School s, {int? except}) =>
      rosters[s.id]!.where((p) => p.gradeid > 1 && p.onScholarship == 1).length +
      recruits.where((r) => r.committed == s.id && r.id != except && !walkOns.contains(r.id)).length;

  /// schoolRecruitDeflator: committed recruits near this recruit's rank make the school less attractive.
  double schoolRecruitDeflator(School s, Recruit r, {bool samePosition = true}) {
    final n = _classSize;
    var sum = 0.0;
    for (final c in recruits) {
      if (c.committed != s.id || c.id == r.id) continue;
      if (samePosition && c.positionid != r.positionid) continue;
      sum += (n - (r.natrank - c.natrank).abs()) / n;
    }
    return samePosition ? 1 + 3 * sum * sum : 1.0 + 0.1 * sum * sum;
  }

  /// recruitTargetRating: a school's weight when the recruit decides. [projected] (the original's
  /// `crystal`, used by the recruit page) counts this week's quota and bonus share as if already spent.
  double recruitTargetRating(Recruit r, Target t, {bool projected = false}) {
    final s = schoolById[t.school]!;
    if (scholarshipsUsed(s, except: r.id) >= 13) return 0;
    final n = _classSize;
    final rank = (n - r.natrank) / n;
    var total = t.total.toDouble();
    if (projected && (t.quota > 0 || t.total > 0)) {
      final share = t.bonus / _phase;
      total = t.total + t.quota + (t.total < share ? share : 0);
    }
    final points = total / ((_phase * 225 + 60) * pointsScale);
    final interest = (30 - bind(recruitPureInterest(r, s), 1.0, 29.0)) / 30;
    final boost = s.id == userSchoolId ? 1.0 + math.pow((105 - s.prestige) / 80.0, 3) : 1.0;
    var v =
        (math.pow(points, recruitWeight - 2) * math.pow(rank, 5) * 100000.0 +
            math.pow(interest, recruitWeight - 2) * math.pow(rank, 2) * 10000.0) *
        boost;
    v = v / schoolRecruitDeflator(s, r) / schoolRecruitDeflator(s, r, samePosition: false);
    return math.pow(math.max(v, 0), 2).toDouble();
  }

  /// getCommittedSchool: a weighted draw among the schools that have spent on him and have room; in the
  /// last recruiting week an unrecruited prospect goes to a school short at his position.
  School? getCommittedSchool(Recruit r) {
    final live =
        targetsOf(r).where((t) => t.total > 0 && scholarshipsUsed(schoolById[t.school]!, except: r.id) < 13).toList()
          ..sort((a, b) => b.total.compareTo(a.total));
    if (live.isNotEmpty) {
      final userInvolved = live.any((t) => t.school == userSchoolId);
      final weights = [for (final t in live) recruitTargetRating(r, t)];
      final total = weights.fold<double>(0, (a, b) => a + b);
      School pick = schoolById[rng.randomFromList(live)!.school]!;
      if (total > 0) {
        final roll = rng.nextDouble() * total;
        var acc = 0.0;
        for (var i = 0; i < live.length; i++) {
          acc += weights[i];
          if (acc >= roll) {
            pick = schoolById[live[i].school]!;
            break;
          }
        }
      }
      if (userInvolved) {
        final from = '${r.position} ${r.name} from ${r.highSchool} (${_state(r)})';
        _recruitNews(
          pick.id == userSchoolId ? '$from committed to your school.' : 'Target $from committed to ${pick.school}.',
          r,
        );
      }
      return pick;
    }
    if (userWeek == recruitingReviewWeek - 1) {
      final short = schools.where((s) {
        final have =
            rosters[s.id]!.where((p) => p.positionid == r.positionid).length +
            recruits.where((c) => c.committed == s.id && c.positionid == r.positionid).length;
        // ...and still has a scholarship to give (otherwise the class can push a roster past 13)
        return have < 2 && scholarshipsUsed(s, except: r.id) < 13;
      }).toList();
      if (short.isEmpty) return null;
      double w(School s) => math.pow((30 - bind(recruitPureInterest(r, s), 0.0, 30.0)) / 30, recruitWeight).toDouble();
      final total = short.fold<double>(0, (a, s) => a + w(s));
      final roll = rng.nextDouble() * total;
      var acc = 0.0;
      for (final s in short) {
        acc += w(s);
        if (acc >= roll) return s;
      }
      return rng.randomFromList(short);
    }
    return null;
  }

  /// The story is written when he commits, linked to the new player (newsStory link = nextID, 'Player').
  void _recruitNews(String story, Recruit r) => pendingRecruitNews[r.id] = story;

  /// recruitJersey: keep the high-school number if free, else the last digit, else n-10, n-20 ...
  String recruitJersey(Recruit r, School s) {
    final taken = {
      for (final p in rosters[s.id]!) p.jersey,
      for (final c in recruits)
        if (c.committed == s.id && c.id != r.id) c.jersey,
    };
    final n = int.tryParse(r.jersey) ?? 0;
    final options = [
      r.jersey,
      if (r.jersey.length > 1) r.jersey.substring(r.jersey.length - 1),
      for (var k = 10; k <= 50; k += 10)
        if (n - k >= 0 && n >= k + 5) '${n - k}',
    ];
    for (final o in options) {
      if (!taken.contains(o)) return o;
    }
    final free = PlayerFactory(
      data,
      rng,
    ).getJerseyNumber(r.positionid, taken.map((e) => int.tryParse(e) ?? -1).toList());
    return '$free';
  }

  /// recruitToPlayer: a freshman on the roster, each attribute nudged (10% bust: down up to 4 more,
  /// 10% gem: up up to 4 more).
  Player recruitToPlayer(Recruit r, School s, {bool walkOn = false}) {
    final bust = rng.nextInt(10) == 1;
    final gem = !bust && rng.nextInt(10) == 1;
    int nudge() {
      var v = rng.nextInt(2) + rng.nextInt(2) - 1;
      if (bust) v -= rng.nextInt(3) + rng.nextInt(3);
      if (gem) v += rng.nextInt(3) + rng.nextInt(3);
      return v;
    }

    int a(int v) => bind(v + nudge(), 40, 99);
    final ins = a(r.ins), mid = a(r.mid), tpt = a(r.tpt);
    final sho = bind(PlayerFactory.shoRating(ins, mid, tpt), 40, 99);
    final drb = a(r.drb),
        pas = a(r.pas),
        reb = a(r.reb),
        ped = a(r.ped),
        ind = a(r.ind),
        stl = a(r.stl),
        blk = a(r.blk);
    final pos = r.positionid;
    final off = bind(PlayerFactory.offRating(sho, ins, mid, tpt, pas, drb, reb, pos), 40, 99);
    final def = bind(PlayerFactory.defRating(reb, stl, ped, blk, ind, pos), 40, 99);
    final ovr = bind(PlayerFactory.ovrRating(off, def), 40, 99);
    final arch = PlayerFactory.buildMapArchetype(off, def, sho, ins, mid, tpt, drb, pas, reb, ped, stl, ind, blk, pos);
    final hs = data.highSchoolList[r.highSchoolId];
    return Player(
      id: _nextPlayerId(),
      name: r.name,
      firstname: r.firstname,
      lastname: r.lastname,
      suffixname: r.suffixname,
      schoolid: s.id,
      jersey: r.jersey,
      position: r.position,
      positionid: pos,
      grade: data.gradeMap[1]!,
      gradeid: 1,
      height: r.height,
      weight: r.weight,
      appearance: r.appearance,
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
      pot: r.pot,
      pro: bind(PlayerFactory.proRating(ovr, r.pot, programRating(s), 1), 40, 99),
      personalitytype: r.personalitytype,
      usage: bind(sho - 50, 0, 100),
      homestate: hs['state'] as String,
      hometown: (hs['city'] as String?) ?? '',
      loyalty: r.traits['loyalty'] ?? 50,
      iq: r.traits['iq'] ?? 50,
      discipline: r.traits['discipline'] ?? 50,
      ethic: r.traits['ethic'] ?? 50,
      hype: r.traits['hype'] ?? 50,
      morale: r.traits['morale'] ?? 50,
      clutch: r.traits['clutch'] ?? 50,
      leadership: r.traits['leadership'] ?? 50,
      confidence: r.traits['confidence'] ?? 50,
      stamina: r.traits['stamina'] ?? 50,
      durability: r.traits['durability'] ?? 25,
      onScholarship: walkOn ? 0 : 1,
      natrank: r.natrank,
      posrank: r.posrank,
      staterank: r.stateRank,
    );
  }

  void _commit(Recruit r, School s, {bool walkOn = false}) {
    r.committed = s.id;
    if (walkOn) walkOns.add(r.id);
    r.jersey = recruitJersey(r, s);
    final player = recruitToPlayer(r, s, walkOn: walkOn);
    rosters[s.id]!.add(player);
    final story = pendingRecruitNews.remove(r.id);
    if (story != null) {
      news.add(NewsStory(season: userSeason, week: userWeek, story: story, link: player.id, linktype: 'Player'));
    }
    // the other schools stop spending on him; the user's quota goes back to the budget
    for (final t in targetsOf(r)) {
      if (t.school == userSchoolId) userBudget += t.quota;
      t
        ..quota = 0
        ..bonus = 0;
    }
  }

  /// recruitingUpdatev2: uncommitted recruits (best first) decide - a third of them each week, all in the
  /// last week; then in the last week every school short of two players at a position signs walk-ons.
  void recruitingUpdate() {
    final last = userWeek == recruitingReviewWeek - 1;
    for (final r in uncommittedRecruits..sort((a, b) => a.natrank.compareTo(b.natrank))) {
      if (!last && rng.nextInt(3) < 2) continue;
      if (targetsOf(r).isEmpty && !last) continue;
      final s = getCommittedSchool(r);
      if (s == null) continue;
      if (r.natrank <= 10) {
        _recruitNews(
          'Top-${r.natrank} recruit ${r.name} from ${r.highSchool} (${_state(r)}) commits to ${s.school}.',
          r,
        );
      }
      _commit(r, s);
    }
  }

  /// LoadingRecruitingAdvance: one recruiting week.
  void advanceRecruitingWeek() {
    advanceRecruitingPhase();
    recruitingUpdate();
    if (userWeek == recruitingReviewWeek - 1) userBudget = 0;
    userWeek++;
  }

  /// Signing day (Done): every school short of two players at a position signs walk-ons, the best
  /// uncommitted prospects at the position or, failing that, new unranked ones. In the original this ran
  /// in the last recruiting week; here walk-ons only appear once the class is signed.
  void signWalkOns() {
    for (final s in [...schools]..sort((a, b) => programRating(b).compareTo(programRating(a)))) {
      for (var pos = 1; pos <= 5; pos++) {
        var have =
            rosters[s.id]!.where((p) => p.positionid == pos && p.gradeid > 1).length +
            recruits.where((r) => r.committed == s.id && r.positionid == pos).length;
        while (have < 2) {
          final pool = uncommittedRecruits.where((r) => r.positionid == pos).toList()
            ..sort((a, b) => a.natrank.compareTo(b.natrank));
          final Recruit r;
          if (pool.isNotEmpty) {
            r = pool.first;
          } else {
            r = RecruitFactory(data, rng).createRecruit(_nextPlayerId() + 200000, programRating(s) ~/ 3, pos)
              ..natrank = recruits.length + 1; // unranked: after the class
            recruits.add(r);
          }
          if (s.id == userSchoolId) {
            _recruitNews(
              '${r.position} ${r.name} from ${r.highSchool} (${_state(r)}) has decided to join your '
              'school as a walk-on.',
              r,
            );
          }
          _commit(r, s, walkOn: true);
          have++;
        }
      }
    }
  }

  /// A stand-in for schoolRecruitingClassRating (whose formula is only partly recovered): the summed
  /// composites of the school's commits.
  double recruitingClassRating(int school) =>
      committedTo(school).fold<double>(0, (a, r) => a + RecruitFactory.recruitComposite(r));

  /// coachRecruitingUpdate (week 48 -> 49): computer coaches' recruiting moves with how the class ranked
  /// against the school's prestige rank (weighted by win %, 1 - win % when negative), minus age over 70,
  /// plus 3 for a top-5 class.
  void coachRecruitingUpdate() {
    signWalkOns();
    final byClass = [...schools]..sort((a, b) => recruitingClassRating(b.id).compareTo(recruitingClassRating(a.id)));
    final byPrestige = [...schools]..sort((a, b) => b.prestige.compareTo(a.prestige));
    for (final c in coaches) {
      if (c.userCoach == 1 || c.id == userCoach.id || c.schoolid < 0) continue;
      final s = schoolById[c.schoolid];
      if (s == null) continue;
      final classRank = byClass.indexOf(s) + 1;
      final prestigeRank = byPrestige.indexOf(s);
      final g = s.progw + s.progl;
      final pct = g > 0 ? (s.progw / g * 1000).round() / 1000 : 0.0;
      final f = prestigeRank + 19 >= classRank ? pct : 1.0 - pct;
      final delta =
          ((prestigeRank + 19 - classRank) / 40.0 * f).round() -
          (c.age > 70 ? c.age - 70 : 0) +
          (classRank <= 5 ? 3 : 0);
      c.rec = bind(c.rec + delta, 40, 99);
    }
    userWeek = recruitingReviewWeek + 1;
  }
}
