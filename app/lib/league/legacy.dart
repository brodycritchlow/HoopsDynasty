import '../model/player.dart';
import 'awards.dart';
import 'league.dart';

/// A Hall of Fame row (hallOfFameMap): the player's snapshot when inducted, legacy ratings, the
/// seasons, his most frequent coach and career totals.
class HallOfFamer {
  HallOfFamer({
    required this.id,
    required this.name,
    required this.schoolid,
    required this.position,
    required this.jersey,
    required this.appearance,
    required this.nationalLegacy,
    required this.schoolLegacy,
    required this.firstSeason,
    required this.lastSeason,
    required this.coachId,
    required this.carw,
    required this.carl,
    required this.stats,
    required this.awards,
  });
  final int id, schoolid;
  final String name, position, jersey, appearance, awards;
  final int nationalLegacy, schoolLegacy, firstSeason, lastSeason;
  final int? coachId;
  final int carw, carl;

  /// carp, cara, carr, cars, carb, cart, carfga, carfgm, cartpa, cartpm, carfta, carftm, carg.
  final Map<String, int> stats;

  int get carg => stats['carg'] ?? 0;
  double perGame(String k) => carg == 0 ? 0 : (stats[k] ?? 0) / carg;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'schoolid': schoolid,
    'position': position,
    'jersey': jersey,
    'appearance': appearance,
    'nationalLegacy': nationalLegacy,
    'schoolLegacy': schoolLegacy,
    'firstSeason': firstSeason,
    'lastSeason': lastSeason,
    'coachID': coachId,
    'carw': carw,
    'carl': carl,
    'stats': stats,
    'awards': awards,
  };

  factory HallOfFamer.fromJson(Map<String, dynamic> j) => HallOfFamer(
    id: j['id'] as int,
    name: j['name'] as String,
    schoolid: j['schoolid'] as int,
    position: j['position'] as String,
    jersey: j['jersey'] as String,
    appearance: j['appearance'] as String,
    nationalLegacy: j['nationalLegacy'] as int,
    schoolLegacy: j['schoolLegacy'] as int,
    firstSeason: j['firstSeason'] as int,
    lastSeason: j['lastSeason'] as int,
    coachId: j['coachID'] as int?,
    carw: j['carw'] as int,
    carl: j['carl'] as int,
    stats: Map<String, int>.from(j['stats'] as Map),
    awards: j['awards'] as String,
  );
}

/// One school record (SchoolRecords columns g|s|c × p|a|r|s|b × r|y|l): value, season, holder.
class SchoolRecord {
  SchoolRecord(this.value, this.season, this.name, [this.player]);
  final int value, season;
  final String name;
  final int? player;

  Map<String, dynamic> toJson() => {'r': value, 'y': season, 'l': name, 'p': player};
  factory SchoolRecord.fromJson(Map<String, dynamic> j) =>
      SchoolRecord(j['r'] as int, j['y'] as int, j['l'] as String, j['p'] as int?);
}

extension Legacy on League {
  /// Record stats: p(oints), a(ssists), r(ebounds), s(teals), b(locks).
  static const recordStats = ['p', 'a', 'r', 's', 'b'];
  static const recordNames = {'p': 'Points', 'a': 'Assists', 'r': 'Rebounds', 's': 'Steals', 'b': 'Blocks'};
  static const _boxKey = {'p': 'points', 'a': 'assists', 'r': 'rebounds', 's': 'steals', 'b': 'blocks'};

  static int _season(Player p, String k) => switch (k) {
    'p' => p.ssnp,
    'a' => p.ssna,
    'r' => p.ssnr,
    's' => p.ssns,
    _ => p.ssnb,
  };

  static int _career(Player p, String k) => switch (k) {
    'p' => p.carp,
    'a' => p.cara,
    'r' => p.carr,
    's' => p.cars,
    _ => p.carb,
  };

  /// getPlayersCareerRecord: wins and losses in games the player played.
  /// Kept as a running tally over [games] (which is only appended to), so each call only reads the
  /// games added since the last one.
  Map<int, (int, int)> playersCareerRecord() {
    final out = careerRecordTally;
    if (games.length < careerRecordLength) {
      out.clear();
      careerRecordLength = 0;
    }
    for (; careerRecordLength < games.length; careerRecordLength++) {
      final r = games[careerRecordLength].result;
      final homeIds = {for (final p in r.homeRoster) p.id};
      for (final e in r.playerBox.entries) {
        if ((e.value['minutes'] ?? 0) <= 0) continue;
        final home = homeIds.contains(e.key);
        final won = (home ? r.homeScore > r.awayScore : r.awayScore > r.homeScore);
        final (w, l) = out[e.key] ?? (0, 0);
        out[e.key] = won ? (w + 1, l) : (w, l + 1);
      }
    }
    return out;
  }

