import 'dart:math' as math;

import '../model/coach.dart';
import '../model/player.dart';
import '../model/school.dart';
import '../util/helpers.dart';

/// Stat keys of a player's / team's box score (gameEngine builds these maps with zeros).
/// One shared, read-only all-zero player line: the box of anyone who didn't play, in loaded games and in
/// past seasons' games of other schools (League.compactGames), instead of thousands of equal maps.
final Map<String, num> zeroBox = Map.unmodifiable({for (final k in boxKeys) k: 0});

const boxKeys = [
  'points',
  'assists',
  'offensiveRebounds',
  'defensiveRebounds',
  'rebounds',
  'steals',
  'blocks',
  'turnovers',
  'fouls',
  'minutes',
  'fgm',
  'fga',
  'tpm',
  'tpa',
  'ftm',
  'fta',
];

class FeedEvent {
  FeedEvent(
    this.half,
    this.time,
    this.homeScore,
    this.awayScore,
    this.school,
    this.event, {
    this.boxScore,
    this.schoolStats,
  });
  final int half; // period: 1, 2, then 3+ for overtimes
  final int time; // seconds left in the period
  final int homeScore, awayScore;
  final int school; // school id the event belongs to, -1 for neutral events
  final String event;
  final Map<int, Map<String, num>>? boxScore; // live games only
  final Map<int, Map<String, num>>? schoolStats; // live games only
}

class GameResult {
  GameResult({
    required this.home,
    required this.away,
    required this.homeScore,
    required this.awayScore,
    required this.homeBox,
    required this.awayBox,
    required this.homeRoster,
    required this.awayRoster,
    required this.playerBox,
    required this.feed,
    required this.overtimes,
  });
  final School home, away;
  final int homeScore, awayScore;
  final Map<String, num> homeBox, awayBox;
  final List<Player> homeRoster, awayRoster;
  final Map<int, Map<String, num>> playerBox;

  /// Emptied once the game is old news for anyone but the user (League.compactGames), as saves drop it.
  List<FeedEvent> feed;
  final int overtimes;

  /// Live playback needs a full box-score snapshot per event. The archive only needs the text and
  /// running score, so release those snapshots as soon as the viewer closes.
  void releaseLiveSnapshots() {
    if (!feed.any((e) => e.boxScore != null || e.schoolStats != null)) return;
    feed = [for (final e in feed) FeedEvent(e.half, e.time, e.homeScore, e.awayScore, e.school, e.event)];
  }

  bool get homeWon => homeScore > awayScore;
  School get winner => homeWon ? home : away;
  School get loser => homeWon ? away : home;
}

typedef _Poss = ({School off, School def, bool stop});

/// Port of `gameEngine` (package:campus_dynasty/game.dart @ 0x2f4a00) and its closures.
///
/// Constants are the real (un-tagged) values, checked against the arm64 code; the original's
/// quirks are kept on purpose (e.g. both clock bonuses are read from the offense's tactics map,
/// steal weights use stl-30 when totalling but stl-25 when picking).
class GameEngine {
  GameEngine(this.rng, {required this.userWeek, required this.momentum});

  final Rng rng;
  final int userWeek;
  final double Function(School) momentum;

  late School _home, _away;
  late Map<int, Map<String, num>> playerBox;
  late Map<int, Map<int, Player>> lineups;
  late Map<int, Map<String, num>> teamOffense;
  late Map<int, Map<String, num>> teamDefense;
  late Map<int, int> score;
  late Map<int, int> teamFouls; // per half (ctx[17])
  late Map<int, Map<String, num>> teamBox;
  late List<Player> _homeRoster, _awayRoster;
  late List<FeedEvent> _feed;
  int clock = 1200;
  int period = 1;
  int overtimes = 0;
  int skillGapWeight = 4;
  bool _live = false;

