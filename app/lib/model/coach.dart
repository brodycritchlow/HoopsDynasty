/// Coaches were plain maps in the original (createCoachInit returns a Map); same keys here.
class Coach {
  Coach({
    required this.id,
    required this.firstname,
    required this.lastname,
    required this.suffixname,
    required this.name,
    required this.age,
    required this.careerExperience,
    required this.schoolExperience,
    required this.appearance,
    required this.schoolid,
    required this.initialPrestige,
    required this.hotseat,
    required this.offensiveScheme,
    required this.defensiveScheme,
    required this.off,
    required this.def,
    required this.dev,
    required this.rec,
    required this.schools,
    required this.almaMater,
    this.userCoach = 0,
  });

  int id;
  String firstname, lastname, suffixname, name;
  int age;
  int userCoach;
  int careerExperience, schoolExperience;
  String appearance;
  int schoolid;
  int initialPrestige;
  int wins = 0, losses = 0;
  int conferenceTitles = 0, nationalTitles = 0, tournamentAppearances = 0, finalFours = 0;
  bool hotseat;
  int offensiveScheme, defensiveScheme; // 1..5, see offensiveSchemes / defensiveSchemes
  int off, def, dev, rec;
  String schools;
  int almaMater;

  /// Same keys as the original coach map (createCoachInit / NewCoachState).
  Map<String, dynamic> toJson() => {
    'id': id,
    'firstname': firstname,
    'lastname': lastname,
    'suffixname': suffixname,
    'name': name,
    'age': age,
    'userCoach': userCoach,
    'careerExperience': careerExperience,
    'schoolExperience': schoolExperience,
    'appearance': appearance,
    'schoolid': schoolid,
    'initialPrestige': initialPrestige,
    'wins': wins,
    'losses': losses,
    'conferenceTitles': conferenceTitles,
    'nationalTitles': nationalTitles,
    'tournamentAppearances': tournamentAppearances,
    'finalFours': finalFours,
    'hotseat': hotseat ? 1 : 0,
    'offensiveScheme': offensiveScheme,
    'defensiveScheme': defensiveScheme,
    'off': off,
    'def': def,
    'dev': dev,
    'rec': rec,
    'schools': schools,
    'almaMater': almaMater,
  };

  factory Coach.fromJson(Map<String, dynamic> j) =>
      Coach(
          id: j['id'] as int,
          firstname: j['firstname'] as String,
          lastname: j['lastname'] as String,
          suffixname: j['suffixname'] as String,
          name: j['name'] as String,
          age: j['age'] as int,
          careerExperience: j['careerExperience'] as int,
          schoolExperience: j['schoolExperience'] as int,
          appearance: j['appearance'] as String,
          schoolid: j['schoolid'] as int,
          initialPrestige: j['initialPrestige'] as int,
          hotseat: j['hotseat'] == 1,
          offensiveScheme: j['offensiveScheme'] as int,
          defensiveScheme: j['defensiveScheme'] as int,
          off: j['off'] as int,
          def: j['def'] as int,
          dev: j['dev'] as int,
          rec: j['rec'] as int,
          schools: j['schools'] as String,
          almaMater: j['almaMater'] as int,
          userCoach: j['userCoach'] as int,
        )
        ..wins = j['wins'] as int
        ..losses = j['losses'] as int
        ..conferenceTitles = j['conferenceTitles'] as int
        ..nationalTitles = j['nationalTitles'] as int
        ..tournamentAppearances = j['tournamentAppearances'] as int
        ..finalFours = j['finalFours'] as int;
}
