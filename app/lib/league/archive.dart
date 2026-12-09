import 'dart:typed_data';

import '../model/player.dart';
import 'history.dart';
import 'league.dart';
import 'nit.dart';
import 'legacy.dart';
import 'save_codec.dart';
import 'selection.dart';
import 'transfers.dart';

/// Season archive (not in the original, which kept one SQLite database that grew forever).
///
/// When a season ends ([SeasonArchiving.sealSeasonsThrough], called by newSeason) its games, its news
/// and the players who have left are written once to their own file (`saves/<id>.archive/season-<n>.json.gz`)
/// and leave memory. What the app still needs from them stays small:
///  * [SeasonResults]: every game's schools, week and score, 12 bytes a game (`results-<n>.bin`), for
///    head-to-head records, rivalry records and a preview's previous meetings;
///  * [PlayerRef]: the award winners among the departed (name, look, school) for the award lists;
///  * the career win-loss tally of the players still in the league (save_codec `careerRecords`).
/// A box score, player or history row from an archived season is read back on demand ([loadSeason]).
/// The main save then holds one season of games however long the dynasty runs.

/// One game's result from [SeasonResults] (or from a game in memory).
class GameRecord {
  const GameRecord({
    required this.season,
    required this.week,
    required this.home,
    required this.away,
    required this.homeScore,
    required this.awayScore,
    this.overtimes = 0,
    this.firstFour = false,
    this.nit = false,
  });

  factory GameRecord.of(PlayedGame g, {bool firstFour = false, bool nit = false}) => GameRecord(
    season: g.season,
    week: g.week,
    home: g.home.id,
    away: g.away.id,
    homeScore: g.result.homeScore,
    awayScore: g.result.awayScore,
    overtimes: g.result.overtimes,
    firstFour: firstFour,
    nit: nit,
  );

  final int season, week, home, away, homeScore, awayScore, overtimes;
  final bool firstFour;

  /// An NIT game (league/nit.dart), not the National Tournament's.
  final bool nit;

  bool involves(int schoolId) => home == schoolId || away == schoolId;
  int get winner => homeScore > awayScore ? home : away;
  bool wonBy(int schoolId) => winner == schoolId;
  int opponentOf(int schoolId) => home == schoolId ? away : home;

  /// "OT  71-65" from [schoolId]'s side (dashboard scoreLine).
  String scoreFor(int schoolId) {
    final mine = home == schoolId ? homeScore : awayScore;
    final theirs = home == schoolId ? awayScore : homeScore;
    final ot = overtimes == 0 ? '' : (overtimes > 1 ? '${overtimes}OT  ' : 'OT  ');
    return '$ot$mine-$theirs';
  }

  bool sameGame(PlayedGame g) => g.season == season && g.week == week && g.home.id == home && g.away.id == away;
}

/// A sealed season's results, three 32-bit ints a game:
/// `home << 16 | away`, `week | overtimes << 8 | nit << 14 | firstFour << 15`, `homeScore << 16 | awayScore`
/// (overtimes take 6 bits; older archives never had more than 63).
class SeasonResults {
  SeasonResults(this.season, this.data);

  factory SeasonResults.of(
    int season,
    List<PlayedGame> games, {
    Set<PlayedGame> firstFour = const {},
    Set<PlayedGame> nit = const {},
  }) {
    final d = Int32List(games.length * 3);
    for (var i = 0; i < games.length; i++) {
      final g = games[i], r = g.result;
      d[i * 3] = g.home.id << 16 | g.away.id;
      d[i * 3 + 1] =
          g.week |
          r.overtimes.clamp(0, 63) << 8 |
          (nit.contains(g) ? 1 << 14 : 0) |
          (firstFour.contains(g) ? 1 << 15 : 0);
      d[i * 3 + 2] = r.homeScore << 16 | r.awayScore;
    }
    return SeasonResults(season, d);
  }

  factory SeasonResults.fromBytes(int season, List<int> bytes) =>
      SeasonResults(season, Uint8List.fromList(bytes).buffer.asInt32List());

  final int season;
  final Int32List data;

  int get length => data.length ~/ 3;

  Uint8List toBytes() => data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

  GameRecord operator [](int i) {
    final a = data[i * 3], b = data[i * 3 + 1], c = data[i * 3 + 2];
    return GameRecord(
      season: season,
      week: b & 0xff,
      overtimes: (b >> 8) & 0x3f,
      nit: (b >> 14) & 1 == 1,
      firstFour: (b >> 15) & 1 == 1,
      home: a >> 16,
      away: a & 0xffff,
      homeScore: c >> 16,
      awayScore: c & 0xffff,
    );
  }