  GameResult play(
    School home,
    School away,
    Coach homeCoach,
    Coach awayCoach,
    List<Player> homeRoster,
    List<Player> awayRoster, {
    int awaySeed = 0,
    int homeSeed = 0,
    bool live = false,
    bool neutral = false,
  }) {
    _home = home;
    _away = away;
    _homeRoster = homeRoster;
    _awayRoster = awayRoster;
    _live = live;
    _feed = [];
    playerBox = {
      for (final p in [...homeRoster, ...awayRoster]) p.id: {for (final k in boxKeys) k: 0},
    };
    lineups = {home.id: _startingFive(homeRoster), away.id: _startingFive(awayRoster)};

    // ---- team ratings (coach off/def, seeds, home court, momentum)
    final seedDiff = awaySeed - homeSeed;
    num weekDiv() => userWeek <= 34 ? 4 : (userWeek <= 37 ? 0.5 : 1.5);
    // home court: games not on a neutral floor (mid-season tournaments and the postseason are, except the
    // NIT's early rounds at the better seed's gym)
    final homeCourt = !neutral ? 3 : 0;
    double homeOff =
        0.5 * (0.5 * (homeCoach.off - awayCoach.def) + seedDiff / weekDiv()) + homeCourt + 0.5 * momentum(home);
    double homeDef =
        (0.5 * (0.5 * (homeCoach.def - awayCoach.off) + seedDiff / weekDiv())).round() +
        homeCourt +
        0.5 * momentum(home);
    double awayOff =
        (0.5 * (0.5 * (awayCoach.off - homeCoach.def) + -seedDiff / weekDiv())).round() -
        homeCourt +
        0.5 * momentum(away);
    double awayDef =
        (0.5 * (0.5 * (awayCoach.def - homeCoach.off) + -seedDiff / weekDiv())).round() -
        homeCourt +
        0.5 * momentum(away);
    if (seedDiff >= 9) {
      final f = awaySeed / 8.0;
      homeOff *= f;
      homeDef *= f;
      awayOff *= f;
      awayDef *= f;
    }
    teamOffense = {
      home.id: {'offense': homeOff.round(), 'defense': homeDef.round()},
      away.id: {'offense': awayOff.round(), 'defense': awayDef.round()},
    };
    score = {home.id: 0, away.id: 0};
    teamFouls = {home.id: 0, away.id: 0};
    teamBox = {
      home.id: {
        for (final k in boxKeys)
          if (k != 'minutes') k: 0,
      },
      away.id: {
        for (final k in boxKeys)
          if (k != 'minutes') k: 0,
      },
    };
    teamDefense = {home.id: _tactics(homeCoach, handler: 150), away.id: _tactics(awayCoach, handler: 250)};
    clock = 1200;
    period = 1;
    overtimes = 0;
    skillGapWeight = 4;

    _game();

    return GameResult(
      home: home,
      away: away,
      homeScore: score[home.id]!,
      awayScore: score[away.id]!,
      homeBox: teamBox[home.id]!,
      awayBox: teamBox[away.id]!,
      homeRoster: homeRoster,
      awayRoster: awayRoster,
      playerBox: playerBox,
      feed: _feed,
      overtimes: overtimes,
    );
  }

  Map<int, Player> _startingFive(List<Player> roster) {
    Player slot(int k) => roster.firstWhere(
      (p) => p.role == k && p.lineup == 1,
      orElse: () => roster.firstWhere(
        (p) => p.role == k,
        orElse: () => roster.firstWhere((p) => p.positionid == k, orElse: () => roster.first),
      ),
    );
    return {for (var k = 1; k <= 5; k++) k: slot(k)};
  }

