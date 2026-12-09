import 'dart:math' as math;

import 'archive.dart';
import 'legacy.dart';
import 'midseason.dart';
import 'awards.dart';
import '../create/league_create.dart';
import '../create/schedule_create.dart';
import '../data/game_data.dart';
import '../engine/game_engine.dart';
import '../model/coach.dart';
import '../model/player.dart';
import '../model/school.dart';
import '../util/helpers.dart';
import '../model/recruit.dart';
import 'carousel.dart';
import 'history.dart';
import 'nil.dart';
import 'nit.dart';
import 'recruiting.dart';
import 'selection.dart';
import 'transfers.dart';
import 'rankings.dart';
import 'realignment.dart';
import 'rivalry_heat.dart';

/// A finished game in the archive (the original `archiveGames` / `schoolGames` rows).
class PlayedGame {
  PlayedGame(this.season, this.week, this.result);
  final int season;
  final int week;
  final GameResult result;
  School get home => result.home;
  School get away => result.away;
  bool involves(int schoolId) => home.id == schoolId || away.id == schoolId;
  bool wonBy(int schoolId) => result.winner.id == schoolId;
}

/// A news row (the original `news` table: season, week, story, link, linktype).
class NewsStory {
  NewsStory({
    required this.season,
    required this.week,
    required this.story,
    required this.link,
    required this.linktype,
    this.game,
    this.tournament,
  });
  final int season, week;
  final String story;
  final int link;
  final String linktype; // 'Game', 'School', 'Player', 'Coach'
  final PlayedGame? game;

  /// Set on a tournament champion's story: 'national' or the conference name. The story then recaps
  /// the whole tournament (news/tournament_facts.dart); [game] is the final.
  final String? tournament;

  /// Enhanced News recap, written on first open and cached (type lives in news/news_ai.dart).
  Object? recap;
}

/// Calendar from getOffseasonWeek (files/global_variables.dart).
const weekNames = {
  0: 'Preseason',
  31: 'Conference First Round',
  32: 'Conference Quarterfinals',
  33: 'Conference Semifinals',
  34: 'Conference Final',
  35: 'National First Round',
  36: 'National Second Round',
  37: 'National Super Sixteen',
  38: 'National Excellent Eight',
  39: 'National Finishing Four',
  40: 'National Terrific Two',
  41: 'Championship Parade',
  42: 'coachprogress',
  43: 'carousel',
  44: 'draft',
  45: 'recruiting',
  46: 'recruiting',
  47: 'recruiting',
  48: 'recruiting review',
  49: 'custom schedule',
};
const regularSeasonFinaleWeek = 30;
const conferenceChampionshipWeek = 34;
const nationalChampionshipWeek = 40;
const coachProgressWeek = 42;

String weekName(int week) => weekNames[week] ?? 'Week $week';

/// NewSettings: Lite Mode (128 schools), Auto Upgrade, Unlimited Age.
class GameOptions {
  const GameOptions({this.liteMode = false, this.autoUpgrade = false, this.unlimitedAge = false});
  final bool liteMode, autoUpgrade, unlimitedAge;

  GameOptions copyWith({bool? autoUpgrade, bool? unlimitedAge}) => GameOptions(
    liteMode: liteMode,
    autoUpgrade: autoUpgrade ?? this.autoUpgrade,
    unlimitedAge: unlimitedAge ?? this.unlimitedAge,
  );
}

/// The coach built on the Create Coach screen (NewCoachState.f5 + appearance).
class UserCoachSetup {
  UserCoachSetup({
    this.firstname = '',
    this.lastname = '',
    this.suffixname = '',
    required this.appearance,
    this.offensiveScheme = 1,
    this.defensiveScheme = 1,
  });
  String firstname, lastname, suffixname, appearance;
  int offensiveScheme, defensiveScheme;

  String get name => '$firstname $lastname${suffixname.isNotEmpty ? ' $suffixname' : ''}';

  /// The original user coach starts at age 30, no experience, 70 in every coaching rating (NewCoachState.initState).
  void applyTo(Coach c, School s) {
    c
      ..firstname = firstname
      ..lastname = lastname
      ..suffixname = suffixname
      ..name = name
      ..appearance = appearance
      ..age = 30
      ..careerExperience = 0
      ..schoolExperience = 0
      ..hotseat = false
      ..off = 70
      ..def = 70
      ..dev = 70
      ..rec = 70
      ..offensiveScheme = offensiveScheme
      ..defensiveScheme = defensiveScheme
      ..initialPrestige = s.prestige
      ..schools = s.id.toString();
  }
}

/// League state: the original keeps this in the `Cache` object plus SQLite tables.
class League {
  League._(this.data, this.rng);

  /// Rebuilds a league from a save (league/save_codec.dart fills in the rest).
  League.restore(this.data, this.rng, {required this.seed});

  /// Seed the league was created with; saved so a loaded game keeps a reproducible stream.
  int seed = 0;

  /// Save slot (the original `Saves.id`); assigned on first save.
  int? saveId;
  DateTime? dateCreated;

  final GameData data;
  final Rng rng;
  late List<School> schools;
  late Map<int, School> schoolById;
  late List<Conference> conferences;
  late Map<int, List<Player>> rosters;
  late List<Coach> coaches;
  late Map<int, Coach> coachBySchool;
  late List<List<Matchup>> schedule;
  late int userSchoolId;
  int userWeek = 1;

  /// Seasons count from 1; the original shows them as `userSeason + 2018` ("Week 38 - 2027").
  int userSeason = 1;
  int get seasonYear => userSeason + 2018;
  final List<PlayedGame> games = [];

  /// Season history (written at the end of each season, see league/offseason.dart).
  final List<SchoolSeason> schoolHistory = [];
  final List<LeagueSeason> leagueHistory = [];

  /// Every player's past seasons (the player page's History).
  final List<PlayerSeason> playerHistory = [];

