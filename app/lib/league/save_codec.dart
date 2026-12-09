import 'dart:convert';
import 'dart:math' as math;

import '../data/game_data.dart';
import 'archive.dart';
import 'legacy.dart';
import 'awards.dart';
import '../engine/game_engine.dart';
import '../model/coach.dart';
import '../model/player.dart';
import '../model/school.dart';
import '../news/news_ai.dart';
import '../util/helpers.dart';
import '../create/recruit_create.dart';
import '../model/recruit.dart';
import 'carousel.dart';
import 'history.dart';
import 'recruiting.dart';
import 'league.dart';
import 'nil.dart';
import 'transfers.dart';
import 'midseason.dart';
import 'realignment.dart';

/// Save format version; bump when the layout changes and add a migration in [leagueFromSave].
///  2: past seasons live in the season archive (league/archive.dart); version 1 saves are sealed on load.
const saveFormatVersion = 2;

/// League -> JSON. Players, schools and coaches use the original's column names. Box scores are stored
/// as lists in [boxKeys] order. Play-by-play is kept only for the user's own games, which can be
/// replayed from the schedule. Older seasons are trimmed to scores and team totals for other schools'
/// games, which keeps each extra season small. The original archived box scores only.
Map<String, dynamic> leagueToSave(League l, {bool archived = true}) {
  final gameIndex = <PlayedGame, int>{};
  for (var i = 0; i < l.games.length; i++) {
    gameIndex[l.games[i]] = i;
  }
  return {
    'version': saveFormatVersion,
    'seed': l.seed,
    'userSchoolId': l.userSchoolId,
    'userWeek': l.userWeek,
    'userSeason': l.userSeason,
    'options': {
      'liteMode': l.options.liteMode,
      'autoUpgrade': l.options.autoUpgrade,
      'unlimitedAge': l.options.unlimitedAge,
    },
    'schools': [for (final s in l.schools) s.toJson()],
    'conferences': [for (final c in l.conferences) c.toJson()],
    'players': [
      for (final s in l.schools) ...[for (final p in l.rosters[s.id]!) p.toJson()],
    ],
    // this offseason's departures (earlier ones are in the archive)
    if (archived) 'formerPlayers': [for (final p in l.formerPlayers.values) p.toJson()],
    // the sealed seasons, including any listed by the save this league was loaded from
    'archivedSeasons': ({...l.archivedResults.keys, ...l.archivedSeasonsToRead}.toList()..sort()),
    if (l.playerRefs.isNotEmpty) 'playerRefs': [for (final r in l.playerRefs.values) r.toJson()],
    'careerRecords': {
      for (final e in l.careerRecordTally.entries) '${e.key}': [e.value.$1, e.value.$2],
    },
    'careerRecordGames': l.careerRecordLength,
    'lastPlayerId': l.lastPlayerId,
    'coaches': [for (final c in l.coaches) c.toJson()],
    'conferenceTournament': {
      for (final e in l.conferenceTournament.entries)
        e.key: [
          for (final round in e.value)
            [
              for (final m in round) [m.home.id, m.away.id],
            ],
        ],
    },
    'schoolHistory': [for (final h in l.schoolHistory) h.toJson()],
    'leagueHistory': [for (final h in l.leagueHistory) h.toJson()],
    if (l.realignments.isNotEmpty) 'realignments': [for (final r in l.realignments) r.toJson()],
    if (l.events.isNotEmpty) 'events': [for (final e in l.events) e.toJson()],
    if (l.plannedEvents != null) 'plannedEvents': [for (final e in l.plannedEvents!) e.toJson()],
    if (l.neutralSiteKeys.isNotEmpty) 'neutralSites': l.neutralSiteKeys.toList(),
    if (l.conferenceInvitation != null) 'conferenceInvitation': l.conferenceInvitation!.toJson(),
    if (l.realignmentWaveSeason > 0) 'realignmentWaveSeason': l.realignmentWaveSeason,
    if (l.rivalryHeatSeeded) 'rivalryHeatSeeded': true,
    if (l.rivalryNoticed.isNotEmpty) 'rivalryNoticed': {for (final e in l.rivalryNoticed.entries) '${e.key}': e.value},
    if (l.rivalryHeat.isNotEmpty)
      'rivalryHeat': {for (final e in l.rivalryHeat.entries) '${e.key}': (e.value * 100).round() / 100},
    if (l.playerHistory.isNotEmpty) 'playerHistory': [for (final h in l.playerHistory) h.toJson()],
    'draft': [for (final d in l.draft) d.toJson()],
    if (l.weeklyRanks.isNotEmpty) 'weeklyRanks': {for (final e in l.weeklyRanks.entries) '${e.key}': e.value},
    if (l.draftHistory.isNotEmpty) 'draftHistory': [for (final d in l.draftHistory) d.toJson()],
    'userUpgradePoints': l.userUpgradePoints,
    if (l.userUpgradeSpent.isNotEmpty) 'userUpgradeSpent': l.userUpgradeSpent,
    if (l.userInvestments.isNotEmpty) 'userInvestments': l.userInvestments,
    'recruits': [for (final r in l.recruits) r.toJson()],
    if (l.walkOns.isNotEmpty) 'walkOns': l.walkOns.toList(),
    'targets': [
      for (final list in l.targets.values)
        for (final t in list) t.toJson(),
    ],
    'userBudget': l.userBudget,
    if (l.notifications.isNotEmpty) 'notifications': l.notifications,
    if (l.userRecruited.isNotEmpty) 'userRecruited': l.userRecruited.toList(),
    'userCoachIds': l.userCoachIds.toList(),
    if (l.userTransfersOut.isNotEmpty) 'userTransfersOut': l.userTransfersOut,
    if (l.offseasonStep != null) 'offseasonStep': l.offseasonStep,
    if (l.transferSummaryPending) 'transferSummaryPending': true,
    if (l.userFormerSchoolId >= 0) 'userFormerSchoolId': l.userFormerSchoolId,
    if (l.coachFollowers.isNotEmpty) 'coachFollowers': l.coachFollowers.toList(),
    if (l.nilAsks.isNotEmpty) 'nilAsks': [for (final a in l.nilAsks) a.toJson()],
    if (l.portalPlayers.isNotEmpty) 'portalPlayers': [for (final p in l.portalPlayers.values) p.toJson()],
    if (l.nilFund.isNotEmpty) 'nilFund': {for (final e in l.nilFund.entries) '${e.key}': e.value},
    'buyGames': [for (final b in l.buyGames) b.toJson()],
    'buyGamesRule': 2, // 2: only prestige 60+ hosts pay guarantees
    if (l.nilDeals.isNotEmpty) 'nilDeals': {for (final e in l.nilDeals.entries) '${e.key}': e.value},
    if (l.userNilReport.isNotEmpty) 'userNilReport': l.userNilReport,
    'trainingPoints': {for (final e in l.trainingPoints.entries) '${e.key}': e.value},
    'trainingSpent': {for (final e in l.trainingSpent.entries) '${e.key}': e.value},
    if (l.carousel != null) 'carousel': l.carousel!.toJson(),
    if (l.hallOfFame.isNotEmpty) 'hallOfFame': [for (final h in l.hallOfFame.values) h.toJson()],
    if (l.schoolRecords.isNotEmpty)
      'schoolRecords': {
        for (final e in l.schoolRecords.entries) '${e.key}': {for (final r in e.value.entries) r.key: r.value.toJson()},
      },
    if (l.seasonAwards.isNotEmpty) 'seasonAwards': [for (final a in l.seasonAwards) a.toJson()],
    'nationalTournament': [
      for (final round in l.nationalTournament)
        [
          for (final m in round) [m.home.id, m.away.id],
        ],
    ],
    if (l.firstFour.isNotEmpty)
      'firstFour': [
        for (final m in l.firstFour) [m.home.id, m.away.id],
      ],
    if (!l.firstFourPlayed) 'firstFourPlayed': false,
    if (l.nit.isNotEmpty)
      'nit': [
        for (final round in l.nit)
          [
            for (final m in round) [m.home.id, m.away.id],
          ],
      ],
    if (l.nitSeeds.isNotEmpty) 'nitSeeds': {for (final e in l.nitSeeds.entries) '${e.key}': e.value},
    'schedule': [
      for (final w in l.schedule)
        [
          for (final m in w) [m.home.id, m.away.id],
        ],
    ],
    if (archived) 'games': [for (final g in l.games) gameToJson(l, g)],
    'news': [for (final n in l.news) newsToJson(n, n.game == null ? -1 : (gameIndex[n.game!] ?? -1))],
  };
}