  /// teamDefense entry built from one coach's schemes. The home map uses +-150 for 'handler',
  /// the away map +-250 (as in the original).
  Map<String, num> _tactics(Coach c, {required int handler}) {
    final o = c.offensiveScheme, d = c.defensiveScheme;
    return {
      'handler': o == 2 ? -handler : (o == 3 ? handler : 0),
      'assister': o == 2 ? 6.5 : (o == 3 ? 5.5 : 6),
      'schoolRebound': o == 2 ? -10 : (o == 3 ? 10 : 0),
      'offensiveClockBonus': o == 4 ? 1 : (o == 5 ? -1 : 0),
      'defensiveClockBonus': d == 2 ? 1 : (d == 4 ? -1 : 0),
      'ins': o == 2 ? -2 : (o == 3 ? 2 : (o == 4 ? 5 : (o == 5 ? -5 : 0))),
      'mid': o == 2 ? 4 : (o == 3 ? -4 : 0),
      'tpt': o == 2 ? -2 : (o == 3 ? 2 : (o == 4 ? -5 : (o == 5 ? 5 : 0))),
      'defins': d == 2 ? -20 : (d == 3 ? 20 : (d == 4 ? 10 : 0)),
      'defmid': d == 5 ? -20 : 0,
      'deftpt': d == 2 ? 20 : (d == 3 ? -20 : 0),
      'stl': d == 4 ? 20 : 0,
      'bcf': d == 4 ? 20 : 0,
      'defstar': d == 5 ? -30 : 0,
      'defnonstar': d == 5 ? 20 : 0,
    };
  }

  // ---------------------------------------------------------------------------------- game flow

  void _game() {
    score = {_home.id: 0, _away.id: 0};
    teamFouls = {_home.id: 0, _away.id: 0};
    period = 1;
    clock = 1200;
    final jump = rng.randomFromList([_home, _away])!;
    final other = jump.id == _home.id ? _away : _home;
    _addFeed('Jump Ball won by ${jump.school}.', jump.id);
    _runPeriod(jump, other);
    _addFeed('End of Half.', -1);
    teamFouls = {_home.id: 0, _away.id: 0};
    clock = 1200;
    period = 2;
    _addFeed('Possession to ${other.school}.', other.id);
    _runPeriod(other, jump);
    _addFeed('End of Half.', -1);
    while (score[_home.id] == score[_away.id]) {
      _overtime();
    }
  }

  void _overtime() {
    period++;
    overtimes++;
    clock = 300;
    final jump = rng.randomFromList([_home, _away])!;
    final other = jump.id == _home.id ? _away : _home;
    _addFeed('Jump Ball won by ${jump.school}.', jump.id);
    _runPeriod(jump, other);
    _addFeed('End of Period.', -1);
  }

  /// The original `play` recurses into the next possession; this loop is the same control flow.
  void _runPeriod(School first, School second) {
    _Poss? next;
    while (clock > 0) {
      final p = next ?? (off: first, def: second, stop: false);
      next = _play(p.off, p.def, stop: p.stop);
    }
  }

  void _addFeed(String s, int school) {
    Map<int, Map<String, num>>? copy(Map<int, Map<String, num>> m) =>
        _live ? {for (final e in m.entries) e.key: Map<String, num>.from(e.value)} : null;
    _feed.add(
      FeedEvent(
        period,
        clock,
        score[_home.id]!,
        score[_away.id]!,
        school,
        s,
        boxScore: copy(playerBox),
        schoolStats: copy(teamBox),
      ),
    );
  }

  void _addMinutes(num n) {
    for (final id in [_home.id, _away.id]) {
      for (final p in lineups[id]!.values) {
        playerBox[p.id]!['minutes'] = playerBox[p.id]!['minutes']! + n / 60.0;
      }
    }
  }

  void _increaseScore(int n, School school, Player player) {
    playerBox[player.id]!['points'] = playerBox[player.id]!['points']! + n;
    teamBox[school.id]!['points'] = teamBox[school.id]!['points']! + n;
    score[school.id] = score[school.id]! + n;
  }

  void _incP(Player p, String k, [num by = 1]) => playerBox[p.id]![k] = playerBox[p.id]![k]! + by;
  void _incT(int schoolId, String k, [num by = 1]) => teamBox[schoolId]![k] = teamBox[schoolId]![k]! + by;