  /// Conference moves, announced and made (league/realignment.dart).
  final List<Realignment> realignments = [];

  /// This season's mid-season tournaments (league/midseason.dart), and next season's while the user picks
  /// one on Custom Schedule (null otherwise). Saved.
  List<MidseasonEvent> events = [];
  List<MidseasonEvent>? plannedEvents;

  /// This season's other neutral-site games (showcases, the user's neutral picks; MidseasonEvents.siteKey).
  Set<int> neutralSiteKeys = {};

  /// Conferences inviting the user's school, waiting for the user's answer (null: none), and the season
  /// of the last realignment wave (a declined invitation counts as one). Saved.
  ConferenceInvitation? conferenceInvitation;
  int realignmentWaveSeason = 0;

  /// Rivalry heat by school pair (league/rivalry_heat.dart).
  final Map<int, double> rivalryHeat = {};

  /// [rivalryHeat] has been built (from history, for a save made before it existed).
  bool rivalryHeatSeeded = false;

  /// The highest rivalry heat level announced to the user, by school pair (rivalry_heat.dart).
  final Map<int, int> rivalryNoticed = {};

  /// This offseason's NBA draft (weeks 44-49).
  final List<DraftPick> draft = [];

  /// This season's national ranking after each simulated week (the school page's ranking chart).
  final Map<int, List<int>> weeklyRanks = {};

  /// This class's walk-ons (committed without a scholarship).
  final Set<int> walkOns = {};

  /// Recruiting stories waiting for the recruit's commit (they link to the new player).
  final Map<int, String> pendingRecruitNews = {};

  /// Earlier seasons' drafts (the school page's Drafted Players).
  final List<DraftPick> draftHistory = [];

  /// Coach Progress: upgrade points the user still has to spend this offseason.
  int userUpgradePoints = 0;

  /// Program investments bought this offseason with upgrade points (league/investments.dart). Saved.
  final Map<String, int> userInvestments = {};

  /// Points spent per rating this offseason, so Coach Progress can take them back (not in the original,
  /// whose upgrades were final). Cleared when new points are earned and when the season starts.
  final Map<String, int> userUpgradeSpent = {};

  /// This year's recruiting class (Save..Recruits), created with the season.
  final List<Recruit> recruits = [];

  /// Recruitment by recruit id (Save..SchoolsRecruiting).
  final Map<int, List<Target>> targets = {};

  /// The user's unspent recruiting points.
  int userBudget = 0;

  /// Recruits the user has put points or an NIL offer on this cycle (the Commits tab's "Lost"); the
  /// user's school is also listed automatically as a suitor of many recruits, which doesn't count.
  final Set<int> userRecruited = {};

  /// Every coach the user has played as (the original's userCoachIDs): retiring and continuing as a new
  /// coach adds one. The User Record counts all of them.
  final Set<int> userCoachIds = {};

  /// The user's players who entered the transfer portal this offseason (player ids), for the
  /// recruiting screen's Portal tab.
  final List<int> userTransfersOut = [];

  /// The school the user just left for another job (-1 otherwise): at the next retention some of its
  /// players enter the portal wanting to follow him. Saved.
  int userFormerSchoolId = -1;

  /// Transfer recruits (recruit ids) who want to follow the user from his old school: more interested
  /// in his school, but still recruited like anyone. Cleared at the next retention. Saved.
  final Set<int> coachFollowers = {};

  /// Retention finished and the user hasn't seen who left yet (the summary dialog shows on the
  /// recruiting screen, so an app killed in between still shows it). Saved.
  bool transferSummaryPending = false;

  /// Counts the recruiting formulas would otherwise redo for every recruit (league/recruiting.dart),
  /// kept during one recruiting pass and updated as recruits commit. Not saved.
  RecruitingCache? recruitingCache;

  /// Off to check the cache gives the same results (tests).
  static bool useRecruitingCache = true;

  /// Retention and transfers (league/transfers.dart): the offseason step between the draft and
  /// recruiting ('retention' or null), the user's players at risk, and the players in the transfer portal
  /// (off their rosters, in the recruiting class as transfers) by id.
  String? offseasonStep;
  final List<NilAsk> nilAsks = [];
  final Map<int, Player> portalPlayers = {};

  /// NIL (league/nil.dart): each school's fund in thousands of dollars, this season's buy games, the
  /// deals signed (player id -> thousands) and where the user's fund came from this offseason.
  final Map<int, int> nilFund = {};
  final List<BuyGame> buyGames = [];
  final Map<int, int> nilDeals = {};
  final Map<String, int> userNilReport = {};

  /// Training (week 44, Auto Upgrade off): each returning player's points and how the user spent them.
  final Map<int, int> trainingPoints = {};
  final Map<int, Map<String, int>> trainingSpent = {};

  /// Hall of Fame by player id (legacyUpdate) and each school's records (updateSchoolsRecords).
  final Map<int, HallOfFamer> hallOfFame = {};
  final Map<int, Map<String, SchoolRecord>> schoolRecords = {};

  /// Awards handed out at the end of week 34 (league/awards.dart), national and per conference.
  final List<SeasonAwards> seasonAwards = [];

  /// The coaching carousel while it is open (week 43).
  CarouselWeek? carousel;

  /// Players who have left (graduated, drafted) this offseason; sealing the season archives them.
  final Map<int, Player> formerPlayers = {};

  /// Sealed seasons (league/archive.dart): each one's results, kept in memory; the seasons the next save
  /// still has to write; the archived award winners; how to read an archived season back; and the last
  /// few seasons read back.
  final Map<int, SeasonResults> archivedResults = {};
  final List<SeasonArchive> pendingArchives = [];
  final Map<int, PlayerRef> playerRefs = {};
  Future<Map<String, dynamic>?> Function(int season)? archiveReader;
  final Map<int, ArchivedSeason> archiveCache = {};

