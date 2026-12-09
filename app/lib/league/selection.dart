import 'nit.dart';
import '../model/school.dart';
import 'league.dart';

/// A national tournament field: [slots] in seed order (four per seed line); a First Four slot holds the
/// pair that plays for it. [autoBids] are the conference champions (or, projected, the leaders);
/// [firstFourOut] the next four at-large teams below the cut.
typedef Field = ({List<List<School>> slots, Set<int> autoBids, List<School> firstFourOut});

/// Selection (the original took the top 64 by ranking and swapped in the conference champions below
/// it): 68 teams, as in Division I - every conference's champion gets an automatic bid and the best-
/// ranked of the rest fill the field. The four lowest-ranked at-large teams play two First Four games
/// for two slots, and so do the four lowest-ranked automatic bids (the 16 lines). A universe under 68
/// schools keeps the original's 64 with no First Four.
extension Selection on League {
  static const fieldSize = 68;

  /// Each conference's automatic bid: its tournament champion, or (before the tournaments are decided)
  /// the school leading its conference.
  Map<String, School> autoBidders() {
    final out = <String, School>{};
    for (final c in conferences) {
      School? leader;
      for (final s in schools) {
        if (s.conference == c.name && (leader == null || s.conferenceRanking < leader.conferenceRanking)) leader = s;
      }
      final bid = conferenceChampion(c.name) ?? leader;
      if (bid != null) out[c.name] = bid;
    }
    return out;
  }

  Field selectField() {
    final autos = autoBidders().values.toSet();
    final autoIds = {for (final s in autos) s.id};
    // at-large bids and seeding by the national ranking, the NET from week 6 (league/net.dart)
    final byRank = [...schools]..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    final size = schools.length >= fieldSize ? fieldSize : 64;
    final atLargeCount = size - autos.length;
    final atLarge = byRank.where((s) => !autoIds.contains(s.id)).toList();
    final inField = [...autos, ...atLarge.take(atLargeCount)]
      ..sort((a, b) => a.nationalRanking.compareTo(b.nationalRanking));
    final out = atLarge.skip(atLargeCount).take(4).toList();
    if (size < fieldSize) {
      return (
        slots: [
          for (final s in inField) [s],
        ],
        autoBids: autoIds,
        firstFourOut: out,
      );
    }
    // the First Four: the lowest four at-large teams and the lowest four automatic bids, in pairs
    final lastAtLarge = inField
        .where((s) => !autoIds.contains(s.id))
        .toList()
        .reversed
        .take(4)
        .toList()
        .reversed
        .toList();
    final lastAuto = inField.where((s) => autoIds.contains(s.id)).toList().reversed.take(4).toList().reversed.toList();
    final pairs = <List<School>>[
      [lastAtLarge[0], lastAtLarge[1]],
      [lastAtLarge[2], lastAtLarge[3]],
      [lastAuto[0], lastAuto[1]],
      [lastAuto[2], lastAuto[3]],
    ];
    final paired = {for (final p in pairs) ...p.map((s) => s.id)};
    final slots = <List<School>>[];
    for (final s in inField) {
      final pair = pairs.where((p) => p.first.id == s.id).firstOrNull;
      if (pair != null) {
        slots.add(pair);
      } else if (!paired.contains(s.id)) {
        slots.add([s]);
      }
    }
    return (slots: slots, autoBids: autoIds, firstFourOut: out);
  }

  /// The projected seed (null when out) and its label: "5", "11 (First Four)", "First Four Out", "Out".
  ({int? seed, String label}) projectedSeed(School s) {
    final f = selectField();
    for (var i = 0; i < f.slots.length; i++) {
      if (f.slots[i].any((x) => x.id == s.id)) {
        final seed = i ~/ 4 + 1;
        return (seed: seed, label: f.slots[i].length > 1 ? '$seed (First Four)' : '$seed');
      }
    }
    return (seed: null, label: f.firstFourOut.any((x) => x.id == s.id) ? 'First Four Out' : 'Out');
  }

  /// A First Four game: in week 35 but not one of the bracket's first-round games.
  bool isFirstFourGame(PlayedGame g) {
    if (g.week != conferenceChampionshipWeek + 1) return false;
    if (firstFour.isNotEmpty) return firstFour.any((m) => g.involves(m.home.id) && g.involves(m.away.id));
    // a save from before the First Four was kept: not one of the bracket's first-round games
    return nationalTournament.isNotEmpty &&
        !isNitGame(g) &&
        !nationalTournament.first.any((m) => g.involves(m.home.id) && g.involves(m.away.id));
  }

  /// The week name of a played game ("First Four" for the play-in games).
  String playedWeekName(PlayedGame g) => isFirstFourGame(g)
      ? 'First Four'
      : (isNitGame(g) ? 'NIT ${nitRoundName(g.week - Nit.firstWeek + 1)}' : weekName(g.week));
}
