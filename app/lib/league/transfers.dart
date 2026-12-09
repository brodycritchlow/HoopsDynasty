import 'dart:math' as math;

import '../create/player_create.dart';
import '../create/recruit_create.dart';
import '../model/player.dart';
import '../model/recruit.dart';
import '../model/school.dart';
import '../util/app_log.dart';
import '../util/helpers.dart';
import 'history.dart';
import 'league.dart';
import 'nil.dart';
import 'recruiting.dart';

/// A returning player at risk of leaving (the Retention screen): his NIL [ask] over his [current] deal
/// (thousands of dollars), his chance (percent) of entering the portal unpaid ([risk]) and paid
/// ([paidRisk]), and why. [paid] is the user's decision (null: undecided).
class NilAsk {
  NilAsk({
    required this.player,
    required this.ask,
    required this.current,
    required this.risk,
    required this.paidRisk,
    required this.reason,
    this.paid,
  });
  final int player, ask, current, risk, paidRisk;

  /// 'nil' (wants a bigger NIL deal), 'noNil' (was never paid), 'minutes' (wants playing time).
  final String reason;
  bool? paid;

  /// What paying costs: the raise over his current deal.
  int get raise => math.max(ask - current, 0);

  Map<String, dynamic> toJson() => {
    'player': player,
    'ask': ask,
    'current': current,
    'risk': risk,
    'paidRisk': paidRisk,
    'reason': reason,
    if (paid != null) 'paid': paid,
  };
  factory NilAsk.fromJson(Map<String, dynamic> j) => NilAsk(
    player: j['player'] as int,
    ask: j['ask'] as int,
    current: j['current'] as int,
    risk: j['risk'] as int,
    paidRisk: (j['paidRisk'] as int?) ?? 0,
    reason: (j['reason'] as String?) ?? 'nil',
    paid: j['paid'] as bool?,
  );
}

int _round5(num v) => (v / 5).round() * 5;

/// Player retention and transfers (not in the original). After the draft and graduation every returning
/// scholarship player may enter the transfer portal: mostly for playing time, more if he is underpaid or
/// got no NIL at all, less with loyalty, winning or a year left. Calibrated to Division I, where ~2,000
/// players (5-6 a team) enter each year. The user sees everyone at real risk on the Retention screen and
/// can pay NIL to keep them (it cuts the risk, it doesn't remove it); computer schools pay what their
/// funds allow. The players who leave join the recruiting class as transfers (TR), recruited with points
/// and NIL like anyone; one nobody signs goes back to his school on signing day.
extension Transfers on League {
  /// Computer schools spend at most this share of their fund on keeping players.
  static const aiRetentionShare = 0.4;

  /// A player asks for more NIL once his value is this much above his deal (and at least $50K).
  static const askMargin = 1.2;
  static const minAsk = 50;

  /// The user sees players with at least this risk (or an NIL ask) on the Retention screen.
  static const showRisk = 25;

  /// Transfer recruits' ids: the player's id plus this.
  static const transferIdBase = 900000;

  /// The base of [transferRisk], calibrated so ~5 players a team enter the portal (Division I: ~2,000 of
  /// ~360 teams a year).
  static const baseRisk = 48;

  bool get inRetention => offseasonStep == 'retention';

  Player? playerById(int id) {
    for (final roster in rosters.values) {
      for (final p in roster) {
        if (p.id == id) return p;
      }
    }
    return portalPlayers[id];
  }

  /// Returning scholarship players by NIL value: about $1.2M for the best player in the country, $800K
  /// at #100, $160K at #500 (ranked by overall, potential breaking ties).
  Map<int, int> playerValues() {
    final all = [
      for (final roster in rosters.values)
        for (final p in roster)
          if (p.onScholarship == 1) p,
    ]..sort((a, b) => b.overall != a.overall ? b.overall.compareTo(a.overall) : b.pot.compareTo(a.pot));
    final n = math.max(all.length, 1);
    return {for (var i = 0; i < all.length; i++) all[i].id: _round5(20 + 1180 * math.exp(-((i + 1) / n * 768) / 55))};
  }

  /// His depth at his position on his school (1 = the best).
  int depthOf(Player p) {
    final atPos = rosters[p.schoolid]!.where((o) => o.positionid == p.positionid).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    return atPos.indexOf(p) + 1;
  }