  /// Sealed seasons the loaded save lists (SaveStore reads their results files into [archivedResults]);
  /// kept so a later save lists them even if a file could not be read.
  final List<int> archivedSeasonsToRead = [];

  /// The highest player id handed out; ids are never reused. (The next id used to be the highest on a
  /// roster + 1, so a newcomer could take the id of a player who had just left, mixing their history,
  /// career record and box scores.)
  int lastPlayerId = 0;

  void _syncPlayerIds() {
    for (final r in rosters.values) {
      for (final p in r) {
        if (p.id > lastPlayerId) lastPlayerId = p.id;
      }
    }
    for (final id in [...formerPlayers.keys, ...portalPlayers.keys]) {
      if (id > lastPlayerId) lastPlayerId = id;
    }
  }

  /// A new player's id.
  int newPlayerId() {
    _syncPlayerIds();
    return ++lastPlayerId;
  }

  /// The id the next player would get (the recruiting class numbers its recruits from it).
  int peekPlayerId() {
    _syncPlayerIds();
    return lastPlayerId + 1;
  }

  /// Loaded from a save made before the archive: the first save keeps a copy of the old file.
  bool migratedSave = false;

  /// The offseason (week 41 on): the season is over.
  bool get inOffseason => userWeek > nationalChampionshipWeek;
  final List<NewsStory> news = [];

  /// The dashboard's Notifications: unread stories by index into [news] (tournament champions; not in
  /// the original, whose dropdown only listed training and bracket notices).
  final List<int> notifications = [];
  void _notify() => notifications.add(news.length - 1);
  GameOptions options = const GameOptions();

  School get userSchool => schoolById[userSchoolId]!;

  /// The user's coach; after retiring (a new coach in the same universe) he may be between jobs
  /// for the rest of the carousel, so fall back to the coach flagged as the user's.
  /// The "256" in the original's rank formulas (the worst national rank of the built-in universe; Lite
  /// Mode kept it too). A custom universe of any size uses its own school count.
  int get rankScale => data.isCustom ? schools.length : 256;

  Coach get userCoach {
    final c = coachBySchool[userSchoolId];
    if (c != null && c.userCoach == 1) return c;
    return coaches.firstWhere((c) => c.userCoach == 1);
  }

  /// New game: createSave + createNationalSchedule.
  static League create(
    GameData data, {
    required int userSchoolId,
    int? seed,
    UserCoachSetup? coach,
    GameOptions options = const GameOptions(),
  }) {
    final actualSeed = seed ?? DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
    final l = League._(data, Rng(actualSeed))..seed = actualSeed;
    l.options = options;
    final f = LeagueFactory(data, l.rng);
    l.schools = f.createSchools();
    // Lite Mode trims the built-in universe to 128; a custom universe keeps every school
    if (options.liteMode && !data.isCustom) l.schools = l.schools.where((s) => s.id < 128).toList();
    l.schoolById = {for (final s in l.schools) s.id: s};
    var nextId = 0;
    final all = <Player>[];
    for (final s in l.schools) {
      nextId = f.createRoster(s, all, nextId);
    }
    l.rosters = {for (final s in l.schools) s.id: []};
    for (final p in all) {
      l.rosters[p.schoolid]!.add(p);
    }
    l.lastPlayerId = nextId - 1;
    l.events = l.planEvents();
    final factory = ScheduleFactory(l.rng);
    l.schedule = factory.create(l.schools, liteMode: options.liteMode, events: l.eventFields);
    l.keepNeutralSites(factory);
    l.recordBuyGames();
    l.coaches = [];
    var coachId = 0;
    for (final s in l.schools) {
      final c = f.createCoachInit(s, coachId++, l.rng.randomFromList(l.schools)!.id);
      if (s.id == userSchoolId) {
        c.userCoach = 1;
        l.userCoachIds.add(c.id);
        if (coach != null) coach.applyTo(c, s);
      }
      l.coaches.add(c);
    }
    l.coachBySchool = {for (final c in l.coaches) c.schoolid: c};
    f.rankSchools(l.schools);
    l.conferences = f.createConferences(l.schools);
    l.userSchoolId = userSchoolId;
    l.ensureRecruitingClass();
    return l;
  }

  bool get regularSeasonOver => userWeek > regularSeasonFinaleWeek;

  /// Weeks 31-34.
  bool get inConferenceTournament => userWeek > regularSeasonFinaleWeek && userWeek <= conferenceChampionshipWeek;

  /// Weeks 35-40.
  bool get inNationalTournament => userWeek > conferenceChampionshipWeek && userWeek <= nationalChampionshipWeek;

  bool get inTournament => inConferenceTournament || inNationalTournament;

  /// The weeks this build can simulate: the whole season through the national title game. The
  /// offseason (week 41 on) is not ported yet.
  bool get canSimWeek => userWeek <= nationalChampionshipWeek;

  /// National tournament bracket (Save..Tournament): one list of games per round (round 1 = week 35
  /// ... round 6 = week 40). Game ids run on across rounds (0-31, 32-47, ... 62), as in the original.
  final List<List<Matchup>> nationalTournament = [];

  /// This season's First Four (not in the original): the play-in games for the last four places in the
  /// bracket (the four lowest at-large teams and the four lowest automatic bids, in pairs). Set at
  /// selection, they are their own round at the start of week 35, before the First Round; until then
  /// the bracket holds each pair's first school in its slot.
  final List<Matchup> firstFour = [];
  bool firstFourPlayed = true;

  /// This season's NIT (league/nit.dart; not in the original): one list of games per round, round 1 in
  /// week 35, winners of neighbouring games meeting next; and each school's seed in its bracket.
  final List<List<Matchup>> nit = [];
  final Map<int, int> nitSeeds = {};

  /// Week 35 with the First Four still to play.
  bool get firstFourPending => !firstFourPlayed && userWeek == conferenceChampionshipWeek + 1;