/// A news row; [game] indexes the games saved alongside it.
Map<String, dynamic> newsToJson(NewsStory n, int game) => {
  'season': n.season,
  'week': n.week,
  'story': n.story,
  'link': n.link,
  'linktype': n.linktype,
  'game': game,
  if (n.tournament != null) 'tournament': n.tournament,
  if (n.recap is Recap)
    'recap': {
      'headline': (n.recap! as Recap).headline,
      'lede': (n.recap! as Recap).lede,
      'stats': (n.recap! as Recap).stats,
      'source': (n.recap! as Recap).source.name,
    },
};

/// JSON -> League. The random stream is re-seeded from the league seed and the current week, so a
/// loaded game is reproducible but does not continue the exact stream it was saved from.
League leagueFromSave(GameData data, Map<String, dynamic> j) {
  final version = j['version'] as int;
  if (version > saveFormatVersion) {
    throw FormatException('Save was made by a newer version (format $version)');
  }
  final seed = j['seed'] as int;
  final season = j['userSeason'] as int, week = j['userWeek'] as int;
  final l = League.restore(data, Rng(Object.hash(seed, season, week) & 0x7fffffff), seed: seed);
  l.userSchoolId = j['userSchoolId'] as int;
  l.userWeek = week;
  l.userSeason = season;
  final o = j['options'] as Map<String, dynamic>;
  l.options = GameOptions(
    liteMode: o['liteMode'] as bool,
    autoUpgrade: o['autoUpgrade'] as bool,
    unlimitedAge: o['unlimitedAge'] as bool,
  );

  l.schools = [for (final s in j['schools'] as List) School.fromJson(s as Map<String, dynamic>)];
  l.schoolById = {for (final s in l.schools) s.id: s};
  l.conferences = [for (final c in j['conferences'] as List) Conference.fromJson(c as Map<String, dynamic>)];

  final players = [for (final p in j['players'] as List) Player.fromJson(p as Map<String, dynamic>)];
  for (final p in (j['formerPlayers'] as List?) ?? const []) {
    final former = Player.fromJson(p as Map<String, dynamic>);
    l.formerPlayers[former.id] = former;
  }
  for (final p in (j['portalPlayers'] as List?) ?? const []) {
    final player = Player.fromJson(p as Map<String, dynamic>);
    l.portalPlayers[player.id] = player;
  }
  final playerById = {...l.formerPlayers, ...l.portalPlayers, for (final p in players) p.id: p};
  l.rosters = {for (final s in l.schools) s.id: <Player>[]};
  for (final p in players) {
    l.rosters[p.schoolid]?.add(p);
  }

  l.coaches = [for (final c in j['coaches'] as List) Coach.fromJson(c as Map<String, dynamic>)];
  l.coachBySchool = {
    for (final c in l.coaches)
      if (c.schoolid >= 0) c.schoolid: c,
  };

  l.schedule = [
    for (final w in j['schedule'] as List)
      [for (final m in w as List) (home: l.schoolById[(m as List)[0] as int]!, away: l.schoolById[m[1] as int]!)],
  ];

  // added after format 1 shipped: optional
  for (final e in ((j['conferenceTournament'] as Map?) ?? const {}).entries) {
    l.conferenceTournament[e.key as String] = [
      for (final round in e.value as List)
        [for (final m in round as List) (home: l.schoolById[(m as List)[0] as int]!, away: l.schoolById[m[1] as int]!)],
    ];
  }

  for (final h in (j['schoolHistory'] as List?) ?? const []) {
    l.schoolHistory.add(SchoolSeason.fromJson(h as Map<String, dynamic>));
  }
  for (final h in (j['playerHistory'] as List?) ?? const []) {
    l.playerHistory.add(PlayerSeason.fromJson(h as Map<String, dynamic>));
  }
  for (final h in (j['leagueHistory'] as List?) ?? const []) {
    l.leagueHistory.add(LeagueSeason.fromJson(h as Map<String, dynamic>));
  }
  l.events = [for (final e in (j['events'] as List?) ?? const []) MidseasonEvent.fromJson(e as Map<String, dynamic>)];
  if (j['plannedEvents'] case final List planned) {
    l.plannedEvents = [for (final e in planned) MidseasonEvent.fromJson(e as Map<String, dynamic>)];
  }
  l.neutralSiteKeys = {...((j['neutralSites'] as List?) ?? const []).cast<int>()};
  final invitation = j['conferenceInvitation'] as Map<String, dynamic>?;
  if (invitation != null) l.conferenceInvitation = ConferenceInvitation.fromJson(invitation);
  l.realignmentWaveSeason = (j['realignmentWaveSeason'] as int?) ?? 0;
  for (final r in (j['realignments'] as List?) ?? const []) {
    l.realignments.add(Realignment.fromJson(r as Map<String, dynamic>));
  }
  l.rivalryHeatSeeded = (j['rivalryHeatSeeded'] as bool?) ?? false;
  for (final e in ((j['rivalryNoticed'] as Map?) ?? const {}).entries) {
    l.rivalryNoticed[int.parse(e.key as String)] = e.value as int;
  }
  for (final e in ((j['rivalryHeat'] as Map?) ?? const {}).entries) {
    l.rivalryHeat[int.parse(e.key as String)] = (e.value as num).toDouble();
  }
  for (final d in (j['draft'] as List?) ?? const []) {
    l.draft.add(DraftPick.fromJson(d as Map<String, dynamic>));
  }
  for (final e in ((j['weeklyRanks'] as Map?) ?? const {}).entries) {
    l.weeklyRanks[int.parse(e.key as String)] = (e.value as List).cast<int>();
  }
  for (final d in (j['draftHistory'] as List?) ?? const []) {
    l.draftHistory.add(DraftPick.fromJson(d as Map<String, dynamic>));
  }
  l.userUpgradePoints = (j['userUpgradePoints'] as int?) ?? 0;
  l.userUpgradeSpent.addAll(((j['userUpgradeSpent'] as Map?) ?? const {}).cast<String, int>());
  l.userInvestments.addAll(((j['userInvestments'] as Map?) ?? const {}).cast<String, int>());
  l.walkOns.addAll(((j['walkOns'] as List?) ?? const []).cast<int>());
  for (final r in (j['recruits'] as List?) ?? const []) {
    l.recruits.add(Recruit.fromJson(r as Map<String, dynamic>));
  }
  // a save from before transfers had their own star scale
  if (l.recruits.any((r) => r.isTransfer && r.transferStars == 0)) RecruitFactory.rateTransfers(l.recruits);
  for (final t in (j['targets'] as List?) ?? const []) {
    final target = Target.fromJson(t as Map<String, dynamic>);
    l.targets.putIfAbsent(target.recruit, () => []).add(target);
  }
  l.userBudget = (j['userBudget'] as int?) ?? 0;
  l.notifications.addAll(((j['notifications'] as List?) ?? const []).cast<int>());
  l.userRecruited.addAll(((j['userRecruited'] as List?) ?? const []).cast<int>());
  l.userCoachIds.addAll(((j['userCoachIds'] as List?) ?? const []).cast<int>());
  l.userTransfersOut.addAll(((j['userTransfersOut'] as List?) ?? const []).cast<int>());
  l.offseasonStep = j['offseasonStep'] as String?;
  l.transferSummaryPending = (j['transferSummaryPending'] as bool?) ?? false;
  l.userFormerSchoolId = (j['userFormerSchoolId'] as int?) ?? -1;
  l.coachFollowers.addAll(((j['coachFollowers'] as List?) ?? const []).cast<int>());
  for (final a in (j['nilAsks'] as List?) ?? const []) {
    l.nilAsks.add(NilAsk.fromJson(a as Map<String, dynamic>));
  }
  // a save from before this was kept: recruits the user is spending on now (a commit's spending is
  // reset, so earlier lost recruits can't be told apart from the automatic suitor entries)
  if (!j.containsKey('userRecruited')) {
    for (final list in l.targets.values) {
      for (final t in list) {
        if (t.school == l.userSchoolId && (t.quota > 0 || t.nil > 0)) l.userRecruited.add(t.recruit);
      }
    }
  }
  for (final e in ((j['nilFund'] as Map?) ?? const {}).entries) {
    l.nilFund[int.parse(e.key as String)] = e.value as int;
  }
  for (final e in ((j['nilDeals'] as Map?) ?? const {}).entries) {
    l.nilDeals[int.parse(e.key as String)] = e.value as int;
  }
  l.userNilReport.addAll(((j['userNilReport'] as Map?) ?? const {}).cast<String, int>());
  for (final e in ((j['trainingPoints'] as Map?) ?? const {}).entries) {
    l.trainingPoints[int.parse(e.key as String)] = e.value as int;
  }
  for (final e in ((j['trainingSpent'] as Map?) ?? const {}).entries) {
    l.trainingSpent[int.parse(e.key as String)] = Map<String, int>.from(e.value as Map);
  }
  if (j['carousel'] != null) l.carousel = CarouselWeek.fromJson(j['carousel'] as Map<String, dynamic>);
  for (final h in (j['hallOfFame'] as List?) ?? const []) {
    final f = HallOfFamer.fromJson(h as Map<String, dynamic>);
    l.hallOfFame[f.id] = f;
  }
  for (final e in ((j['schoolRecords'] as Map?) ?? const {}).entries) {
    l.schoolRecords[int.parse(e.key as String)] = {
      for (final r in (e.value as Map).entries) r.key as String: SchoolRecord.fromJson(r.value as Map<String, dynamic>),
    };
  }
  for (final a in (j['seasonAwards'] as List?) ?? const []) {
    l.seasonAwards.add(SeasonAwards.fromJson(a as Map<String, dynamic>));
  }
  for (final round in (j['nationalTournament'] as List?) ?? const []) {
    l.nationalTournament.add([
      for (final m in round as List) (home: l.schoolById[(m as List)[0] as int]!, away: l.schoolById[m[1] as int]!),
    ]);
  }

  for (final g in j['games'] as List) {
    l.games.add(gameFromJson(l, g as Map<String, dynamic>, playerById));
  }
  for (final m in (j['firstFour'] as List?) ?? const []) {
    l.firstFour.add((home: l.schoolById[(m as List)[0] as int]!, away: l.schoolById[m[1] as int]!));
  }
  l.firstFourPlayed = (j['firstFourPlayed'] as bool?) ?? true;
  for (final round in (j['nit'] as List?) ?? const []) {
    l.nit.add([
      for (final m in round as List) (home: l.schoolById[(m as List)[0] as int]!, away: l.schoolById[m[1] as int]!),
    ]);
  }
  for (final e in ((j['nitSeeds'] as Map?) ?? const {}).entries) {
    l.nitSeeds[int.parse(e.key as String)] = e.value as int;
  }

  for (final n in j['news'] as List) {
    final m = n as Map<String, dynamic>;
    final gi = m['game'] as int;
    final story = NewsStory(
      season: m['season'] as int,
      week: m['week'] as int,
      story: m['story'] as String,
      link: m['link'] as int,
      linktype: m['linktype'] as String,
      game: gi >= 0 && gi < l.games.length ? l.games[gi] : null,
      tournament: m['tournament'] as String?,
    );
    final r = m['recap'] as Map<String, dynamic>?;
    if (r != null) {
      story.recap = Recap(
        r['headline'] as String,
        r['lede'] as String,
        r['stats'] as String,
        RecapSource.values.byName(r['source'] as String),
      );
    }
    l.news.add(story);
  }
  // ids are never reused; an older save starts from the highest id it still knows
  l.lastPlayerId =
      (j['lastPlayerId'] as int?) ??
      [
        for (final h in l.playerHistory) h.player,
        ...l.hallOfFame.keys,
        for (final r in (j['playerRefs'] as List?) ?? const []) (r as List)[0] as int,
      ].fold<int>(0, math.max);
  for (final r in (j['playerRefs'] as List?) ?? const []) {
    final ref = PlayerRef.fromJson(r as List);
    l.playerRefs[ref.id] = ref;
  }
  if (j['archivedSeasons'] is List) {
    // SaveStore reads each sealed season's results file into archivedResults
    l.archivedSeasonsToRead.addAll((j['archivedSeasons'] as List).cast<int>());
    for (final e in ((j['careerRecords'] as Map?) ?? const {}).entries) {
      final v = e.value as List;
      l.careerRecordTally[int.parse(e.key as String)] = (v[0] as int, v[1] as int);
    }
    l.careerRecordLength = math.min((j['careerRecordGames'] as int?) ?? 0, l.games.length);
  } else {
    // format 1 kept every season in memory: seal the finished ones (the tally counts them all first)
    l.sealSeasonsThrough(l.userSeason - 1);
    l.migratedSave = true;
  }
  // NIL (added later): label an older save's buy games; one saved mid-recruiting gets its funds now
  if (j['buyGames'] is List) {
    for (final b in j['buyGames'] as List) {
      final game = BuyGame.fromJson(b as Map<String, dynamic>);
      // a save from before only 60+ programs paid guarantees: drop a mid-major's
      final oldRule = j['buyGamesRule'] == null;
      if (!oldRule || (l.schoolById[game.home]?.prestige ?? 0) >= Nil.buyHostPrestige) l.buyGames.add(game);
    }
  } else {
    l.recordBuyGames();
  }
  // a save from before the user's coaches were kept: the coach(es) flagged as the user's
  if (l.userCoachIds.isEmpty) {
    l.userCoachIds.addAll(l.coaches.where((c) => c.userCoach == 1).map((c) => c.id));
  }
  if (l.nilFund.isEmpty && l.userWeek >= Recruiting.recruitingWeek && l.userWeek <= Recruiting.recruitingReviewWeek) {
    l.grantNilFunds();
  }
  return l;
}

