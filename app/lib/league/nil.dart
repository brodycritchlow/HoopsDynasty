import 'dart:math' as math;

import '../create/schedule_create.dart';
import '../model/recruit.dart';
import '../model/school.dart';
import '../util/helpers.dart';
import 'league.dart';
import 'investments.dart';
import 'midseason.dart';
import 'offseason.dart';
import 'recruiting.dart';

/// A non-conference home game against a much weaker school: the host pays the visitor [guarantee]
/// (thousands of dollars) and both settle it in their next NIL fund.
class BuyGame {
  const BuyGame({required this.week, required this.home, required this.away, required this.guarantee});
  final int week, home, away, guarantee;

  Map<String, dynamic> toJson() => {'week': week, 'home': home, 'away': away, 'guarantee': guarantee};
  factory BuyGame.fromJson(Map<String, dynamic> j) =>
      BuyGame(week: j['week'] as int, home: j['home'] as int, away: j['away'] as int, guarantee: j['guarantee'] as int);
}

/// Where a school's NIL fund came from this offseason (thousands of dollars).
typedef NilIncome = ({int base, int gate, int buyGames, int carry});

/// NIL dollars as the game shows them: $450K, $1.25M.
String nilMoney(int thousands) {
  final sign = thousands < 0 ? '-' : '';
  final k = thousands.abs();
  if (k < 1000) return '$sign\$${k}K';
  final m = k / 1000;
  return '$sign\$${m.toStringAsFixed(m >= 10 ? 1 : 2)}M';
}

int _round5(num v) => (v / 5).round() * 5;

/// NIL (not in the original): every school has a fund of dollars (in thousands) for name-image-likeness
/// offers to recruits. It is refilled at the start of recruiting from the program's size, its season,
/// its home gates and its buy games, plus a quarter of what was left. An offer is paid only if the recruit
/// commits; it multiplies the school's weight in his decision by up to 1 + 1.2 x 2.
extension Nil on League {
  /// A non-conference home game against a school this many prestige points lower is a buy game.
  static const buyGameGap = ScheduleFactory.buyGap;

  /// Weeks (0-based schedule index) whose games can be buy games: the 14 non-conference weeks.
  static const buyGameWeeks = 14;

  /// Share of an unspent fund that carries into the next offseason (only signed recruits are paid, so
  /// a big program never spends all of it).
  static const carryOver = 0.25;

  /// How much an offer at market value multiplies a school's weight (before the rating is squared).
  static const nilWeight = 1.2;

  /// Offers count up to twice the recruit's market value.
  static const maxValueRatio = 2.0;

  /// Only programs this big pay guarantees (a mid-major hosting a weaker school is an ordinary game).
  static const buyHostPrestige = ScheduleFactory.buyHostPrestige;

  bool isBuyGame(School home, School away) =>
      home.conference != away.conference &&
      home.prestige >= buyHostPrestige &&
      home.prestige - away.prestige >= buyGameGap;

  /// The visitor's guarantee: $30K plus $1.5K per prestige point between the schools (~$60K-$135K).
  int buyGuarantee(School home, School away) => _round5(30 + 1.5 * math.max(home.prestige - away.prestige, 0));

  /// Labels this season's buy games (called whenever a schedule is made).
  void recordBuyGames() {
    buyGames.clear();
    for (var week = 0; week < math.min(buyGameWeeks, schedule.length); week++) {
      for (final m in schedule[week]) {
        if (isBuyGame(m.home, m.away) && !isNeutralSite(week + 1, m.home.id, m.away.id)) {
          buyGames.add(BuyGame(week: week, home: m.home.id, away: m.away.id, guarantee: buyGuarantee(m.home, m.away)));
        }
      }
    }
  }

  BuyGame? buyGameOf(int week, int home) => buyGames.where((b) => b.week == week && b.home == home).firstOrNull;

  /// What a booster collective raises for the program: $100K plus up to ~$5.2M with prestige (cubed),
  /// scaled by the season (+2% a win over 15, ±20%/+40%) and the national tournament (+5% a round).
  int nilBase(School s) {
    final p = s.prestige / 100.0;
    final season = 1.0 + bind((s.ssnw - 15) * 0.02, -0.2, 0.4) + tournamentRound(s) * 0.05;
    return _round5((100 + 6000 * p * p * p) * season);
  }

  /// Home gate per regular-season home game: $10K plus up to ~$110K with prestige (squared).
  int nilGatePerGame(School s) {
    final p = s.prestige / 100.0;
    return _round5(10 + 120 * p * p);
  }

  int homeGames(School s) {
    var n = 0;
    for (final w in schedule) {
      for (final m in w) {
        if (m.home.id == s.id) n++;
      }
    }
    return n;
  }