  /// [schoolId]'s First Four game this season, if it is in one.
  Matchup? firstFourOf(int schoolId) =>
      firstFour.where((m) => m.home.id == schoolId || m.away.id == schoolId).firstOrNull;

  /// A First Four game, once played.
  PlayedGame? firstFourGame(Matchup m) {
    for (final g in _thisSeasonOf(m.home.id).reversed) {
      if (g.week == conferenceChampionshipWeek + 1 && g.involves(m.away.id)) return g;
    }
    return null;
  }

  /// The current week's name ("First Four" while it is still to play).
  String get currentWeekName => firstFourPending ? 'First Four' : weekName(userWeek);

  /// Conference tournament brackets (Save..ConferenceTournament): per conference, one list of
  /// games per round (round 1 = week 31 ... round 4 = week 34), home team first.
  final Map<String, List<List<Matchup>>> conferenceTournament = {};

  /// Games of [week]: the national schedule, or the conference tournament round.
  List<Matchup> weekGames(int week) {
    if (week >= 1 && week <= regularSeasonFinaleWeek && week <= schedule.length) return schedule[week - 1];
    if (week > regularSeasonFinaleWeek && week <= conferenceChampionshipWeek) {
      final round = week - regularSeasonFinaleWeek;
      return [
        for (final rounds in conferenceTournament.values)
          if (rounds.length >= round)
            for (final m in rounds[round - 1])
              if (m.home.id != m.away.id) m,
      ];
    }
    if (week > conferenceChampionshipWeek && week <= nationalChampionshipWeek) {
      final round = week - conferenceChampionshipWeek;
      final games = nationalTournament.length >= round ? nationalTournament[round - 1] : const <Matchup>[];
      // the First Four (still to play) comes first; a school in it finds that game before the bracket slot;
      // the NIT is played alongside
      return [if (round == 1 && !firstFourPlayed) ...firstFour, ...games, ...nitGames(week)];
    }
    return const [];
  }

  List<Matchup> get thisWeek => canSimWeek ? weekGames(userWeek) : const [];

  Matchup? scheduledGame(int schoolId, int week) {
    for (final m in weekGames(week)) {
      if (m.home.id == schoolId || m.away.id == schoolId) return m;
    }
    return null;
  }

  // [games] holds the seasons not yet sealed into the archive and is appended to in season order, so
  // this season's games are its tail. Lookups go through a per-school index of that tail instead of
  // scanning every game ever played, which made each season slower than the last.
  final Map<int, List<PlayedGame>> _seasonBySchool = {};
  int _indexedSeason = -1, _indexedLength = 0;

  /// After games leave [games] (sealed into the archive): rebuild the season index from scratch.
  void resetGameIndexes() {
    _seasonBySchool.clear();
    _indexedSeason = -1;
    _indexedLength = 0;
    _compactedFeeds = 0;
  }

  /// Index of the first game of this season in [games].
  int get thisSeasonStart {
    var i = games.length;
    while (i > 0 && games[i - 1].season == userSeason) {
      i--;
    }
    return i;
  }

  /// This season's games, in order.
  Iterable<PlayedGame> get thisSeasonGames => games.skip(thisSeasonStart);

  List<PlayedGame> _thisSeasonOf(int schoolId) {
    if (_indexedSeason != userSeason || games.length < _indexedLength) {
      _seasonBySchool.clear();
      _indexedSeason = userSeason;
      _indexedLength = thisSeasonStart;
    }
    for (; _indexedLength < games.length; _indexedLength++) {
      final g = games[_indexedLength];
      if (g.season != userSeason) continue;
      _seasonBySchool.putIfAbsent(g.home.id, () => []).add(g);
      _seasonBySchool.putIfAbsent(g.away.id, () => []).add(g);
    }
    return _seasonBySchool[schoolId] ?? const [];
  }

  // [schoolHistory] is append-only too (256 rows a season); per-school lookups go through this index
  // rather than scanning every row, which recruiting does for every recruit x school pair.
  final Map<int, List<SchoolSeason>> _historyBySchool = {};
  int _historyIndexed = 0;
  SchoolSeason? _historyFirst, _historyLast;

  /// [schoolId]'s history rows, oldest season first.
  List<SchoolSeason> historyOf(int schoolId) {
    // anything but an append (an edit or removal) moves the rows at the indexed boundary: rebuild
    if (_historyIndexed > 0 &&
        (schoolHistory.length < _historyIndexed ||
            !identical(schoolHistory.first, _historyFirst) ||
            !identical(schoolHistory[_historyIndexed - 1], _historyLast))) {
      _historyBySchool.clear();
      _historyIndexed = 0;
    }
    for (; _historyIndexed < schoolHistory.length; _historyIndexed++) {
      final h = schoolHistory[_historyIndexed];
      _historyBySchool.putIfAbsent(h.school, () => []).add(h);
    }
    if (schoolHistory.isNotEmpty) {
      _historyFirst = schoolHistory.first;
      _historyLast = schoolHistory.last;
    }
    final rows = _historyBySchool[schoolId];
    if (rows == null) return const [];
    // rows are added season by season; keep them sorted in case a save lists them out of order
    for (var i = 1; i < rows.length; i++) {
      if (rows[i].season < rows[i - 1].season) {
        rows.sort((a, b) => a.season.compareTo(b.season));
        break;
      }
    }
    return rows;
  }

  // getPlayersCareerRecord's running tally (legacy.dart), extended as games are added.
  final Map<int, (int, int)> careerRecordTally = {};
  int careerRecordLength = 0;

  /// The last game [schoolId] played this season.
  PlayedGame? lastGame(int schoolId) => _thisSeasonOf(schoolId).lastOrNull;