  int _useClock(int t) {
    final used = math.min(t, clock);
    clock -= used;
    _addMinutes(used);
    return used;
  }

  static const _shotName = {'tpt': 'Three-Point Jumper', 'mid': 'Jumper', 'ins': 'Layup'};

  _Poss? _play(School off, School def, {bool stop = false}) {
    if (stop) _substitutions();
    final diff = (score[off.id]! - score[def.id]!).abs();

    // trailing defense intentionally fouls late in the second half
    var foulTrailing = false;
    if (score[def.id]! < score[off.id]!) {
      final reach = math.pow(clock.toDouble(), 0.5).ceil();
      if (score[def.id]! + reach >= score[off.id]!) {
        if (clock <= 60 && !(diff <= 3 && clock > 30)) foulTrailing = period > 1;
      }
    }
    final garbage = (diff >= 15 && clock < 120) || (diff >= 10 && clock < 40);
    final hurry = (diff <= 10 && clock < 120) || (diff < 10 && clock < 40) || foulTrailing;

    final runOut =
        clock <= 0 ||
        (clock < 5 && diff > 7 && period > 1) ||
        (diff > 7 && clock <= 30 && score[off.id]! > score[def.id]! && period > 1);
    if (runOut) {
      _addMinutes(clock);
      clock = 0;
      return null;
    }

    final tOff = teamDefense[off.id]!;
    int possession;
    if (hurry) {
      possession = rng.nextInt(3) + rng.nextInt(3) + 1;
    } else {
      final span = (5 + tOff['offensiveClockBonus']! + tOff['defensiveClockBonus']!).toInt();
      possession = rng.nextInt(span) + rng.nextInt(span) + 3;
    }
    _useClock(possession);

    skillGapWeight = math.max((4.0 - diff / 5.0).round(), 1);
    final handler = _getPlayerByPlay(off, 'handler', weighted: true);
    final stealer = _getSchoolSteal(def) ? lineups[def.id]![handler.role]! : _getPlayerByPlay(def, 'stealer');
    final stl = _matchup(handler, stealer, 'stl');
    final stealCredited = rng.nextInt(2) == 1 ? stl : false;
    if (stl) {
      _incP(handler, 'turnovers');
      _incT(off.id, 'turnovers');
      _addFeed('${handler.name} Turnover.', off.id);
      if (stealCredited) {
        _incP(stealer, 'steals');
        _incT(def.id, 'steals');
        _addFeed('${stealer.name} Steal.', def.id);
        return (off: def, def: off, stop: false);
      }
      return (off: def, def: off, stop: true);
    }

    final bcf = _matchup(handler, stealer, 'bcf');
    if ((bcf && !garbage) || foulTrailing) {
      return _nonShootingFoul(off, def, handler);
    }

    // ---- shot
    final span = (6 + tOff['offensiveClockBonus']! + tOff['defensiveClockBonus']!).toInt();
    _useClock(rng.nextInt(span) + rng.nextInt(span) + 6);
    final shooter = _getPlayerByPlay(off, 'shooter');
    final defender = lineups[def.id]![shooter.role]!;
    final choice = _getPlayerShotChoice(shooter, defender);
    final blk = _matchup(shooter, defender, 'blk');
    final make = _matchup(shooter, defender, choice);
    bool made;
    if (blk) {
      _incP(defender, 'blocks');
      _incT(def.id, 'blocks');
      made = false;
    } else {
      made = make;
    }
    final m = made ? 1 : 0;
    _incP(shooter, 'fga');
    _incP(shooter, 'fgm', m);
    if (choice == 'tpt') {
      _incP(shooter, 'tpa');
      _incP(shooter, 'tpm', m);
    }
    _incT(off.id, 'fga');
    _incT(off.id, 'fgm', m);
    if (choice == 'tpt') {
      _incT(off.id, 'tpa');
      _incT(off.id, 'tpm', m);
    }
    _increaseScore(made ? (choice == 'tpt' ? 3 : 2) : 0, off, shooter);

    if (made) {
      final assist = _getAssistPlayer(off, shooter);
      if (assist != null) {
        _incP(assist, 'assists');
        _incT(off.id, 'assists');
        _addFeed('${shooter.name} made ${_shotName[choice]}. Assisted by ${assist.name}.', off.id);
      } else {
        _addFeed('${shooter.name} made ${_shotName[choice]}.', off.id);
      }
      final andOneRoll = _matchup(shooter, defender, const {'tpt': 'tpa', 'mid': 'mra', 'ins': 'ina'}[choice]!);
      final lead = score[off.id]! - score[def.id]!;
      final andOne = andOneRoll && lead > 0 && lead < 5 && clock < 10;
      if (andOne) {
        _addFeed('Foul on ${defender.name} (${playerBox[defender.id]!['fouls']}).', def.id);
        _substitutions();
        _incP(defender, 'fouls');
        _incT(def.id, 'fouls');
        teamFouls[def.id] = teamFouls[def.id]! + 1;
        // (_getFreeThrowResult counts the attempt; the lifted code counted a miss two more times)
        final ft = _getFreeThrowResult(off, shooter);
        if (!ft && clock > 0) {
          _addFeed('${shooter.name} missed Free Throw.', off.id);
          return _rebound(off, def);
        }
        if (ft) {
          _addFeed('${shooter.name} made Free Throw.', off.id);
          return (off: def, def: off, stop: true);
        }
        return null;
      }
      return (off: def, def: off, stop: false);
    }

    _addFeed('${shooter.name} missed ${_shotName[choice]}.', off.id);
    if (blk) _addFeed('${defender.name} Block.', def.id);
    final foulRoll = _matchup(shooter, defender, const {'tpt': 'tpf', 'mid': 'mrf', 'ins': 'inf'}[choice]!);
    if (foulRoll && !blk) {
      _incP(defender, 'fouls');
      _incT(def.id, 'fouls');
      teamFouls[def.id] = teamFouls[def.id]! + 1;
      _addFeed('Foul on ${defender.name} (${playerBox[defender.id]!['fouls']}).', def.id);
      final n = const {'tpt': 3, 'mid': 2, 'ins': 2}[choice]!;
      for (var i = 0; ; i++) {
        final ft = _getFreeThrowResult(off, shooter);
        _addFeed('${shooter.name} ${ft ? 'made' : 'missed'} Free Throw.', off.id);
        if (i + 1 == n && !ft && clock > 0) return _rebound(off, def);
        if (i + 1 == n) return (off: def, def: off, stop: true);
        if (i + 2 == n) _substitutions();
      }
    }
    if (clock > 0) return _rebound(off, def);
    return (off: def, def: off, stop: false);
  }