  /// The games [schoolId] played, read straight from [data].
  Iterable<GameRecord> of(int schoolId) sync* {
    for (var i = 0; i < data.length; i += 3) {
      final a = data[i];
      if (a >> 16 == schoolId || a & 0xffff == schoolId) yield this[i ~/ 3];
    }
  }
}

/// What the award lists show of a player who has left and been archived; [season] names the archive
/// file that holds the full player.
class PlayerRef {
  const PlayerRef({
    required this.id,
    required this.name,
    required this.position,
    required this.jersey,
    required this.appearance,
    required this.schoolid,
    required this.overall,
    required this.season,
  });

  factory PlayerRef.of(Player p, int season) => PlayerRef(
    id: p.id,
    name: p.name,
    position: p.position,
    jersey: p.jersey,
    appearance: p.appearance,
    schoolid: p.schoolid,
    overall: p.overall,
    season: season,
  );

  factory PlayerRef.fromJson(List j) => PlayerRef(
    id: j[0] as int,
    name: j[1] as String,
    position: j[2] as String,
    jersey: j[3] as String,
    appearance: j[4] as String,
    schoolid: j[5] as int,
    overall: j[6] as int,
    season: j[7] as int,
  );

  final int id, schoolid, overall, season;
  final String name, position, jersey, appearance;

  List<Object> toJson() => [id, name, position, jersey, appearance, schoolid, overall, season];
}

/// A season waiting to be written by the next save (SaveStore writes [json] and [results]).
class SeasonArchive {
  SeasonArchive(this.season, this.json, this.results);
  final int season;
  final Map<String, dynamic> json;
  final SeasonResults results;
}

/// An archived season read back: its games (box scores) and the departed players it holds.
class ArchivedSeason {
  ArchivedSeason(this.season, this.games, this.players, this.history);
  final int season;
  final List<PlayedGame> games;
  final Map<int, Player> players;
  final List<PlayerSeason> history;
}

extension SeasonArchiving on League {
  /// Every game [schoolId] has played, archived seasons first (only [seasons], when given), then the
  /// games in memory.
  Iterable<GameRecord> resultsOf(int schoolId, {Set<int>? seasons}) sync* {
    final sealed = archivedResults.keys.toList()..sort();
    for (final s in sealed) {
      if (seasons != null && !seasons.contains(s)) continue;
      yield* archivedResults[s]!.of(schoolId);
    }
    for (final g in games) {
      if (seasons != null && !seasons.contains(g.season)) continue;
      if (g.involves(schoolId)) yield GameRecord.of(g, firstFour: isFirstFourGame(g), nit: isNitGame(g));
    }
  }

  /// Every meeting of [a] and [b], newest first.
  List<GameRecord> meetings(int a, int b) =>
      resultsOf(a).where((r) => r.involves(b) && a != b).toList()
        ..sort((x, y) => x.season != y.season ? y.season.compareTo(x.season) : y.week.compareTo(x.week));

  /// The season a game record belongs to, loaded if archived; then the game itself.
  Future<PlayedGame?> loadGame(GameRecord r) async {
    for (final g in games) {
      if (r.sameGame(g)) return g;
    }
    final s = await loadSeason(r.season);
    return s?.games.where(r.sameGame).firstOrNull;
  }

  /// A player by id: on a roster, in the portal, departed this offseason, or archived (read back).
  Future<Player?> loadPlayer(int id) async {
    final p = playerById(id) ?? portalPlayers[id] ?? formerPlayers[id];
    if (p != null) return p;
    final ref = playerRefs[id];
    if (ref == null) return null;
    final s = await loadSeason(ref.season);
    return s?.players[id];
  }

  /// What a list shows of a player, whether in the league, departed this offseason or archived.
  PlayerRef? playerCard(int id) {
    final p = playerById(id) ?? portalPlayers[id] ?? formerPlayers[id];
    return p == null ? playerRefs[id] : PlayerRef.of(p, userSeason);
  }

  /// [playerId]'s history rows: those in memory and any read back from the archive.
  List<PlayerSeason> historyRows(int playerId) => [
    ...playerHistory.where((h) => h.player == playerId),
    for (final s in archiveCache.values) ...s.history.where((h) => h.player == playerId),
  ];