  /// isSchoolEliminated / eliminated(): lost its last game after week 31, or the season is
  /// over (week 41+).
  /// The original reads the school's schedule rows, which include the upcoming game, so a school
  /// with a game still to play this week (an at-large bid after a conference tournament loss) is
  /// not eliminated.
  bool isSchoolEliminated(int schoolId) {
    if (userWeek < 41 && scheduledGame(schoolId, userWeek) != null && playedGame(schoolId, userWeek) == null) {
      return false;
    }
    final last = lastGame(schoolId);
    if (last == null) return false;
    if (!last.wonBy(schoolId) && userWeek > 31) return true;
    return userWeek >= 41;
  }

  bool get userEliminated => isSchoolEliminated(userSchoolId);

  PlayedGame? playedGame(int schoolId, int week, {int? season}) {
    if (season == null || season == userSeason) {
      for (final g in _thisSeasonOf(schoolId).reversed) {
        if (g.week == week) return g;
      }
      return null;
    }
    for (final g in games.reversed) {
      if (g.week == week && g.involves(schoolId) && g.season == season) return g;
    }
    return null;
  }

  List<PlayedGame> seasonGames(int schoolId) => List.of(_thisSeasonOf(schoolId));

  /// getSchoolMomentum (functions/school.dart).
  double momentum(School school) {
    final played = seasonGames(school.id);
    if (played.isEmpty || userWeek >= coachProgressWeek) return 0;
    final lastWin = played.last.wonBy(school.id);
    var streak = 0;
    var broken = false;
    var last5 = 0;
    final rev = played.reversed.toList();
    for (var i = 0; i < rev.length; i++) {
      final same = rev[i].wonBy(school.id) == lastWin;
      if (!broken) {
        if (same) {
          streak++;
        } else {
          broken = true;
        }
      }
      if (i < 5) last5 += same ? 1 : -1;
    }
    return (lastWin ? 0.5 : -0.5) * streak + 0.5 * last5 + (school.ssnw - played.length) / 10.0;
  }

  /// schoolSeed: projected seed from the national ranking until conference play ends.
  /// Before selection the projected seed (the selection rules with today's conference leaders as the
  /// automatic bids; the original projected anyone in the top 64), then the real one.
  int? schoolSeed(School s) {
    if (userWeek <= conferenceChampionshipWeek) return projectedSeed(s).seed;
    return s.seed == 0 ? null : s.seed;
  }

  /// The seed as the screens show it: "5", "11 (First Four)", "First Four Out", "Out" before selection;
  /// the seed or "N/A" after.
  String seedLabel(School s) {
    if (userWeek <= conferenceChampionshipWeek) return projectedSeed(s).label;
    if (s.seed != 0 && !firstFourPlayed && firstFourOf(s.id) != null) return '${s.seed} (First Four)';
    return s.seed == 0 ? 'N/A' : '${s.seed}';
  }

  /// [week]: the week the game is filed under (the First Four is played at selection, filed in week 35).
  GameResult playGame(Matchup m, {bool live = false, int? week}) {
    final engine = GameEngine(rng, userWeek: userWeek, momentum: momentum);
    final neutral = isNeutralSite(week ?? userWeek, m.home.id, m.away.id);
    // simConferenceTournament passes both schools' conference seeds to gameEngine,
    // simNationalTournament their national seeds (schoolSeed)
    final conf = inConferenceTournament, nat = inNationalTournament;
    final r = engine.play(
      m.home,
      m.away,
      coachBySchool[m.home.id]!,
      coachBySchool[m.away.id]!,
      rosters[m.home.id]!,
      rosters[m.away.id]!,
      homeSeed: conf ? m.home.conferenceRanking : (nat ? m.home.seed : 0),
      awaySeed: conf ? m.away.conferenceRanking : (nat ? m.away.seed : 0),
      live: live,
      neutral: neutral,
    );
    _postgame(r);
    final played = PlayedGame(userSeason, week ?? userWeek, r);
    ensureRivalryHeat(); // before this game joins the results it replays
    games.add(played);
    _gameNews(played);
    rivalryGameHeat(played);
    return r;
  }

  /// simWeek / simConferenceTournament: every game of the current week, the ranking update
  /// (simWeekUpdate), then the bracket step, then advance the week.
  ///  * week 30: conferenceTournamentBuild
  ///  * weeks 31-33: conferenceTournamentAdvance
  ///  * week 34: nationalTournamentBuild (conference champions, then the field)
  ///  * weeks 35-39: nationalTournamentAdvance
  ///  * week 40: the national champion
  List<GameResult> simWeek({bool liveUserGame = false}) {
    if (!canSimWeek) return const [];
    if (firstFourPending) return _playFirstFour(liveUserGame: liveUserGame);
    final tournament = inConferenceTournament, national = inNationalTournament;
    final results = <GameResult>[];
    for (final m in thisWeek) {
      // a game already watched live from the bracket ("Watch Game Live") is not replayed
      final earlier = playedGame(m.home.id, userWeek);
      if (earlier != null) {
        results.add(earlier.result);
        continue;
      }
      final isUser = m.home.id == userSchoolId || m.away.id == userSchoolId;
      results.add(playGame(m, live: liveUserGame && isUser));
    }
    updateRankings(conference: tournament, national: national);
    for (final s in schools) {
      (weeklyRanks[s.id] ??= []).add(s.nationalRanking);
    }
    if (isEventWeek(userWeek)) advanceEvents(userWeek);
    if (userWeek == regularSeasonFinaleWeek) {
      _buildConferenceTournament();
    } else if (tournament && userWeek < conferenceChampionshipWeek) {
      _advanceConferenceTournament();
    } else if (userWeek == conferenceChampionshipWeek) {
      _crownConferenceChampions();
      _buildNationalTournament();
      buildNit();
      awardsUpdate();
    }
    if (isNitWeek(userWeek)) advanceNit(userWeek);
    if (national && userWeek < nationalChampionshipWeek) {
      _advanceNationalTournament();
    } else if (userWeek == nationalChampionshipWeek) {
      _crownNationalChampion();
    }
    userWeek++;
    compactGames();
    return results;
  }