  _Poss? _nonShootingFoul(School off, School def, Player handler) {
    final onFloor = lineups[def.id]!.values.toList()
      ..sort((a, b) => playerBox[a.id]!['fouls']!.compareTo(playerBox[b.id]!['fouls']!));
    final fouler = rng.shuffleListSemi(onFloor).first;
    _incP(fouler, 'fouls');
    _incT(def.id, 'fouls');
    teamFouls[def.id] = teamFouls[def.id]! + 1;
    _addFeed('Foul on ${fouler.name} (${playerBox[fouler.id]!['fouls']}).', def.id);
    if (teamFouls[def.id]! >= 10) {
      // double bonus
      for (var i = 0; i < 2; i++) {
        final ft = _getFreeThrowResult(off, handler);
        if (ft) {
          _addFeed('${handler.name} made Free Throw.', off.id);
          _substitutions();
        } else {
          _addFeed('${handler.name} missed Free Throw.', off.id);
        }
        if (i == 1 && !ft && clock > 0) return _rebound(off, def);
        if (i == 1) return (off: def, def: off, stop: true);
      }
    } else if (teamFouls[def.id]! >= 7) {
      // one-and-one
      _substitutions();
      for (var i = 0; i < 2; i++) {
        final ft = _getFreeThrowResult(off, handler);
        _addFeed('${handler.name} ${ft ? 'made' : 'missed'} Free Throw.', off.id);
        if (!ft && clock > 0) return _rebound(off, def);
        if (i == 1) return (off: def, def: off, stop: true);
      }
    }
    return (off: off, def: def, stop: true);
  }

