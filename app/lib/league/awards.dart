import '../model/coach.dart';
import '../model/player.dart';
import '../model/school.dart';
import 'league.dart';
import 'rankings.dart';

/// One season's awards, national (`conference == null`) or for one conference: getAwards' rows
/// {season, conference, coy, poy, opoy, dpoy, foy, pg1, pg2, sg1, ... c2}.
class SeasonAwards {
  SeasonAwards({
    required this.season,
    this.conference,
    required this.coy,
    required this.poy,
    this.opoy,
    this.dpoy,
    this.foy,
    required this.team,
    this.freshmanTeam = const [],
  });
  final int season;
  final int? conference;

  /// Coach of the Year (coach id), Player / Offensive / Defensive / Freshman of the Year (player ids).
  final int? coy;
  final int? poy, opoy, dpoy, foy;

  /// All-National / All-Conference team: two per position, PG first (pg1, pg2, sg1, ... c2).
  final List<int> team;

  /// National All-Freshman team (top five freshmen).
  final List<int> freshmanTeam;

  Map<String, dynamic> toJson() => {
    'season': season,
    'conference': conference,
    'coy': coy,
    'poy': poy,
    'opoy': opoy,
    'dpoy': dpoy,
    'foy': foy,
    'team': team,
    'freshmanTeam': freshmanTeam,
  };

  factory SeasonAwards.fromJson(Map<String, dynamic> j) => SeasonAwards(
    season: j['season'] as int,
    conference: j['conference'] as int?,
    coy: j['coy'] as int?,
    poy: j['poy'] as int?,
    opoy: j['opoy'] as int?,
    dpoy: j['dpoy'] as int?,
    foy: j['foy'] as int?,
    team: (j['team'] as List).cast<int>(),
    freshmanTeam: ((j['freshmanTeam'] as List?) ?? const []).cast<int>(),
  );
}

extension Awards on League {
  /// Week the awards are handed out (awardsUpdate runs after week 34's games).
  static const awardsWeek = 34;

  /// winPercentage: wins / games, rounded to 3 places (0 with no games).
  double winPercentage(School s) => s.ssnw + s.ssnl > 0 ? roundTo(s.ssnw / (s.ssnw + s.ssnl), 3) : 0;

  /// awardRating(player, {offense, defense, conference}). Per-game stats over max(games, 1).
  double awardRating(Player p, {bool offense = false, bool defense = false, bool conference = false}) {
    final s = schoolById[p.schoolid]!;
    final k = conference ? 4 : 14;
    final g = p.ssng >= 1 ? p.ssng : 1;
    final program = programRating(s);
    if (offense) {
      final base = p.ssnp * 6 / g + p.ssna * 4 / g + p.offense;
      return base * (1.0 + (program - 55) * 0.01 / 100.0) * (winPercentage(s) / k + 0.9);
    }
    if (defense) {
      final base = p.ssns * 3 / g + p.ssnb * 5 / g + p.defense;
      return base * (1.0 + (program - 55) * 0.01 / 100.0) * (winPercentage(s) / k + 0.9);
    }
    final base =
        p.ssnp * 4 / g +
        p.ssna * 6 / g +
        p.ssnr * 5 / g +
        p.ssns * 10 / g +
        p.ssnb * 10 / g -
        p.ssnt * 3 / g +
        1.5 * p.overall;
    return base * (1.0 + (program - 55) * 0.04 / (k * 10)) * ((rankScale - s.nationalRanking) / rankScale / k + 0.9);
  }

  /// coachAwardRating(coach, {conference}).
  int coachAwardRating(Coach c, {bool conference = false}) {
    if (c.schoolid < 0) return 0;
    final s = schoolById[c.schoolid]!;
    final k = conference ? 6 : 20;
    final games = s.ssnw + s.ssnl;
    if (games == 0) return 0;
    final rating =
        (s.ssnw * s.ssnw * 100000 / (games * games) / (s.overall == 0 ? 1 : s.overall) +
            (s.initialNationalRanking - s.nationalRanking) * 50 / (s.prestige + 50)) *
        (1.0 + (programRating(s) - 55) * 0.04 / (k * 10));
    return (rating * (winPercentage(s) / k + 0.9)).truncate();
  }

  static const _positionKeys = ['pg', 'sg', 'sf', 'pf', 'c'];