  /// Games already trimmed by [compactGames] (the list only grows) and the season their player lines
  /// were last trimmed for.
  int _compactedFeeds = 0;
  int _compactedBoxSeason = 0;

  /// Frees, in memory, what saves drop anyway, so a long session uses no more than a freshly loaded one
  /// (each season kept ~500 MB of play-by-play in a Division I-sized universe): the play-by-play of other
  /// schools' games once played (a game being watched keeps its own copy), and the player lines of other
  /// schools' games from past seasons (the score and team totals stay).
  void compactGames() {
    for (var i = _compactedFeeds; i < games.length; i++) {
      final g = games[i];
      if (!g.involves(userSchoolId) && g.result.feed.isNotEmpty) g.result.feed = const [];
    }
    _compactedFeeds = games.length;
    if (_compactedBoxSeason == userSeason) return;
    for (final g in games) {
      if (g.season >= userSeason || g.involves(userSchoolId)) continue;
      final box = g.result.playerBox;
      for (final id in box.keys.toList()) {
        if (!identical(box[id], zeroBox)) box[id] = zeroBox;
      }
    }
    _compactedBoxSeason = userSeason;
  }

  /// simConferenceTournamentEnd ("Sim Tournament"): plays the remaining rounds.
  void simConferenceTournamentToEnd() {
    while (inConferenceTournament) {
      simWeek();
    }
  }

  /// simNationalTournamentEnd ("Sim Tournament" in weeks 35-40).
  void simNationalTournamentToEnd() {
    while (inNationalTournament) {
      simWeek();
    }
  }

  /// "Sim Tournament": whichever tournament is on.
  void simTournamentToEnd() => inConferenceTournament ? simConferenceTournamentToEnd() : simNationalTournamentToEnd();

  /// nationalTournamentBuild (after the conference champions):
  ///  * the field is the top 64 by national ranking. Conference champions outside it replace the
  ///    lowest-ranked at-large schools (champions already in the bottom slots are skipped) and are
  ///    added at the end, best-ranked first, without re-sorting.
  ///  * seed = floor(field index / 4) + 1 (0 for schools not in the field).
  ///  * round 1: field[i] hosts field[63 - i]. Game i's region is North for i % 8 in {0, 7}, East {1, 6},
  ///    South {2, 5}, West {3, 4}: an S-curve.
  ///  * tournament appearances for every school and coach in the field; the seed or "no bid" news.
  void _buildNationalTournament() {
    // selection (league/selection.dart): 68 teams; the First Four pairs are played as their own round
    // (week 35, before the First Round), so the bracket holds each pair's first school for now
    final picked = selectField();
    final field = <School>[];
    final me = userSchool;
    firstFour.clear();
    for (final slot in picked.slots) {
      field.add(slot.first);
      if (slot.length > 1) firstFour.add((home: slot[0], away: slot[1]));
    }
    firstFourPlayed = firstFour.isEmpty;
    for (final s in schools) {
      final i = field.indexOf(s);
      s.seed = i < 0 ? 0 : i ~/ 4 + 1;
    }
    for (final m in firstFour) {
      m.away.seed = m.home.seed; // both play for the slot's seed line
    }
    for (final s in [...field, for (final m in firstFour) m.away]) {
      s.tournamentAppearances++;
      coachBySchool[s.id]!.tournamentAppearances++;
    }
    nationalTournament
      ..clear()
      ..add([for (var i = 0; i < 32; i++) (home: field[i], away: field[63 - i])]);
    final mine = firstFourOf(me.id);
    if (mine != null) {
      final opp = mine.home.id == me.id ? mine.away : mine.home;
      _news('You are a ${me.seed} seed in the First Four against ${opp.school}.');
      _notify();
    } else if (field.contains(me)) {
      _news('You are a ${me.seed} seed in the National Tournament.');
    } else {
      _news('You have not received a bid to the National Tournament.');
    }
  }

  /// The First Four (week 35, before the First Round): its games, then each winner takes its pair's
  /// place in the bracket; the results go to Notifications.
  List<GameResult> _playFirstFour({bool liveUserGame = false}) {
    final results = <GameResult>[];
    final played = <PlayedGame>[];
    for (final m in firstFour) {
      var g = firstFourGame(m); // already watched live from the bracket
      if (g == null) {
        playGame(m, live: liveUserGame && (m.home.id == userSchoolId || m.away.id == userSchoolId));
        g = firstFourGame(m)!;
      }
      results.add(g.result);
      played.add(g);
    }
    final round = nationalTournament.first;
    for (final g in played) {
      final w = g.result.winner, l = g.result.loser;
      for (var i = 0; i < round.length; i++) {
        final x = round[i];
        if (x.away.id == l.id || x.away.id == w.id) {
          round[i] = (home: x.home, away: w);
        } else if (x.home.id == l.id || x.home.id == w.id) {
          round[i] = (home: w, away: x.away);
        }
      }
      if (g.involves(userSchoolId)) {
        final r = g.result;
        final ws = r.homeWon ? r.homeScore : r.awayScore, ls = r.homeWon ? r.awayScore : r.homeScore;
        _news(
          g.wonBy(userSchoolId)
              ? 'You beat ${l.school} $ws-$ls in the First Four.'
              : 'You lost to ${w.school} $ws-$ls in the First Four.',
        );
      }
    }
    String line(PlayedGame g) {
      final r = g.result;
      final ws = r.homeWon ? r.homeScore : r.awayScore, ls = r.homeWon ? r.awayScore : r.homeScore;
      return '${r.winner.school} $ws, ${r.loser.school} $ls';
    }

    if (played.isNotEmpty) {
      news.add(
        NewsStory(
          season: userSeason,
          week: userWeek,
          story: 'First Four: ${played.map(line).join('; ')}.',
          link: played.first.home.id,
          linktype: 'School',
        ),
      );
      _notify();
    }
    firstFourPlayed = true;
    compactGames();
    return results;
  }

