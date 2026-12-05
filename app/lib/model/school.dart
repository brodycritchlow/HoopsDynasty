/// model/school.dart
class School {
  School({
    required this.id,
    required this.school,
    required this.mascot,
    required this.abbr,
    required this.conference,
    required this.prestige,
    required this.initialPrestige,
    required this.homeState,
    required this.pipelineStates,
    required this.conferenceRival,
    required this.nationalRival,
    required this.primaryColor,
    required this.secondaryColor,
    required this.font,
  }) : initialPrimaryColor = primaryColor,
       initialSecondaryColor = secondaryColor;

  final int id;
  String school, mascot, abbr, conference;
  int prestige, initialPrestige;
  String homeState;
  List<String> pipelineStates;
  int conferenceRival;
  int nationalRival; // -1 when none
  int nationalRanking = 0, initialNationalRanking = 0;
  int conferenceRanking = 0, initialConferenceRanking = 0;
  int seed = 0;
  int ssnw = 0, ssnl = 0, progw = 0, progl = 0;
  String primaryColor, initialPrimaryColor, secondaryColor, initialSecondaryColor;
  String font;
  int overall = 0, offense = 0, defense = 0;
  int allNational = 0, allConference = 0, yaismith = 0;
  int nationalTitles = 0, conferenceTitles = 0, finalFours = 0, tournamentAppearances = 0;

  String get record => '$ssnw-$ssnl';

  Map<String, dynamic> toJson() => {
    'id': id,
    'school': school,
    'mascot': mascot,
    'abbr': abbr,
    'conference': conference,
    'prestige': prestige,
    'initialPrestige': initialPrestige,
    'homeState': homeState,
    'pipelineStates': pipelineStates,
    'conferenceRival': conferenceRival,
    'nationalRival': nationalRival,
    'nationalRanking': nationalRanking,
    'initialNationalRanking': initialNationalRanking,
    'conferenceRanking': conferenceRanking,
    'initialConferenceRanking': initialConferenceRanking,
    'seed': seed,
    'ssnw': ssnw,
    'ssnl': ssnl,
    'progw': progw,
    'progl': progl,
    'primaryColor': primaryColor,
    'initialPrimaryColor': initialPrimaryColor,
    'secondaryColor': secondaryColor,
    'initialSecondaryColor': initialSecondaryColor,
    'font': font,
    'overall': overall,
    'offense': offense,
    'defense': defense,
    'allNational': allNational,
    'allConference': allConference,
    'yaismith': yaismith,
    'nationalTitles': nationalTitles,
    'conferenceTitles': conferenceTitles,
    'finalFours': finalFours,
    'tournamentAppearances': tournamentAppearances,
  };

  factory School.fromJson(Map<String, dynamic> j) =>
      School(
          id: j['id'] as int,
          school: j['school'] as String,
          mascot: j['mascot'] as String,
          abbr: j['abbr'] as String,
          conference: j['conference'] as String,
          prestige: j['prestige'] as int,
          initialPrestige: j['initialPrestige'] as int,
          homeState: j['homeState'] as String,
          pipelineStates: List<String>.from(j['pipelineStates'] as List),
          conferenceRival: j['conferenceRival'] as int,
          nationalRival: j['nationalRival'] as int,
          primaryColor: j['primaryColor'] as String,
          secondaryColor: j['secondaryColor'] as String,
          font: j['font'] as String,
        )
        ..initialPrimaryColor = j['initialPrimaryColor'] as String
        ..initialSecondaryColor = j['initialSecondaryColor'] as String
        ..nationalRanking = j['nationalRanking'] as int
        ..initialNationalRanking = j['initialNationalRanking'] as int
        ..conferenceRanking = j['conferenceRanking'] as int
        ..initialConferenceRanking = j['initialConferenceRanking'] as int
        ..seed = j['seed'] as int
        ..ssnw = j['ssnw'] as int
        ..ssnl = j['ssnl'] as int
        ..progw = j['progw'] as int
        ..progl = j['progl'] as int
        ..overall = j['overall'] as int
        ..offense = j['offense'] as int
        ..defense = j['defense'] as int
        ..allNational = j['allNational'] as int
        ..allConference = j['allConference'] as int
        ..yaismith = j['yaismith'] as int
        ..nationalTitles = j['nationalTitles'] as int
        ..conferenceTitles = j['conferenceTitles'] as int
        ..finalFours = j['finalFours'] as int
        ..tournamentAppearances = j['tournamentAppearances'] as int;
}

class Conference {
  Conference({required this.id, required this.name, required this.prestige, int? upper, int? lower})
    : upper = upper ?? upperFor(prestige),
      lower = lower ?? lowerFor(prestige);
  final int id;
  final String name;
  int prestige;

  /// Bounds for member schools' prestige (createSave; schoolPrestigeUpdate clamps to them).
  int upper, lower;

  /// createSave: 95 / 90 / 85 / 80 / 75 by conference prestige (70+, 65+, 60+, 50+, below).
  static int upperFor(int p) => p >= 70
      ? 95
      : p >= 65
      ? 90
      : p >= 60
      ? 85
      : p >= 50
      ? 80
      : 75;

  /// createSave: 30 / 25 / 20 / 15 (60+, 55+, 45+, below).
  static int lowerFor(int p) => p >= 60
      ? 30
      : p >= 55
      ? 25
      : p >= 45
      ? 20
      : 15;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'prestige': prestige, 'upper': upper, 'lower': lower};
  factory Conference.fromJson(Map<String, dynamic> j) => Conference(
    id: j['id'] as int,
    name: j['name'] as String,
    prestige: j['prestige'] as int,
    upper: j['upper'] as int?,
    lower: j['lower'] as int?,
  );
}