  int buyGameNet(School s) {
    var net = 0;
    for (final b in buyGames) {
      if (b.home == s.id) net -= b.guarantee;
      if (b.away == s.id) net += b.guarantee;
    }
    return net;
  }

  NilIncome nilIncome(School s) => (
    base: nilBase(s),
    gate: homeGames(s) * nilGatePerGame(s),
    buyGames: buyGameNet(s),
    carry: ((nilFund[s.id] ?? 0) * carryOver).round(),
  );

  /// Start of recruiting: every fund gets this season's income plus a quarter of what was left.
  void grantNilFunds() {
    for (final s in schools) {
      final i = nilIncome(s);
      if (s.id == userSchoolId) {
        userNilReport
          ..clear()
          ..addAll({'base': i.base, 'gate': i.gate, 'buyGames': i.buyGames, 'carry': i.carry})
          ..addAll({if (boosterNil > 0) 'boosters': boosterNil});
      }
      nilFund[s.id] = math.max(0, i.base + i.gate + i.buyGames + i.carry + (s.id == userSchoolId ? boosterNil : 0));
    }
  }

  /// A recruit's NIL market value: about $1.2M for the best prospect, $500K around #50, $20K at the
  /// bottom of a full class (ranks are scaled to a 768-recruit class).
  int nilValue(Recruit r) {
    // the high-school class's size (transfers ranked in don't dilute the scale)
    final n = math.max(recruits.where((x) => !x.isTransfer).length, 1);
    final x = r.natrank / n * 768;
    return _round5(20 + 1180 * math.exp(-x / 55));
  }

  /// The multiplier an offer gives a school when the recruit decides.
  double nilMultiplier(Recruit r, int offer) {
    if (offer <= 0) return 1.0;
    final ratio = math.min(offer / nilValue(r), maxValueRatio);
    return 1.0 + nilWeight * ratio;
  }

  /// The user's offers on recruits still deciding.
  int userNilOutstanding({int? except}) {
    var sum = 0;
    for (final r in recruits) {
      if (r.isCommitted || r.id == except) continue;
      final t = target(r, userSchoolId);
      if (t != null) sum += t.nil;
    }
    return sum;
  }

  /// What the user can still offer.
  int get userNilAvailable => math.max(0, (nilFund[userSchoolId] ?? 0) - userNilOutstanding());

  /// The most the user can offer [r]: what is free plus his current offer, at most twice his value.
  int userNilMax(Recruit r) {
    final current = target(r, userSchoolId)?.nil ?? 0;
    return math.min(userNilAvailable + current, (nilValue(r) * maxValueRatio).round());
  }

  /// The user's NIL offer to [r] (rounded to $5K, limited by the fund).
  void setUserNil(Recruit r, int offer) {
    var t = target(r, userSchoolId);
    if (t == null) {
      t = Target(school: userSchoolId, recruit: r.id, bonus: schoolRecruitingBonus(userSchool, r));
      targets.putIfAbsent(r.id, () => []).add(t);
    }
    t.nil = bind(_round5(offer), 0, userNilMax(r));
    if (t.nil > 0) userRecruited.add(r.id);
  }

  /// Computer schools offer NIL to their targets like they spend points: by score, over-offering 1.5x
  /// the fund (only commits are paid), at most 1.5x the recruit's value each.
  void allocateNilOffers(Map<int, List<Recruit>> targetsOfSchool, int Function(School, Recruit) score) {
    for (final s in schools) {
      if (s.id == userSchoolId) continue;
      final list = targetsOfSchool[s.id]!;
      if (list.isEmpty) continue;
      final pool = (nilFund[s.id] ?? 0) * 1.5;
      final scores = {for (final r in list) r.id: score(s, r)};
      final sum = math.max(scores.values.fold<int>(0, (a, b) => a + b), 1);
      for (final r in list) {
        final t = target(r, s.id);
        if (t == null) continue;
        t.nil = _round5(math.min(scores[r.id]! / sum * pool, nilValue(r) * 1.5));
      }
    }
  }

  /// newSeason: deals of players who have left are dropped.
  void pruneNilDeals() {
    final active = {
      for (final roster in rosters.values)
        for (final p in roster) p.id,
    };
    nilDeals.removeWhere((id, _) => !active.contains(id));
  }

  /// The recruit signs: his school pays the offer (a computer school as far as its fund goes).
  void payNil(Recruit r, School s, int playerId) {
    final offer = target(r, s.id)?.nil ?? 0;
    if (offer <= 0) return;
    final fund = nilFund[s.id] ?? 0;
    final paid = s.id == userSchoolId ? offer : math.min(offer, fund);
    nilFund[s.id] = math.max(0, fund - paid);
    if (paid > 0) nilDeals[playerId] = paid;
  }
}
