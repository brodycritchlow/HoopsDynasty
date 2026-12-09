// Season history rows (the original's Save..SchoolHistory / CoachHistory / PlayerHistory /
// LeagueHistory tables), written by schoolPrestigeUpdate and historyUpdate at the end of a season.

import 'nit.dart';

/// One school's season (saveSchoolsHistory).
class SchoolSeason {
  SchoolSeason({
    required this.season,
    required this.school,
    required this.coach,
    required this.wins,
    required this.losses,
    required this.round,
    required this.conferenceRound,
    required this.conferenceRank,
    required this.nationalRank,
    required this.prestigeBefore,
    required this.prestigeAfter,
    this.firstFour = 0,
    this.nit = 0,
  });

  final int season, school, coach, wins, losses;

  /// The First Four (not in the original): 0 not in it, 1 won it, 2 lost it (round is then 1).
  final int firstFour;

  /// The NIT (not in the original): 0 not in it, 1..5 the round of its last game, 6 champion (league/nit.dart).
  final int nit;

  /// National tournament: 0 none, 1..6 the round of the last game, 7 champion.
  final int round;

  /// Conference tournament: 0..4 the round of the last game, 5 champion.
  final int conferenceRound;
  final int conferenceRank, nationalRank, prestigeBefore, prestigeAfter;

  Map<String, dynamic> toJson() => {
    'season': season,
    'school': school,
    'coach': coach,
    'wins': wins,
    'losses': losses,
    'round': round,
    'conferenceRound': conferenceRound,
    'conferenceRank': conferenceRank,
    'nationalRank': nationalRank,
    'prestigeBefore': prestigeBefore,
    'prestigeAfter': prestigeAfter,
    if (firstFour != 0) 'ff': firstFour,
    if (nit != 0) 'nit': nit,
  };

  factory SchoolSeason.fromJson(Map<String, dynamic> j) => SchoolSeason(
    season: j['season'] as int,
    school: j['school'] as int,
    coach: j['coach'] as int,
    wins: j['wins'] as int,
    losses: j['losses'] as int,
    round: j['round'] as int,
    conferenceRound: j['conferenceRound'] as int,
    conferenceRank: j['conferenceRank'] as int,
    nationalRank: j['nationalRank'] as int,
    prestigeBefore: j['prestigeBefore'] as int,
    prestigeAfter: j['prestigeAfter'] as int,
    firstFour: (j['ff'] as int?) ?? 0,
    nit: (j['nit'] as int?) ?? 0,
  );

  /// The season's national tournament result ("First Four" for a play-in loss).
  String get resultName =>
      firstFour == 2 ? 'First Four' : (round == 0 && nit > 0 ? nitResultName(nit) : roundName(round));
}

/// The league's season (saveLeagueHistory): the national champion.
class LeagueSeason {
  LeagueSeason({required this.season, required this.champion});
  final int season, champion;
  Map<String, dynamic> toJson() => {'season': season, 'champion': champion};
  factory LeagueSeason.fromJson(Map<String, dynamic> j) =>
      LeagueSeason(season: j['season'] as int, champion: j['champion'] as int);
}

/// One NBA draft pick (saveDraft).
class DraftPick {
  DraftPick({
    required this.pick,
    required this.team,
    required this.player,
    required this.school,
    required this.name,
    required this.position,
    required this.grade,
    this.season = 0,
  });
  final int season;
  final int pick; // 1..60
  final String team; // NBA team
  final int player, school;
  final String name, position, grade;
  int get round => pick <= 30 ? 1 : 2;

  Map<String, dynamic> toJson() => {
    'pick': pick,
    'team': team,
    'player': player,
    'school': school,
    'name': name,
    'position': position,
    'grade': grade,
    'season': season,
  };

  factory DraftPick.fromJson(Map<String, dynamic> j) => DraftPick(
    pick: j['pick'] as int,
    team: j['team'] as String,
    player: j['player'] as int,
    school: j['school'] as int,
    name: j['name'] as String,
    position: j['position'] as String,
    grade: j['grade'] as String,
    season: (j['season'] as int?) ?? 0,
  );
}

/// One player's season (savePlayersHistory): school, grade and the season totals.
class PlayerSeason {
  PlayerSeason({
    required this.season,
    required this.player,
    required this.school,
    required this.grade,
    required this.stats,
  });
  final int season, player, school;
  final String grade;

  /// g, m, p, a, r, s, b, t, fga, fgm, tpa, tpm, fta, ftm.
  final Map<String, int> stats;

  int operator [](String k) => stats[k] ?? 0;
  double perGame(String k) => this['g'] == 0 ? 0 : this[k] / this['g'];

  Map<String, dynamic> toJson() => {
    'season': season,
    'player': player,
    'school': school,
    'grade': grade,
    'stats': stats,
  };
  factory PlayerSeason.fromJson(Map<String, dynamic> j) => PlayerSeason(
    season: j['season'] as int,
    player: j['player'] as int,
    school: j['school'] as int,
    grade: j['grade'] as String,
    stats: Map<String, int>.from(j['stats'] as Map),
  );
}

/// The national tournament result of a history row.
String roundName(int round) => switch (round) {
  1 => 'First Round',
  2 => 'Second Round',
  3 => 'Super Sixteen',
  4 => 'Excellent Eight',
  5 => 'Finishing Four',
  6 => 'Terrific Two',
  7 => 'Nat. Champions',
  _ => 'No Tournament Bid',
};