// minutes are fractional; two decimals is plenty and keeps saves ~3x smaller
num _compact(num v) {
  if (v is int) return v;
  final r = (v * 100).round();
  return r % 100 == 0 ? r ~/ 100 : r / 100;
}

List<num> _box(Map<String, num> b) => [for (final k in boxKeys) _compact(b[k] ?? 0)];

/// [past]: the game's season is over (other schools' player lines are dropped; archived, their
/// rosters too, as no box score of them shows a player).
Map<String, dynamic> gameToJson(League l, PlayedGame g, {bool? past}) {
  final over = past ?? g.season != l.userSeason;
  final mine = g.involves(l.userSchoolId);
  return {
    'season': g.season,
    'week': g.week,
    'home': g.home.id,
    'away': g.away.id,
    'hs': g.result.homeScore,
    'as': g.result.awayScore,
    'ot': g.result.overtimes,
    'hb': _box(g.result.homeBox),
    'ab': _box(g.result.awayBox),
    'hr': [
      if (!(past == true && !mine))
        for (final p in g.result.homeRoster) p.id,
    ],
    'ar': [
      if (!(past == true && !mine))
        for (final p in g.result.awayRoster) p.id,
    ],
    // players who didn't play have an all-zero line: not stored, rebuilt on load. Past seasons keep
    // player lines only for the user's games; other old games keep the score and team totals.
    'pb': {
      if (!over || mine)
        for (final e in g.result.playerBox.entries)
          if (e.value.values.any((v) => v != 0)) '${e.key}': _box(e.value),
    },
    if (mine)
      'feed': [
        for (final f in g.result.feed) [f.half, f.time, f.homeScore, f.awayScore, f.school, f.event],
      ],
  };
}