  /// Reads an archived season (the save not yet written: from memory), keeping the last few.
  Future<ArchivedSeason?> loadSeason(int season) async {
    final hit = archiveCache.remove(season);
    if (hit != null) return archiveCache[season] = hit;
    Map<String, dynamic>? json;
    for (final a in pendingArchives) {
      if (a.season == season) json = a.json;
    }
    json ??= await archiveReader?.call(season);
    if (json == null) return null;
    final players = {
      for (final p in (json['players'] as List?) ?? const [])
        (p as Map<String, dynamic>)['id'] as int: Player.fromJson(p),
    };
    final known = <int, Player>{
      ...formerPlayers,
      for (final r in rosters.values)
        for (final p in r) p.id: p,
      ...players,
    };
    final loaded = ArchivedSeason(
      season,
      [for (final g in (json['games'] as List?) ?? const []) gameFromJson(this, g as Map<String, dynamic>, known)],
      players,
      [for (final h in (json['playerHistory'] as List?) ?? const []) PlayerSeason.fromJson(h as Map<String, dynamic>)],
    );
    archiveCache[season] = loaded;
    while (archiveCache.length > 3) {
      archiveCache.remove(archiveCache.keys.first);
    }
    return loaded;
  }

  /// Seals every season up to [last] that is still in memory: its games and news, and the players who
  /// left after it (with their history rows), go to a [SeasonArchive] for the next save, and leave
  /// memory. [firstFour]: this season's First Four games (the bracket is cleared by then).
  void sealSeasonsThrough(int last, {Set<PlayedGame> firstFour = const {}, Set<PlayedGame> nit = const {}}) {
    // the career tally must have counted every game before they go
    playersCareerRecord();
    final old = games.where((g) => g.season <= last && !archivedResults.containsKey(g.season)).toList();
    final lastRow = <int, int>{};
    for (final h in playerHistory) {
      if ((lastRow[h.player] ?? -1) < h.season) lastRow[h.player] = h.season;
    }
    final active = {
      for (final r in rosters.values)
        for (final p in r) p.id,
      ...portalPlayers.keys,
    };
    final archiveDeparted = !archivedResults.containsKey(last);
    final departed = archiveDeparted
        ? [
            for (final p in formerPlayers.values)
              if (!active.contains(p.id) && (lastRow[p.id] ?? -1) <= last) p,
          ]
        : const <Player>[];
    final seasons = {for (final g in old) g.season, if (departed.isNotEmpty) last}.toList()..sort();
    if (seasons.isEmpty) return;

    final departedIds = {for (final p in departed) p.id};
    final notable = <int>{
      for (final a in seasonAwards) ...[?a.poy, ?a.opoy, ?a.dpoy, ?a.foy, ...a.team, ...a.freshmanTeam],
    };
    final bySeason = <int, List<PlayedGame>>{};
    for (final g in old) {
      (bySeason[g.season] ??= []).add(g);
    }
    for (final s in seasons) {
      final gs = bySeason[s] ?? const <PlayedGame>[];
      final index = {for (var i = 0; i < gs.length; i++) gs[i]: i};
      final players = <int, Map<String, dynamic>>{};
      for (final g in gs) {
        if (!g.involves(userSchoolId)) continue;
        for (final p in [...g.result.homeRoster, ...g.result.awayRoster]) {
          players[p.id] ??= p.toJson();
        }
      }
      final history = <Map<String, dynamic>>[];
      if (s == last) {
        for (final p in departed) {
          players[p.id] = p.toJson();
        }
        for (final h in playerHistory) {
          if (departedIds.contains(h.player)) history.add(h.toJson());
        }
      }
      final json = <String, dynamic>{
        'version': 1,
        'season': s,
        'userSchoolId': userSchoolId,
        'games': [for (final g in gs) gameToJson(this, g, past: true)],
        'players': players.values.toList(),
        'playerHistory': history,
        'news': [
          for (final n in news)
            if (n.season == s) newsToJson(n, n.game == null ? -1 : (index[n.game!] ?? -1)),
        ],
      };
      final results = SeasonResults.of(s, gs, firstFour: firstFour, nit: nit);
      archivedResults[s] = results;
      pendingArchives.add(SeasonArchive(s, json, results));
    }
    for (final p in departed) {
      if (notable.contains(p.id)) playerRefs[p.id] = PlayerRef.of(p, last);
    }

    // out of memory
    final sealed = seasons.toSet();
    games.removeWhere((g) => sealed.contains(g.season));
    careerRecordLength = games.length;
    final newIndex = <int, int>{};
    final keptNews = <NewsStory>[];
    for (var i = 0; i < news.length; i++) {
      if (sealed.contains(news[i].season)) continue;
      newIndex[i] = keptNews.length;
      keptNews.add(news[i]);
    }
    news
      ..clear()
      ..addAll(keptNews);
    final keptNotifications = [for (final i in notifications) ?newIndex[i]];
    notifications
      ..clear()
      ..addAll(keptNotifications);
    playerHistory.removeWhere((h) => departedIds.contains(h.player));
    formerPlayers.removeWhere((id, _) => departedIds.contains(id));
    careerRecordTally.removeWhere((id, _) => departedIds.contains(id));
    archiveCache.clear();
    resetGameIndexes();
  }
}