  /// His chance (percent) of entering the portal: [baseRisk] + 22 behind the top two at his position
  /// (+10 more behind the top three) + 12 with no NIL deal at all + up to 12 for how far his deal is
  /// below his value, minus loyalty (±10), the team's wins (±8) and 8 for a senior-to-be. Paid his ask,
  /// the NIL terms go and the rest is cut to 60%. 2..90.
  int transferRisk(Player p, {required int ask, required int current, bool paid = false}) {
    final s = schoolById[p.schoolid]!;
    final depth = depthOf(p);
    final money = paid ? 0 : (current <= 0 ? 12 : 0) + (12 * math.min((ask - current) / math.max(ask, 1), 1.0)).round();
    var risk =
        baseRisk +
        (depth > 2 ? 22 : 0) +
        (depth > 3 ? 10 : 0) +
        money -
        ((p.loyalty - 50) / 5).round() -
        bind((s.ssnw - 17) * 0.6, -8, 8).round() -
        (p.gradeid >= 4 ? 8 : 0);
    if (paid) risk = (risk * 0.6).round();
    return bind(risk, 2, 90).toInt();
  }

  /// After graduation and the draft: the funds are refilled; computer schools pay their most valuable
  /// players' asks while 40% of the fund lasts and their players roll for the portal; the user's players
  /// at risk go to the Retention screen.
  void startRetention() {
    grantNilFunds();
    nilAsks.clear();
    userTransfersOut.clear();
    coachFollowers.clear();
    final values = playerValues();
    final lastSeasons = _lastSeasons();
    final byId = {
      for (final roster in rosters.values)
        for (final p in roster) p.id: p,
    };
    for (final s in schools) {
      final asks = <NilAsk>[];
      for (final p in [...rosters[s.id]!]) {
        if (p.onScholarship != 1) continue;
        final value = values[p.id] ?? 0;
        final current = nilDeals[p.id] ?? 0;
        final asking = value >= minAsk && value > current * askMargin;
        final ask = asking ? value : math.max(value, current + 25);
        final risk = transferRisk(p, ask: ask, current: current);
        final reason = depthOf(p) > 2 && !asking ? 'minutes' : (current <= 0 ? 'noNil' : 'nil');
        final a = NilAsk(
          player: p.id,
          ask: ask,
          current: current,
          risk: risk,
          paidRisk: transferRisk(p, ask: ask, current: current, paid: true),
          reason: reason,
        );
        if (s.id == userSchoolId) {
          if (asking || risk >= showRisk) nilAsks.add(a);
        } else {
          asks.add(a);
        }
      }
      if (s.id == userSchoolId) continue;
      // computer schools: pay the most valuable asks first, then everyone rolls
      asks.sort((a, b) => b.ask.compareTo(a.ask));
      var budget = ((nilFund[s.id] ?? 0) * aiRetentionShare).round();
      for (final a in asks) {
        if (a.ask >= minAsk && a.raise <= budget && a.risk >= 10) {
          budget -= a.raise;
          nilFund[s.id] = math.max(0, (nilFund[s.id] ?? 0) - a.raise);
          nilDeals[a.player] = a.ask;
          a.paid = true;
        }
      }
      final followers = s.id == userFormerSchoolId ? _rollFollowers(s, lastSeasons) : const <int>{};
      for (final a in asks) {
        if (followers.contains(a.player)) continue;
        if (rng.nextInt(100) < (a.paid == true ? a.paidRisk : a.risk)) {
          enterPortal(byId[a.player]!, lastSeasons: lastSeasons);
        }
      }
    }
    userFormerSchoolId = -1;
    nilAsks.sort((a, b) => b.risk.compareTo(a.risk));
    offseasonStep = 'retention';
    appLog.game(
      'Retention opened: ${nilAsks.length} of your players at risk '
      '(${nilAsks.where((a) => a.ask >= minAsk).length} asking for NIL), ${portalPlayers.length} in the portal',
    );
  }

  /// The interest bonus a follower has in the user's school (recruitInterestInSchool's scale, where a
  /// recruit's whole interest is about 5-10).
  static const followInterest = 4.0;

  /// His chance (percent) of following the user from [old] to the user's new school: 10, + a third of
  /// the prestige gained by the move, + 5 for a starter, − 5 for a senior-to-be; 3..30 (about one or two
  /// players a move).
  int followChance(Player p, School old) {
    final gain = (userSchool.prestige - old.prestige) / 3;
    final chance = 10 + gain + (depthOf(p) <= 2 ? 5 : 0) - (p.gradeid >= 4 ? 5 : 0);
    return bind(chance.round(), 3, 30).toInt();
  }

