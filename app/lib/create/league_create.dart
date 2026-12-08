import '../data/game_data.dart';
import '../model/coach.dart';
import '../model/player.dart';
import '../model/school.dart';
import '../util/helpers.dart';
import 'player_create.dart';
import 'rivals.dart';

/// Port of createSave's async steps (functions/create.dart): schools, rosters, coaches, rankings.
class LeagueFactory {
  LeagueFactory(this.data, this.rng) : players = PlayerFactory(data, rng);
  final GameData data;
  final Rng rng;
  final PlayerFactory players;

  List<School> createSchools() {
    final rows = [...data.schoolsList]..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    // custom universe: rivals named in the file, else paired in order within the conference
    final icRival = <int, int>{}, oocRival = <int, int>{};
    if (data.isCustom) {
      final byName = {for (final r in rows) (r['school'] as String).toLowerCase(): r['id'] as int};
      final byConference = <String, List<int>>{};
      for (final r in rows) {
        byConference.putIfAbsent(r['conference'] as String, () => []).add(r['id'] as int);
      }
      for (final ids in byConference.values) {
        // an odd conference leaves its last school without an arch rival (-1)
        if (ids.length.isOdd) icRival[ids.last] = -1;
        for (var i = 0; i + 1 < ids.length; i += 2) {
          icRival[ids[i]] = ids[i + 1];
          icRival[ids[i + 1]] = ids[i];
        }
      }
      for (final r in rows) {
        final id = r['id'] as int;
        final ic = byName[(r['icRival'] as String?)?.toLowerCase()];
        if (ic != null && ic != id && icRival[id] != ic && rows[ic]['conference'] == r['conference']) {
          final old = icRival[id];
          final theirs = icRival[ic];
          if (old != null && theirs != null && old >= 0 && theirs >= 0) {
            icRival[old] = theirs;
            icRival[theirs] = old;
          } else if (old != null && old >= 0) {
            icRival[old] = -1; // the odd one out moves
          } else if (theirs != null && theirs >= 0) {
            icRival[theirs] = -1;
          }
          icRival[id] = ic;
          icRival[ic] = id;
        }
        final ooc = byName[(r['oocRival'] as String?)?.toLowerCase()];
        if (ooc != null && rows[ooc]['conference'] != r['conference'] && !oocRival.containsKey(ooc)) {
          oocRival[id] = ooc;
          oocRival[ooc] = id;
        }
      }
    }
    final schools = [
      for (final r in rows)
        School(
          id: r['id'] as int,
          school: r['school'] as String,
          mascot: r['mascot'] as String,
          abbr: r['abbreviation'] as String,
          conference: r['conference'] as String,
          prestige: int.parse(r['prestige'] as String),
          initialPrestige: int.parse(r['prestige'] as String),
          homeState: r['state'] as String,
          pipelineStates: List<String>.from(r['states'] as List),
          conferenceRival: data.isCustom ? icRival[r['id']]! : data.inConferenceArchRivals[r['id']]!,
          nationalRival: data.isCustom ? (oocRival[r['id']] ?? -1) : (data.outConferenceRivals[r['id']] ?? -1),
          primaryColor: r['primaryColor'] as String,
          secondaryColor: r['secondaryColor'] as String,
          font: r['font'] as String,
        ),
    ];
    // a custom file that names no (or few) national rivals: pair nearby schools as the built-in universe does
    if (data.isCustom) NationalRivals.assign(schools, data);
    return schools;
  }

  late final Map<String, List<Map<String, dynamic>>> _highSchoolsByState = () {
    final m = <String, List<Map<String, dynamic>>>{};
    for (final hs in data.highSchoolList) {
      m.putIfAbsent(hs['state'] as String, () => []).add(hs);
    }
    return m;
  }();