/// A saved game; roster players not in [playerById] (they have left the league) are dropped.
PlayedGame gameFromJson(League l, Map<String, dynamic> m, Map<int, Player> playerById) {
  Map<String, num> unbox(List b) => {for (var i = 0; i < boxKeys.length; i++) boxKeys[i]: b[i] as num};
  final feed = [
    for (final f in (m['feed'] as List?) ?? const [])
      FeedEvent(f[0] as int, f[1] as int, f[2] as int, f[3] as int, f[4] as int, f[5] as String),
  ];
  List<Player> roster(String k) => [
    for (final id in m[k] as List)
      if (playerById[id] != null) playerById[id]!,
  ];
  final result = GameResult(
    home: l.schoolById[m['home'] as int]!,
    away: l.schoolById[m['away'] as int]!,
    homeScore: m['hs'] as int,
    awayScore: m['as'] as int,
    homeBox: unbox(m['hb'] as List),
    awayBox: unbox(m['ab'] as List),
    homeRoster: roster('hr'),
    awayRoster: roster('ar'),
    playerBox: {
      for (final id in [...m['hr'] as List, ...m['ar'] as List]) id as int: zeroBox,
      for (final e in (m['pb'] as Map).entries) int.parse(e.key as String): unbox(e.value as List),
    },
    feed: feed,
    overtimes: m['ot'] as int,
  );
  return PlayedGame(m['season'] as int, m['week'] as int, result);
}