  _Poss _rebound(School off, School def) {
    final p = _getReboundPlayer(off, def);
    final sid = p.schoolid;
    final offensive = sid == off.id;
    _incP(p, 'rebounds');
    _incT(sid, 'rebounds');
    _incP(p, offensive ? 'offensiveRebounds' : 'defensiveRebounds');
    _incT(sid, offensive ? 'offensiveRebounds' : 'defensiveRebounds');
    _addFeed('${p.name} ${offensive ? 'Offensive' : 'Defensive'} Rebound.', sid);
    return offensive ? (off: off, def: def, stop: false) : (off: def, def: off, stop: false);
  }

  // ------------------------------------------------------------------------------- substitutions

  void _substitutions() {
    for (final entry in [(_home, _homeRoster), (_away, _awayRoster)]) {
      final school = entry.$1, roster = entry.$2;
      final floor = lineups[school.id]!;
      for (final cur in floor.values.toList()) {
        final sub = roster.firstWhere(
          (p) => p.lineup == 3 - cur.lineup && p.role == cur.role,
          orElse: () => roster.firstWhere((p) => p.lineup > cur.lineup && p.role == cur.role, orElse: () => cur),
        );
        if (identical(sub, cur)) continue;
        final box = playerBox[cur.id]!;
        final subFouls = playerBox[sub.id]!['fouls']!;
        if (box['fouls']! >= 5) {
          _addFeed('${cur.name} fouls out.', cur.schoolid);
          _addFeed('${sub.name} checks in for ${cur.name}.', cur.schoolid);
          floor[cur.role] = sub;
          continue;
        }
        final min = box['minutes']!;
        final plan = cur.minutes;
        final swap =
            (min > plan / 4.0 && clock > 600 && period == 1 && cur.lineup == 1 && subFouls < 5) ||
            (min > plan / 4.0 * 3.0 && clock > 600 && period == 2 && cur.lineup == 1 && subFouls < 5) ||
            (min > plan / 2.0 && period == 1 && cur.lineup == 2 && subFouls < 5) ||
            (min > plan && period == 2 && cur.lineup == 2 && subFouls < 5);
        if (swap) {
          _addFeed('${sub.name} checks in for ${cur.name}.', cur.schoolid);
          floor[cur.role] = sub;
        }
      }
    }
  }

  // ------------------------------------------------------------------------------------ choices

  Player _getPlayerByPlay(School school, String stat, {bool weighted = false}) {
    final tD = teamDefense[school.id]!;
    int weight(Player p, {required bool picking}) {
      switch (stat) {
        case 'shooter':
          return (math.pow(p.usage / 10.0, 2) + 5.0 * math.pow((p.sho - 20 + p.positionid) / 10.0, 2)).round();
        case 'handler':
          final w = weighted ? 6 - p.role : 1;
          return w *
              ((math.pow(p.usage / 10.0, 2) + 3.0 * math.pow((p.drb - 40) / 10.0, 2)).round() +
                  (1100 + tD['handler']!).toInt() * (5 - p.role));
        case 'stealer':
          return p.stl - (picking ? 25 : 30);
        case 'rebounder':
          return p.reb - 30;
      }
      return 0;
    }

    final floor = lineups[school.id]!;
    var total = 0;
    for (final p in floor.values) {
      total += weight(p, picking: false);
    }
    final pick = rng.nextInt(math.max(total, 1));
    var acc = 0;
    for (final p in floor.values) {
      acc += weight(p, picking: true);
      if (acc >= pick) return p;
    }
    return floor[3]!;
  }