  /// The user left [old] for another job: some of the players he coached there enter the portal wanting
  /// to follow him. They are told to the user, like more his new school, and must still be recruited.
  /// Returns their player ids.
  Set<int> _rollFollowers(School old, Map<int, PlayerSeason> lastSeasons) {
    final ids = <int>{};
    for (final p in [...rosters[old.id]!]) {
      if (p.onScholarship != 1 || rng.nextInt(100) >= followChance(p, old)) continue;
      enterPortal(p, lastSeasons: lastSeasons);
      ids.add(p.id);
      coachFollowers.add(transferIdBase + p.id);
      _notifyUser(
        '${p.position} ${p.name} entered the transfer portal from ${old.school} and wants to follow you to '
        '${userSchool.school}. You still have to recruit him.',
        p.id,
      );
    }
    return ids;
  }

  /// Where a player who left the user's school stands: in the portal, committed (to whom), back home,
  /// or gone from the game.
  String transferOutStatus(int playerId) {
    for (final r in recruits) {
      if (r.transferPlayer != playerId) continue;
      if (!r.isCommitted) return 'In the portal';
      if (r.committed == userSchoolId) return 'Coming back';
      return 'Committed to ${schoolById[r.committed]!.school}';
    }
    if (rosters[userSchoolId]!.any((p) => p.id == playerId)) return 'Returned';
    final p = playerById(playerId);
    if (p != null && p.schoolid != userSchoolId) return 'At ${schoolById[p.schoolid]?.school ?? 'another school'}';
    return 'Left the program';
  }

  /// The user pays (or stops paying) a player's ask; refused when the fund can't cover it.
  bool setUserRetention(NilAsk a, bool pay) {
    final fund = nilFund[userSchoolId] ?? 0;
    if (pay && a.paid != true) {
      if (a.raise > fund) return false;
      nilFund[userSchoolId] = fund - a.raise;
    } else if (!pay && a.paid == true) {
      nilFund[userSchoolId] = fund + a.raise;
    }
    a.paid = pay;
    return true;
  }

  /// Retention ends: the user's players roll (paid or not; the ones not listed at their own low risk),
  /// and the leavers join the recruiting class.
  void finishRetention() {
    final listed = {for (final a in nilAsks) a.player: a};
    final values = playerValues();
    for (final p in [...rosters[userSchoolId]!]) {
      if (p.onScholarship != 1) continue;
      final a = listed[p.id];
      final int risk;
      if (a != null) {
        if (a.paid == true) nilDeals[p.id] = a.ask;
        risk = a.paid == true ? a.paidRisk : a.risk;
      } else {
        final current = nilDeals[p.id] ?? 0;
        risk = transferRisk(p, ask: math.max(values[p.id] ?? 0, current), current: current);
      }
      if (rng.nextInt(100) < risk) {
        enterPortal(p);
        userTransfersOut.add(p.id);
        _notifyUser('${p.position} ${p.name} entered the transfer portal.', p.id);
      }
    }
    appLog.game(
      'Retention closed: ${nilAsks.where((a) => a.paid == true).length} paid; '
      '${userTransfersOut.isEmpty ? 'nobody left' : 'left: ${[for (final id in userTransfersOut) ?portalPlayers[id]?.name].join(', ')}'}',
    );
    nilAsks.clear();
    offseasonStep = null;
    transferSummaryPending = true;
  }

  /// Each player's latest history row (one pass over the history, which grows every season).
  Map<int, PlayerSeason> _lastSeasons() => {for (final h in playerHistory) h.player: h};