  /// nationalTournamentAdvance: winners paired outside-in like the conference tournament, which keeps
  /// each region together until the Finishing Four (North vs. West, South vs. East). The Excellent
  /// Eight winners are credited with a Final Four (school and coach; the original's double write to
  /// the database is not repeated here).
  void _advanceNationalTournament() {
    final round = userWeek - conferenceChampionshipWeek;
    if (nationalTournament.length != round) return;
    final winners = <School>[];
    var userPlayed = false, userWon = false;
    for (final m in nationalTournament[round - 1]) {
      final g = playedGame(m.home.id, userWeek)!;
      winners.add(g.result.winner);
      if (g.involves(userSchoolId)) {
        userPlayed = true;
        userWon = g.wonBy(userSchoolId);
      }
    }
    if (userPlayed && !userWon) _news('You have been eliminated from the National Tournament.');
    nationalTournament.add([
      for (var i = 0; i < winners.length ~/ 2; i++) (home: winners[i], away: winners[winners.length - 1 - i]),
    ]);
    if (round + 1 == 5) {
      for (final s in winners) {
        s.finalFours++;
        schoolAwardsUpdate('ff', s.id);
        coachBySchool[s.id]!.finalFours++;
      }
    }
  }

  /// The Terrific Two winner: a national title for school and coach, and the news for everyone.
  void _crownNationalChampion() {
    final champ = nationalChampion;
    if (champ == null) return;
    champ.nationalTitles++;
    schoolAwardsUpdate('nc', champ.id);
    coachBySchool[champ.id]!.nationalTitles++;
    news.add(
      NewsStory(
        season: userSeason,
        week: userWeek,
        story: '${champ.id == userSchoolId ? 'You' : champ.school} won the National Tournament.',
        link: champ.id,
        linktype: 'School',
        game: playedGame(champ.id, nationalChampionshipWeek),
        tournament: 'national',
      ),
    );
    _notify();
  }

  School? get nationalChampion {
    if (nationalTournament.length < 6) return null;
    return playedGame(nationalTournament[5].first.home.id, nationalChampionshipWeek)?.result.winner;
  }

  /// tournamentGameTitle: "`Region` `Round`" by game id (0-62).
  static String nationalGameTitle(int round, int index) {
    const names = {
      1: 'Round 1',
      2: 'Round 2',
      3: 'Super Sixteen',
      4: 'Excellent Eight',
      5: 'Finishing Four',
      6: 'Terrific Two',
    };
    const regions = ['North', 'East', 'South', 'West'];
    String region;
    if (round <= 4) {
      // the original table: North {0, 7, 8, 15, ...}, East {1, 6, ...}, South {2, 5, ...}, West {3, 4, ...}
      final m = index % 8;
      region = regions[m < 4 ? m : 7 - m];
    } else if (round == 5) {
      region = index == 0 ? 'North vs. West' : 'South vs. East';
    } else {
      return names[6]!;
    }
    return '$region ${names[round]}';
  }

  void _news(String story) =>
      news.add(NewsStory(season: userSeason, week: userWeek, story: story, link: userSchoolId, linktype: 'School'));

  /// conferenceTournamentBuild: each conference's 16 schools by conference standing; seed i hosts
  /// seed 17 - i (1v16 ... 8v9) in week 31.
  void _buildConferenceTournament() {
    conferenceTournament.clear();
    for (final c in conferences) {
      final all = schools.where((s) => s.conference == c.name).toList()
        ..sort((a, b) => a.conferenceRanking.compareTo(b.conferenceRanking));
      // the original's 16-school bracket; other conferences: the top 16 at most, in the smallest
      // bracket that fits (8 or 4), starting later so the final is still week 34; top seeds get byes
      // (a bye is stored as a school "playing" itself and is never simulated)
      final members = all.take(16).toList();
      final n = members.length;
      var size = 1;
      while (size < n) {
        size *= 2;
      }
      var depth = 0;
      for (var x = size; x > 1; x ~/= 2) {
        depth++;
      }
      conferenceTournament[c.name] = [
        for (var k = 0; k < 4 - depth; k++) const <Matchup>[],
        [
          for (var i = 0; i < size ~/ 2; i++)
            size - 1 - i < n ? (home: members[i], away: members[size - 1 - i]) : (home: members[i], away: members[i]),
        ],
      ];
    }
    final me = userSchool;
    _news('You are the ${me.conferenceRanking} seed in the ${me.conference} Tournament.');
  }

  /// conferenceTournamentAdvance: the round's winners, in game order, are paired outside-in
  /// (first vs last, second vs second-to-last ...), the first one hosting.
  void _advanceConferenceTournament() {
    final round = userWeek - regularSeasonFinaleWeek;
    var userPlayed = false, userWon = false;
    for (final rounds in conferenceTournament.values) {
      if (rounds.length != round) continue;
      final winners = <School>[];
      for (final m in rounds[round - 1]) {
        if (m.home.id == m.away.id) {
          winners.add(m.home); // bye
          continue;
        }
        final g = playedGame(m.home.id, userWeek)!;
        winners.add(g.result.winner);
        if (g.involves(userSchoolId)) {
          userPlayed = true;
          if (g.wonBy(userSchoolId)) userWon = true;
        }
      }
      rounds.add([
        for (var i = 0; i < winners.length ~/ 2; i++) (home: winners[i], away: winners[winners.length - 1 - i]),
      ]);
    }
    if (userPlayed && !userWon) _news('You have been eliminated from the ${userSchool.conference} Tournament.');
  }