  String _getPlayerShotChoice(Player shooter, Player defender) {
    if (score[shooter.schoolid]! + 2 < score[defender.schoolid]! && clock <= 20 && period >= 2) {
      return 'tpt';
    }
    final tD = teamDefense[shooter.schoolid]!;
    const keys = ['tpt', 'mid', 'ins'];
    final ratings = [shooter.tpt, shooter.mid, shooter.ins];
    int w(int i) {
      final x = ratings[i] + tD[keys[i]]! - (i == 0 ? shooter.positionid : 0);
      return (x * x).round();
    }

    var total = 0;
    for (var i = 0; i < 3; i++) {
      total += w(i);
    }
    final pick = rng.nextInt(math.max(total, 1));
    var acc = 0;
    for (var i = 0; i < 3; i++) {
      final x = w(i);
      if (acc + x >= pick) return keys[i];
      acc += x;
    }
    return 'mid';
  }

  bool _getSchoolSteal(School school) {
    var chance = 450;
    for (final p in lineups[school.id]!.values) {
      chance += p.stl - 40;
    }
    return chance >= rng.nextInt(2000);
  }

  Player _getReboundPlayer(School off, School def, {bool weighted = true}) {
    _useClock(rng.nextInt(2) + 1);
    final w = <int, int>{
      _home.id: teamDefense[_home.id]!['schoolRebound']!.toInt(),
      _away.id: teamDefense[_away.id]!['schoolRebound']!.toInt(),
    };
    for (final s in [off, def]) {
      for (final p in lineups[s.id]!.values) {
        final f = weighted ? math.pow(p.role.toDouble(), 0.25) : 1;
        w[s.id] = w[s.id]! + (f * ((p.reb - 40) * 8)).round();
      }
    }
    final offShare = (w[off.id]! * 2 / 7).round();
    final total = math.max(offShare + (w[def.id]! * 5 / 7).round(), 1);
    final team = offShare >= rng.nextInt(total) ? off : def;
    return _getPlayerByPlay(team, 'rebounder');
  }

  Player? _getAssistPlayer(School school, Player shooter, {bool weighted = true}) {
    final tD = teamDefense[school.id]!;
    int w(Player p) {
      final f = weighted ? math.pow((tD['assister']! - p.role).toDouble(), 0.25) : 1;
      return (f * (p.usage * p.usage + (p.pas - 39) * (p.pas - 39) * 8)).round();
    }

    final mates = lineups[school.id]!.values.where((p) => p.id != shooter.id).toList();
    var chance = 850;
    var total = 0;
    for (final p in mates) {
      chance += p.pas;
      total += w(p);
    }
    final pick = rng.nextInt(math.max(total, 1));
    if (chance >= rng.nextInt(2000)) {
      var acc = 0;
      for (final p in mates) {
        final x = w(p);
        if (acc + x >= pick) return p;
        acc += x;
      }
    }
    return null;
  }

  bool _getFreeThrowResult(School school, Player player) {
    final made = (player.mid + player.sho) * 5 >= rng.nextInt(1000);
    _incP(player, 'fta');
    _incT(school.id, 'fta');
    if (made) {
      _incP(player, 'ftm');
      _incT(school.id, 'ftm');
      _increaseScore(1, school, player);
    }
    return made;
  }

  /// Calibration (not the decoded value): shooting fouls on missed inside / mid-range shots are 1.75x as
  /// likely. The decoded rates gave ~12 FTA and 13 fouls a team (college: ~19 and ~17), and the one
  /// recorded original game had 26 FTA from one team's starters (docs/open_issues.md).
  static const shootingFoulScale = 1.75;