  /// A player leaves his roster for the portal and joins this year's class as a transfer recruit.
  /// [lastSeasons]: [_lastSeasons], when many players enter at once.
  void enterPortal(Player p, {Map<int, PlayerSeason>? lastSeasons}) {
    final from = schoolById[p.schoolid]!;
    rosters[from.id]!.remove(p);
    portalPlayers[p.id] = p;
    PlayerSeason? last;
    if (lastSeasons != null) {
      last = lastSeasons[p.id];
    } else {
      for (final h in playerHistory) {
        if (h.player == p.id) last = h;
      }
    }
    double per(String k) => last == null || last['g'] == 0 ? 0 : (last[k] / last['g'] * 10).round() / 10;
    final r =
        Recruit(
            id: transferIdBase + p.id,
            firstname: p.firstname,
            lastname: p.lastname,
            suffixname: p.suffixname,
            highSchool: from.school,
            highSchoolId: _highSchoolIn(p.homestate),
            schoolcolor: from.primaryColor,
            jersey: p.jersey,
            position: p.position,
            positionid: p.positionid,
            height: p.height,
            weight: p.weight,
            appearance: p.appearance,
            archetype: p.archetype,
            overall: p.overall,
            offense: p.offense,
            defense: p.defense,
            sho: p.sho,
            ins: p.ins,
            mid: p.mid,
            tpt: p.tpt,
            drb: p.drb,
            pas: p.pas,
            reb: p.reb,
            ped: p.ped,
            ind: p.ind,
            stl: p.stl,
            blk: p.blk,
            pot: p.pot,
            ppg: per('p'),
            apg: per('a'),
            rpg: per('r'),
            spg: per('s'),
            bpg: per('b'),
            personalitytype: p.personalitytype,
            traits: {
              'loyalty': p.loyalty,
              'iq': p.iq,
              'discipline': p.discipline,
              'ethic': p.ethic,
              'hype': p.hype,
              'morale': p.morale,
              'clutch': p.clutch,
              'leadership': p.leadership,
              'confidence': p.confidence,
              'stamina': p.stamina,
              'durability': p.durability,
            },
          )
          ..transferPlayer = p.id
          ..transferFrom = from.id;
    recruits.add(r);
  }

  /// A high school in [state] (the recruiting formulas read the recruit's state from it).
  int _highSchoolIn(String state) {
    for (var i = 0; i < data.highSchoolList.length; i++) {
      if (data.highSchoolList[i]['state'] == state) return i;
    }
    return 0;
  }

  /// The class with the transfers ranked in by composite (national, position and state ranks).
  void rankClassWithTransfers() {
    final sorted = [...recruits]
      ..sort((a, b) => RecruitFactory.recruitComposite(b).compareTo(RecruitFactory.recruitComposite(a)));
    RecruitFactory(data, rng).createRecruitingRankings(sorted);
    RecruitFactory.rateTransfers(recruits);
  }

  /// A transfer commits: the player himself joins the school (jersey changed only if taken).
  Player joinFromPortal(Recruit r, School to) {
    final p = portalPlayers.remove(r.transferPlayer)!;
    final taken = [for (final o in rosters[to.id]!) int.tryParse(o.jersey) ?? -1];
    if (taken.contains(int.tryParse(p.jersey) ?? -1)) {
      p.jersey = '${PlayerFactory(data, rng).getJerseyNumber(p.positionid, taken)}';
    }
    r.jersey = p.jersey;
    p
      ..schoolid = to.id
      ..onScholarship = 1;
    rosters[to.id]!.add(p);
    if (r.transferFrom == userSchoolId) {
      _notifyUser(
        to.id == userSchoolId
            ? '${p.position} ${p.name} is coming back from the transfer portal.'
            : '${p.position} ${p.name} transferred to ${to.school}.',
        p.id,
      );
    }
    return p;
  }

  /// Signing day: transfers nobody signed go back to their schools (and leave the class).
  void returnUnsignedTransfers() {
    for (final r in [...recruits]) {
      if (!r.isTransfer || r.isCommitted) continue;
      final p = portalPlayers.remove(r.transferPlayer);
      recruits.remove(r);
      targets.remove(r.id);
      if (p == null) continue;
      final home = schoolById[r.transferFrom]!;
      if (scholarshipsUsed(home) >= 13) {
        // his scholarship went to someone else: he leaves college basketball
        formerPlayers[p.id] = p;
        if (home.id == userSchoolId) {
          _notifyUser('${p.position} ${p.name} found no new school and left the program.', p.id);
        }
        continue;
      }
      rosters[home.id]!.add(p);
      if (home.id == userSchoolId) {
        _notifyUser('${p.position} ${p.name} found no new school and returns from the transfer portal.', p.id);
      }
    }
  }

  NewsStory _story(String text, int player) =>
      NewsStory(season: userSeason, week: userWeek, story: text, link: player, linktype: 'Player');

  /// News about one of the user's (former) players, in the Notifications dropdown too, and the log.
  void _notifyUser(String text, int player) {
    news.add(_story(text, player));
    notifications.add(news.length - 1);
    appLog.game(text);
  }

  /// Recruiting starts: retention closes, the transfers are ranked into the class, then the targets and
  /// budgets are built.
  void startRecruiting() {
    if (inRetention) finishRetention();
    ensureRecruitingClass();
    rankClassWithTransfers();
    buildSchoolTargets();
    userWeek = Recruiting.recruitingWeek;
  }
}
