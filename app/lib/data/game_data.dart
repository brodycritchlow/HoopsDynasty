import 'dart:convert';

/// Constant tables recovered from `files/*.dart` of the original app
/// (extracted by scripts/extract_data.py into assets/data/*.json).
class GameData {
  GameData._(this._t);

  final Map<String, dynamic> _t;

  static const tableNames = [
    'schoolsList',
    'highSchoolList',
    'states',
    'firstNames1',
    'firstNames2',
    'firstNames3',
    'firstNames4',
    'lightFirstNames',
    'mediumFirstNames',
    'darkFirstNames',
    'lastNames1',
    'lastNames2',
    'lastNames3',
    'lightLastNames',
    'mediumLastNames',
    'darkLastNames',
    'inConferenceArchRivals',
    'outConferenceRivals',
    'stateLocations',
    'nbaDraftOrder',
    'positionMap',
    'gradeMap',
    'awardAbbreviations',
    'offensiveSchemes',
    'defensiveSchemes',
    'offensiveSchemesDescriptions',
    'defensiveSchemesDescriptions',
    'positionArchetypes',
    'upgradeDistribution',
  ];

  /// [read] returns the JSON text of `assets/data/<name>.json`.
  static Future<GameData> load(Future<String> Function(String name) read) async {
    final t = <String, dynamic>{};
    for (final n in tableNames) {
      t[n] = jsonDecode(await read(n));
    }
    return GameData._(t);
  }

  /// The same tables with a custom universe (NewSettings "Custom"): [schools] from readSchoolData.
  GameData withSchools(List<Map<String, dynamic>> schools) => GameData._({..._t, 'schoolsList': schools});

  /// Custom universes carry their rivals by school name (ic_rival / ooc_rival).
  bool get isCustom => schoolsList.isNotEmpty && schoolsList.first.containsKey('icRival');

  List<Map<String, dynamic>> get schoolsList => (_t['schoolsList'] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get highSchoolList => (_t['highSchoolList'] as List).cast<Map<String, dynamic>>();
  List<String> get states => (_t['states'] as List).cast<String>();

  // Name lists are shuffled in place by getRandomName, exactly like the original globals.
  late final List<String> firstNames1 = _strings('firstNames1');
  late final List<String> firstNames2 = _strings('firstNames2');
  late final List<String> firstNames3 = _strings('firstNames3');
  late final List<String> firstNames4 = _strings('firstNames4');
  late final List<String> lastNames1 = _strings('lastNames1');
  late final List<String> lastNames2 = _strings('lastNames2');
  late final List<String> lastNames3 = _strings('lastNames3');
  late final Set<String> lightFirstNames = _strings('lightFirstNames').toSet();
  late final Set<String> mediumFirstNames = _strings('mediumFirstNames').toSet();
  late final Set<String> darkFirstNames = _strings('darkFirstNames').toSet();
  late final Set<String> lightLastNames = _strings('lightLastNames').toSet();
  late final Set<String> mediumLastNames = _strings('mediumLastNames').toSet();
  late final Set<String> darkLastNames = _strings('darkLastNames').toSet();

  late final Map<int, int> inConferenceArchRivals = _intMap('inConferenceArchRivals');
  late final Map<int, int> outConferenceRivals = _intMap('outConferenceRivals');

  late final Map<int, String> positionMap = _intKeyed<String>('positionMap');

  /// State centres for recruiting distances (stateLocations).
  late final Map<String, ({double lat, double lon})> stateLocations = {
    for (final e in (_t['stateLocations'] as Map).entries)
      e.key as String: (
        lat: ((e.value as Map)['latitude'] as num).toDouble(),
        lon: ((e.value as Map)['longitude'] as num).toDouble(),
      ),
  };

  /// The 30 NBA teams (files/nba_data.dart nbaDraftOrder).
  late final List<String> nbaTeams = _strings('nbaDraftOrder');

  /// progressPlayer: per position, the percent chance each upgrade point lands on an attribute (sums to 100).
  late final Map<int, Map<String, int>> upgradeDistribution = {
    for (final e in (_t['upgradeDistribution'] as Map).entries)
      int.parse(e.key as String): {for (final a in (e.value as Map).entries) a.key as String: a.value as int},
  };
  late final Map<int, String> gradeMap = _intKeyed<String>('gradeMap');
  late final Map<int, String> offensiveSchemes = _intKeyed<String>('offensiveSchemes');
  late final Map<int, String> defensiveSchemes = _intKeyed<String>('defensiveSchemes');
  late final Map<int, String> offensiveSchemesDescriptions = _intKeyed<String>('offensiveSchemesDescriptions');
  late final Map<int, String> defensiveSchemesDescriptions = _intKeyed<String>('defensiveSchemesDescriptions');

  /// position -> archetype name -> rating weights (key order matters: archetype id = index).
  late final Map<int, Map<String, Map<String, int>>> positionArchetypes = {
    for (final e in (_t['positionArchetypes'] as Map).entries)
      int.parse(e.key as String): {
        for (final a in (e.value as Map).entries)
          a.key as String: (a.value as Map).map((k, v) => MapEntry(k as String, v as int)),
      },
  };

  List<String> _strings(String n) => List<String>.from(_t[n] as List);
  Map<int, int> _intMap(String n) => (_t[n] as Map).map((k, v) => MapEntry(int.parse(k as String), v as int));
  Map<int, T> _intKeyed<T>(String n) => (_t[n] as Map).map((k, v) => MapEntry(int.parse(k as String), v as T));
}