  /// ...with field-goal makes scaled down so the free throws don't raise the scoring: the original's
  /// recorded games averaged 136 points a game (test/calibration_test.dart).
  static const shotMakeScale = 0.94;

  /// getPlayerMatchupResult: per-mille success roll for [stat].
  bool _matchup(Player o, Player d, String stat) {
    final topShooter = o.sho >= lineups[o.schoolid]!.values.map((p) => p.sho).reduce(math.max);
    final tDef = teamDefense[d.schoolid]!;
    final tOff = teamOffense[o.schoolid]!;
    final oBox = playerBox[o.id]!, dBox = playerBox[d.id]!;
    final star = tDef[topShooter ? 'defstar' : 'defnonstar']!;
    final w = skillGapWeight;
    num fatigue() => -2 * oBox['fga']! - oBox['minutes']!.round() + (dBox['minutes']! / 2).round();
    num chance;
    switch (stat) {
      case 'tpt':
        chance =
            250 +
            tDef['deftpt']! +
            star +
            o.tpt +
            (150 - d.ped) +
            tOff['offense']! +
            w * (o.tpt - (d.ped / 5.0 * 4.0 + d.blk / 5.0).round()) +
            fatigue();
      case 'mid':
        chance =
            300 +
            tDef['defmid']! +
            star +
            o.mid +
            (150 - average([d.ped, d.ind])) +
            tOff['offense']! +
            w * (o.mid - (d.ped / 5.0 * 3.0 + d.ind / 5.0 + d.blk / 5.0).round()) +
            fatigue();
      case 'ins':
        chance =
            350 +
            tDef['defins']! +
            star +
            o.ins +
            (150 - d.ind) +
            tOff['offense']! +
            w * (o.ins - (d.ind / 5.0 * 4.0 + d.blk / 5.0).round()) +
            fatigue();
      case 'stl':
        chance =
            130 +
            tDef['stl']! -
            tOff['offense']! -
            w * (o.drb - (d.stl / 5.0 * 4.0 + d.ped / 5.0).round()) +
            (oBox['minutes']! / 2).round() -
            dBox['minutes']!.round();
      case 'blk':
        chance =
            80 +
            tDef['defins']! -
            tOff['offense']! -
            w * (o.sho - (d.blk / 5.0 * 4.0 + d.ind / 5.0).round()) +
            (oBox['minutes']! / 2).round() -
            dBox['minutes']!.round();
      case 'bcf':
        chance = 130 + tDef['bcf']! + tOff['offense']! + w * (o.drb - (d.ped / 5.0 * 4.0 + d.ind / 5.0).round());
      case 'tpa' || 'tpf':
        chance =
            (stat == 'tpa' ? 20 : 30) +
            (tOff['offense']! / 10).round() +
            (o.tpt - (d.ped / 5.0 * 4.0 + d.blk / 5.0).round()) -
            oBox['minutes']!.round() +
            dBox['minutes']!.round();
      case 'mra' || 'mrf':
        chance =
            (stat == 'mra' ? 60 : 120) +
            (tOff['offense']! / 10).round() +
            (o.mid - (d.ped / 5.0 * 2.0 + d.ind / 5.0 * 2.0 + d.blk / 5.0).round()) -
            oBox['minutes']!.round() +
            dBox['minutes']!.round();
      case 'ina' || 'inf':
        chance =
            (stat == 'ina' ? 100 : 220) +
            (tOff['offense']! / 10).round() +
            (o.ins - (d.ind / 5.0 * 4.0 + d.blk / 5.0).round()) -
            oBox['minutes']!.round() +
            dBox['minutes']!.round();
      default:
        chance = 0;
    }
    if (stat == 'mrf' || stat == 'inf') chance *= shootingFoulScale;
    if (stat == 'tpt' || stat == 'mid' || stat == 'ins') chance *= shotMakeScale;
    return chance >= rng.nextInt(1000);
  }
}