  /// legacyRating(player, careerRecord): [national legacy, school legacy].
  (int, int) legacyRating(Player p, int careerWins) {
    final g = p.gradeid;
    double avg(int career, int season) => (career + season * g + season * 4) / 3;
    final pts = avg(p.carp, p.ssnp);
    final ast = avg(p.cara, p.ssna) * 1.5;
    final reb = avg(p.carr, p.ssnr);
    final stl = avg(p.cars, p.ssns) * 4;
    final blk = avg(p.carb, p.ssnb) * 6;
    final a = playerAwards(p);
    final team = (careerWins + 200 * a['nc']! + 100 * a['ff']! + 50 * a['cc']!) * 6.5;
    final pickIndex = draft.indexWhere((d) => d.player == p.id);
    final pick = pickIndex >= 0 ? pickIndex + 1 : 90;
    final honours =
        ((45 - pick) * 5 +
            1000 * a['yaismith']! +
            400 * a['opoy']! +
            400 * a['dpoy']! +
            300 * a['aa']! +
            300 * a['foy']! +
            200 * a['faa']! +
            300 * a['cpoty']! +
            200 * a['cfoy']! +
            200 * a['ac']!) *
        5.2;
    final national = (0.7 * (pts + ast + reb + stl + blk + team + honours)).round();
    final school = (2.75 * national / (schoolById[p.schoolid]!.prestige + 100)).round();
    return (national, school);
  }

  /// legacyUpdate (LoadingPlayerProgress, before the players progress): every player who has played
  /// gets his legacy; a national legacy of 11000+ or a school legacy of 100+ puts him in the Hall of Fame
  /// (replacing his earlier row).
  void legacyUpdate() {
    final records = playersCareerRecord();
    for (final roster in rosters.values) {
      for (final p in roster) {
        if (p.carg <= 0) continue;
        final (w, l) = records[p.id] ?? (0, 0);
        final (national, school) = legacyRating(p, w);
        p.legacy = national;
        if (school < 100 && national < 11000) continue;
        final first = userSeason - p.gradeid + 1;
        hallOfFame[p.id] = HallOfFamer(
          id: p.id,
          name: p.name,
          schoolid: p.schoolid,
          position: p.position,
          jersey: p.jersey,
          appearance: p.appearance,
          nationalLegacy: national,
          schoolLegacy: school,
          firstSeason: first,
          lastSeason: userSeason,
          coachId: _modeCoach(p.schoolid, first),
          carw: w,
          carl: l,
          stats: {
            'carp': p.carp,
            'cara': p.cara,
            'carr': p.carr,
            'cars': p.cars,
            'carb': p.carb,
            'cart': p.cart,
            'carfga': p.carfga,
            'carfgm': p.carfgm,
            'cartpa': p.cartpa,
            'cartpm': p.cartpm,
            'carfta': p.carfta,
            'carftm': p.carftm,
            'carg': p.carg,
          },
          awards: p.awards,
        );
      }
    }
  }

  /// hallOfFameMap's coachID: the most frequent coach of the school since [firstSeason].
  int? _modeCoach(int school, int firstSeason) {
    final counts = <int, int>{};
    for (final h in historyOf(school)) {
      if (h.season >= firstSeason) counts[h.coach] = (counts[h.coach] ?? 0) + 1;
    }
    if (counts.isEmpty) return coachBySchool[school]?.id;
    return (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }

  /// updateSchoolsRecords (LoadingDraftProgress): each school's best game, season and career for points,
  /// assists, rebounds, steals and blocks; a new best replaces the old one.
  void updateSchoolsRecords() {
    final season = userSeason;
    final names = <int, String>{
      for (final p in formerPlayers.values) p.id: p.name,
      for (final r in rosters.values)
        for (final p in r) p.id: p.name,
    };
    void offer(int school, String key, int value, int player) {
      if (value <= 0) return;
      final map = schoolRecords.putIfAbsent(school, () => {});
      final old = map[key];
      if (old == null || value > old.value) map[key] = SchoolRecord(value, season, names[player] ?? '', player);
    }

    for (final g in (season == userSeason ? thisSeasonGames : games).where((g) => g.season == season)) {
      final r = g.result;
      for (final (roster, school) in [(r.homeRoster, r.home.id), (r.awayRoster, r.away.id)]) {
        for (final p in roster) {
          final box = r.playerBox[p.id];
          if (box == null) continue;
          for (final k in recordStats) {
            offer(school, 'g$k', (box[_boxKey[k]] ?? 0).toInt(), p.id);
          }
        }
      }
    }
    for (final e in rosters.entries) {
      for (final p in e.value) {
        for (final k in recordStats) {
          offer(e.key, 's$k', _season(p, k), p.id);
          offer(e.key, 'c$k', _career(p, k), p.id);
        }
      }
    }
  }

  /// National records: the best of every school's record for [key] (e.g. 'gp', 'sr', 'cb').
  List<(int, SchoolRecord)> nationalRecords(String key, {int limit = 10}) {
    final all = [
      for (final e in schoolRecords.entries)
        if (e.value[key] != null) (e.key, e.value[key]!),
    ]..sort((a, b) => b.$2.value.compareTo(a.$2.value));
    return all.take(limit).toList();
  }
}