  /// 15 players per school: 3 per position, depth-charted by overall; returns the next free id.
  int createRoster(School school, List<Player> out, int nextId) {
    final roster = <Player>[];
    final taken = <int>[];
    for (var pos = 1; pos <= 5; pos++) {
      final grades = [1, 2, 3, 4];
      final group = <Player>[];
      for (var depth = 0; depth < 3; depth++) {
        rng.shuffleList(grades);
        final grade = grades.first;
        final jersey = players.getJerseyNumber(pos, taken);
        final String state;
        if (rng.nextInt(10) > 5) {
          state = school.homeState;
        } else if (rng.nextBool()) {
          state = rng.shuffleList([...school.pipelineStates])[0];
        } else {
          state = rng.randomFromList(_highSchoolsByState.keys)!;
        }
        final pool = _highSchoolsByState[state] ?? data.highSchoolList;
        final hs = rng.randomFromList(pool);
        group.add(players.createPlayerInit(school, pos, grade, jersey, nextId++, depth, highSchool: hs));
        grades.remove(grade);
        taken.add(jersey);
      }
      group.sort((a, b) => a.overall.compareTo(b.overall)); // ascending: [3rd, backup, starter]
      final starterMinutes = (1.8 * (group[2].overall - group[1].overall)).round() + 20;
      group[2].minutes = starterMinutes > 35 ? 35 : starterMinutes;
      group[1].minutes = 40 - group[2].minutes;
      group[0].lineup = 3;
      group[1].lineup = 2;
      group[2].lineup = 1;
      for (final p in group) {
        p.role = pos;
      }
      roster.addAll(group);
    }
    // team ratings: minute-weighted (minutes / 200)
    var ovr = 0.0, off = 0.0, def = 0.0;
    for (final p in roster) {
      final w = p.minutes / 200.0;
      ovr += p.overall * w;
      off += p.offense * w;
      def += p.defense * w;
    }
    // the three lowest-rated players are walk-ons
    final byOvr = [...roster]..sort((a, b) => b.overall.compareTo(a.overall));
    for (final p in byOvr.skip(byOvr.length - 3)) {
      p.onScholarship = 0;
    }
    school.overall = ovr.round();
    school.offense = off.round();
    school.defense = def.round();
    out.addAll(roster);
    return nextId;
  }

  Coach createCoachInit(School school, int id, int almaMaterCandidate) {
    final n = players.getRandomName();
    final age = rng.nextInt((school.prestige / 5.0).round()) + rng.nextInt((school.prestige / 5.0).round()) + 35;
    var career = age - 35 - rng.nextInt(5) - rng.nextInt(5);
    int schoolExp;
    if (career <= 0) {
      career = 0;
      schoolExp = 0;
    } else if (career <= 5) {
      schoolExp = career;
    } else {
      schoolExp = rng.nextInt(career);
    }
    final appearance = players.getRandomAppearance(
      skinColor: players.skinFromName(n.firstName, n.lastName),
      coach: true,
    );
    final hotseat = rng.nextInt(7) == 2;
    final offScheme = rng.nextInt(5) + 1;
    final defScheme = rng.nextInt(5) + 1;
    int attr() => rng.nextInt(30) + 50 + (school.prestige / 4.0).round();
    final off = attr(), def = attr(), dev = attr(), rec = attr();
    final alma = rng.nextInt(10) == 1 ? school.id : almaMaterCandidate;
    return Coach(
      id: id,
      firstname: n.firstName,
      lastname: n.lastName,
      suffixname: n.suffixName,
      name: n.name,
      age: age,
      careerExperience: career,
      schoolExperience: schoolExp,
      appearance: appearance,
      schoolid: school.id,
      initialPrestige: school.prestige,
      hotseat: hotseat,
      offensiveScheme: offScheme,
      defensiveScheme: defScheme,
      off: off,
      def: def,
      dev: dev,
      rec: rec,
      schools: school.id.toString(),
      almaMater: alma,
    );
  }

  /// National ranking by overall*3 + prestige, then the same order inside each conference.
  void rankSchools(List<School> schools) {
    int key(School s) => s.overall * 3 + s.prestige;
    final sorted = [...schools]..sort((a, b) => key(b).compareTo(key(a)));
    for (var i = 0; i < sorted.length; i++) {
      sorted[i].nationalRanking = i + 1;
      sorted[i].initialNationalRanking = i + 1;
    }
    final confs = schools.map((s) => s.conference).toSet();
    for (final c in confs) {
      final inConf = sorted.where((s) => s.conference == c).toList();
      for (var i = 0; i < inConf.length; i++) {
        inConf[i].conferenceRanking = i + 1;
        inConf[i].initialConferenceRanking = i + 1;
      }
    }
  }

  List<Conference> createConferences(List<School> schools) {
    final names = schools.map((s) => s.conference).toSet().toList()..sort();
    return [
      for (var i = 0; i < names.length; i++)
        () {
          final members = schools.where((s) => s.conference == names[i]).toList();
          final total = members.fold<int>(0, (a, s) => a + s.prestige);
          return Conference(id: i, name: names[i], prestige: (total / (members.isEmpty ? 1 : members.length)).round());
        }(),
    ];
  }
}