  /// Conference champions: the winner of each week-34 final gets a conference title (school and
  /// coach); the user's conference gets "`You`/`School` won the `Conference` Tournament.".
  /// The original also wrote titles + 1 to the database after incrementing, so a reload counted
  /// the title twice; it is counted once here.
  void _crownConferenceChampions() {
    for (final c in conferences) {
      final champ = conferenceChampion(c.name);
      if (champ == null) continue;
      champ.conferenceTitles++;
      schoolAwardsUpdate('cc', champ.id);
      coachBySchool[champ.id]!.conferenceTitles++;
      if (c.name == userSchool.conference) {
        news.add(
          NewsStory(
            season: userSeason,
            week: userWeek,
            story: '${champ.id == userSchoolId ? 'You' : champ.school} won the ${c.name} Tournament.',
            link: userSchoolId,
            linktype: 'School',
            game: playedGame(champ.id, conferenceChampionshipWeek),
            tournament: c.name,
          ),
        );
        _notify();
      }
    }
  }

  /// getConferenceChampion: the conference school that won its week-34 game.
  School? conferenceChampion(String conference) {
    final rounds = conferenceTournament[conference];
    if (rounds == null || rounds.length < 4) return null;
    final f = rounds[3].first;
    return playedGame(f.home.id, conferenceChampionshipWeek)?.result.winner;
  }

  /// postgame: season/career stat totals and records (XP/development is not ported yet).
  void _postgame(GameResult r) {
    for (final p in [...r.homeRoster, ...r.awayRoster]) {
      final b = r.playerBox[p.id]!;
      if (b['minutes']! <= 0) continue;
      final pts = b['points']!.toInt(), ast = b['assists']!.toInt(), rebs = b['rebounds']!.toInt();
      final stl = b['steals']!.toInt(), blk = b['blocks']!.toInt(), tov = b['turnovers']!.toInt();
      final min = b['minutes']!.round();
      final fga = b['fga']!.toInt(), fgm = b['fgm']!.toInt(), tpa = b['tpa']!.toInt(), tpm = b['tpm']!.toInt();
      final fta = b['fta']!.toInt(), ftm = b['ftm']!.toInt();
      p
        ..ssnp += pts
        ..ssna += ast
        ..ssnr += rebs
        ..ssns += stl
        ..ssnb += blk
        ..ssnt += tov
        ..ssnm += min
        ..ssnfga += fga
        ..ssnfgm += fgm
        ..ssntpa += tpa
        ..ssntpm += tpm
        ..ssnfta += fta
        ..ssnftm += ftm
        ..ssng += 1
        ..carp += pts
        ..cara += ast
        ..carr += rebs
        ..cars += stl
        ..carb += blk
        ..cart += tov
        ..carm += min
        ..carfga += fga
        ..carfgm += fgm
        ..cartpa += tpa
        ..cartpm += tpm
        ..carfta += fta
        ..carftm += ftm
        ..carg += 1;
    }
    final w = r.winner, l = r.loser;
    w.ssnw++;
    w.progw++;
    l.ssnl++;
    l.progl++;
    coachBySchool[w.id]!.wins++;
    coachBySchool[l.id]!.losses++;
  }

  /// postgame news (week <= conference championship): ranked team upset by an unranked one, or a
  /// ranked-vs-ranked result ("outlasts" within 5, "knocks off" within 9, else "dominates").
  void _gameNews(PlayedGame g) {
    if (userWeek > conferenceChampionshipWeek) return;
    final r = g.result;
    final h = r.home, a = r.away;
    final w = r.winner, l = r.loser;
    final ws = r.homeWon ? r.homeScore : r.awayScore, ls = r.homeWon ? r.awayScore : r.homeScore;
    String? story;
    // a buy game the host lost (not in the original; league/nil.dart): the user's, or a ranked host's
    final buy = userWeek <= Nil.buyGameWeeks ? buyGameOf(userWeek - 1, h.id) : null;
    if (buy != null && w.id == a.id && (g.involves(userSchoolId) || h.nationalRanking <= 25)) {
      final rank = h.nationalRanking <= 25 ? '#${h.nationalRanking} ' : '';
      story =
          '${a.school} stunned $rank${h.school} $ws-$ls in a buy game, and took home a '
          '${nilMoney(buy.guarantee)} guarantee.';
    } else if (l.nationalRanking <= 25 && w.nationalRanking >= 26) {
      final roster = w.id == h.id ? r.homeRoster : r.awayRoster;
      final star = roster.reduce((x, y) => r.playerBox[x.id]!['points']! >= r.playerBox[y.id]!['points']! ? x : y);
      story = '${star.name}, ${w.school} upset #${l.nationalRanking} ${l.school}, $ws-$ls.';
    } else if (h.nationalRanking <= 25 && a.nationalRanking <= 25) {
      final margin = ws - ls;
      final verb = margin <= 5 ? 'outlasts' : (margin <= 9 ? 'knocks off' : 'dominates');
      story = '#${w.nationalRanking} ${w.school} $verb #${l.nationalRanking} ${l.school}, $ws-$ls.';
    }
    if (story != null) {
      news.add(NewsStory(season: userSeason, week: userWeek, story: story, link: h.id, linktype: 'Game', game: g));
    }
  }

  /// expectedWins(school, isPreseason): projected wins out of 30.
  int expectedWins(School s, {bool isPreseason = false}) {
    final base = bind(
      ((s.prestige + 30) * (s.prestige + 30) / 14400) * 20.0 + (16 - s.initialConferenceRanking),
      7.0,
      38.0,
    );
    return (isPreseason ? math.pow(base, 0.93) : base).round();
  }

  List<School> standings(String conference) {
    final list = schools.where((s) => s.conference == conference).toList();
    list.sort((a, b) {
      final c = b.ssnw.compareTo(a.ssnw);
      if (c != 0) return c;
      final d = a.ssnl.compareTo(b.ssnl);
      if (d != 0) return d;
      return a.conferenceRanking.compareTo(b.conferenceRanking);
    });
    return list;
  }

  List<School> get top25 {
    final list = [...schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    return list.take(25).toList();
  }
}