// A played game's JSON depends only on the game, whether its season is over, and the user's school
// (which old games keep player lines), so each is encoded once and reused by every later save.
final _gameText = Expando<({int userSchool, bool past, String text})>();
// Former players never change once they leave.
final _playerText = Expando<String>();

/// The save split for [SaveStore]: everything but the archived games and former players as a map,
/// plus those two as encoded JSON arrays built from per-item caches, so a weekly autosave no longer
/// rebuilds and re-encodes every box score of every past season. [spliceSave] joins them into the
/// same JSON [leagueToSave] gives.
({Map<String, dynamic> rest, String games, String formerPlayers}) leagueSaveParts(League l) {
  final games = StringBuffer('[');
  for (var i = 0; i < l.games.length; i++) {
    final g = l.games[i];
    final past = g.season != l.userSeason;
    var hit = _gameText[g];
    if (hit == null || hit.userSchool != l.userSchoolId || hit.past != past) {
      hit = (userSchool: l.userSchoolId, past: past, text: jsonEncode(gameToJson(l, g)));
      _gameText[g] = hit;
    }
    if (i > 0) games.write(',');
    games.write(hit.text);
  }
  games.write(']');
  final former = StringBuffer('[');
  var first = true;
  for (final p in l.formerPlayers.values) {
    if (!first) former.write(',');
    first = false;
    former.write(_playerText[p] ??= jsonEncode(p.toJson()));
  }
  former.write(']');
  return (rest: leagueToSave(l, archived: false), games: games.toString(), formerPlayers: former.toString());
}

/// Joins [leagueSaveParts] (encoded [rest] plus the two arrays) into one JSON document.
String spliceSave(String rest, String games, String formerPlayers) =>
    '${rest.substring(0, rest.length - 1)},"games":$games,"formerPlayers":$formerPlayers}';