  List<Player> _ranked(Iterable<Player> pool, double Function(Player) rate) {
    final scored = [for (final p in pool) (p, rate(p))]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final e in scored) e.$1];
  }

  /// awardsUpdate / getAwards: national awards, then each conference's; player award codes, school
  /// counters (allNational, allConference, yaismith) and the news.
  void awardsUpdate() {
    final season = userSeason;
    final all = [for (final r in rosters.values) ...r];
    final codes = <int, StringBuffer>{};
    void code(Player p, String c) => (codes[p.id] ??= StringBuffer()).write('$c,');
    void notify(Player p, String story) {
      if (p.schoolid == userSchoolId) {
        news.add(NewsStory(season: season, week: userWeek, story: story, link: p.id, linktype: 'Player'));
      }
    }

    void story(String text, int link, String type) =>
        news.add(NewsStory(season: season, week: userWeek, story: text, link: link, linktype: type));

    // ---- national ----
    final coaches = coaches_().toList()..sort((a, b) => coachAwardRating(b).compareTo(coachAwardRating(a)));
    final coy = coaches.firstOrNull;
    if (coy != null) {
      final s = schoolById[coy.schoolid]!;
      story(
        "${s.school}'s ${coy.name} takes home National Coach of the Year award after leading ${s.mascot} to "
            '${s.ssnw}-${s.ssnl} record.',
        coy.id,
        'Coach',
      );
      if (coy.schoolid == userSchoolId) {
        news.add(
          NewsStory(
            season: season,
            week: userWeek,
            story: 'You were named National Coach of the Year.',
            link: coy.id,
            linktype: 'Coach',
          ),
        );
      }
    }
    // New Coach of the Year: first-year coaches, else second, else third year
    Coach? newCoy;
    for (final years in [1, 2, 3]) {
      final pool = coaches.where((c) => c.schoolExperience == years).toList();
      if (pool.isNotEmpty) {
        newCoy = pool.first;
        break;
      }
    }
    if (newCoy != null && newCoy.schoolid == userSchoolId) {
      news.add(
        NewsStory(
          season: season,
          week: userWeek,
          story: 'You were named National New Coach of the Year.',
          link: newCoy.id,
          linktype: 'Coach',
        ),
      );
    }

    final overall = _ranked(all, (p) => awardRating(p));
    final poy = overall.first;
    final ps = schoolById[poy.schoolid]!;
    code(poy, 'yaismith $season');
    ps.yaismith++;
    story(
      "${ps.school}'s ${poy.name} takes home National Player of the Year award after leading ${ps.mascot} to "
          '${ps.ssnw}-${ps.ssnl} record.',
      poy.id,
      'Player',
    );
    notify(poy, '${poy.name} was named National Player of the Year.');

    final opoy = _ranked(all, (p) => awardRating(p, offense: true)).first;
    code(opoy, 'opoy $season');
    notify(opoy, '${opoy.name} was named National Offensive Player of the Year.');

    final dpoy = _ranked(all, (p) => awardRating(p, defense: true)).first;
    code(dpoy, 'dpoy $season');
    story(
      "After locking down some of the nation's best players all season, ${schoolById[dpoy.schoolid]!.school}'s "
          '${dpoy.name} takes home National Defensive Player of the Year award.',
      dpoy.id,
      'Player',
    );
    notify(dpoy, '${dpoy.name} was named National Defensive Player of the Year.');

    final freshmen = overall.where((p) => p.gradeid == 1).toList();
    final foy = freshmen.firstOrNull;
    if (foy != null) {
      code(foy, 'foy $season');
      story(
        "${schoolById[foy.schoolid]!.school}'s ${foy.name} takes home National Freshman of the Year award.",
        foy.id,
        'Player',
      );
      notify(foy, '${foy.name} was named National Freshman of the Year.');
    }
    final freshmanTeam = freshmen.take(5).toList();
    for (final p in freshmanTeam) {
      code(p, 'faa $season');
      notify(p, '${p.name} was named to the National All-Freshman team.');
    }

    final team = <Player>[];
    for (var pos = 1; pos <= 5; pos++) {
      team.addAll(overall.where((p) => p.positionid == pos).take(2));
    }
    for (final p in team) {
      code(p, 'aa $season');
      schoolById[p.schoolid]!.allNational++;
      notify(p, '${p.name} was named to the All-National team.');
    }
    seasonAwards.add(
      SeasonAwards(
        season: season,
        coy: coy?.id,
        poy: poy.id,
        opoy: opoy.id,
        dpoy: dpoy.id,
        foy: foy?.id,
        team: [for (final p in team) p.id],
        freshmanTeam: [for (final p in freshmanTeam) p.id],
      ),
    );

    // ---- conferences ----
    final userConference = userSchool.conference;
    for (final conf in conferences) {
      final members = all.where((p) => schoolById[p.schoolid]!.conference == conf.name).toList();
      if (members.isEmpty) continue;
      final ranked = _ranked(members, (p) => awardRating(p, conference: true));
      final cCoaches = coaches_().where((c) => schoolById[c.schoolid]!.conference == conf.name).toList()
        ..sort((a, b) => coachAwardRating(b, conference: true).compareTo(coachAwardRating(a, conference: true)));
      final cCoy = cCoaches.firstOrNull;
      if (cCoy != null && cCoy.schoolid == userSchoolId) {
        news.add(
          NewsStory(
            season: season,
            week: userWeek,
            story: 'You were named ${conf.name} Coach of the Year.',
            link: cCoy.id,
            linktype: 'Coach',
          ),
        );
      }
      final cPoy = ranked.first;
      code(cPoy, 'cpoty $season ${conf.id}');
      if (conf.name == userConference) notify(cPoy, '${cPoy.name} was named ${conf.name} Player of the Year.');
      final cFoy = ranked.where((p) => p.gradeid == 1).firstOrNull;
      if (cFoy != null) {
        code(cFoy, 'cfoy $season ${conf.id}');
        if (conf.name == userConference) notify(cFoy, '${cFoy.name} was named ${conf.name} Freshman of the Year.');
      }
      final cTeam = <Player>[];
      for (var pos = 1; pos <= 5; pos++) {
        cTeam.addAll(ranked.where((p) => p.positionid == pos).take(2));
      }
      for (final p in cTeam) {
        code(p, 'ac $season ${conf.id}');
        schoolById[p.schoolid]!.allConference++;
        if (conf.name == userConference) notify(p, '${p.name} was named to the All-${conf.name} team.');
      }
      seasonAwards.add(
        SeasonAwards(
          season: season,
          conference: conf.id,
          coy: cCoy?.id,
          poy: cPoy.id,
          foy: cFoy?.id,
          team: [for (final p in cTeam) p.id],
        ),
      );
    }

    final byId = {for (final p in all) p.id: p};
    for (final e in codes.entries) {
      final p = byId[e.key]!;
      p.awards = '${p.awards}${e.value}';
    }
  }

  /// Conference abbreviations used in award codes (schoolAwardsUpdate).
  static const conferenceCodes = {
    'Appalachian': 'app',
    'Atlantic': 'atl',
    'Empire': 'emp',
    'Golden': 'gos',
    'Lakes': 'grl',
    'Plains': 'grp',
    'Gulf': 'gus',
    'Midwest': 'mdw',
    'Mountain': 'mtn',
    'Northeast': 'nte',
    'Pacific': 'pac',
    'Patriot': 'pat',
    'South': 'sou',
    'Southeast': 'soe',
    'Southwest': 'sow',
    'Valley': 'val',
  };

  /// schoolAwardsUpdate(type, school): every player on the roster gets `cc|ff|nc season conf,`
  /// (the conference abbreviation only for 'cc').
  void schoolAwardsUpdate(String type, int school) {
    final conf = type == 'cc' ? conferenceCodes[schoolById[school]!.conference] ?? '' : '';
    for (final p in rosters[school]!) {
      p.awards = '${p.awards}$type $userSeason $conf,';
    }
  }

  /// playerAwards: counts of each award code in [Player.awards].
  Map<String, int> playerAwards(Player p) {
    final counts = {
      for (final k in ['yaismith', 'opoy', 'dpoy', 'aa', 'foy', 'faa', 'cpoty', 'cfoy', 'ac', 'nc', 'ff', 'cc']) k: 0,
    };
    for (final raw in p.awards.split(',')) {
      final k = raw.trim().split(' ').first;
      if (k.length > 1 && counts.containsKey(k)) counts[k] = counts[k]! + 1;
    }
    return counts;
  }

  Iterable<Coach> coaches_() => coaches.where((c) => c.schoolid >= 0);

  /// Position key for an All-team slot (index 0..9).
  static String slotName(int i) => '${_positionKeys[i ~/ 2].toUpperCase()}${i % 2 + 1}';

  /// Player award codes, e.g. "yaismith 3,aa 3,ac 3 2," → readable labels.
  List<String> awardLabels(String awards) {
    final names = {for (final c in conferences) '${c.id}': c.name};
    return [
      for (final raw in awards.split(','))
        if (raw.trim().isNotEmpty) _label(raw.trim().split(' '), names),
    ];
  }

  String _confFromCode(String code) =>
      conferenceCodes.entries.where((e) => e.value == code).map((e) => e.key).firstOrNull ?? '';

  String _label(List<String> parts, Map<String, String> confs) {
    final season = parts.length > 1 ? '${(int.tryParse(parts[1]) ?? 0) + 2018}' : '';
    final conf = parts.length > 2 ? confs[parts[2]] ?? '' : '';
    return switch (parts.first) {
      'yaismith' => '$season National Player of the Year',
      'opoy' => '$season National Offensive Player of the Year',
      'dpoy' => '$season National Defensive Player of the Year',
      'foy' => '$season National Freshman of the Year',
      'aa' => '$season All-National',
      'faa' => '$season National All-Freshman',
      'cpoty' => '$season $conf Player of the Year',
      'cfoy' => '$season $conf Freshman of the Year',
      'ac' => '$season All-$conf',
      'nc' => '$season National Champion',
      'ff' => '$season Final Four',
      'cc' => '$season ${_confFromCode(parts.length > 2 ? parts[2] : '')} Conference Champion',
      _ => parts.join(' '),
    };
  }
}
