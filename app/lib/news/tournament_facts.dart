import '../create/schedule_create.dart';
import '../league/league.dart';
import '../model/player.dart';
import '../model/school.dart';
import 'recap_facts.dart';

/// One game of the champion's run.
class RunGame {
  RunGame(
    this.round,
    this.title,
    this.game,
    this.opponent,
    this.championScore,
    this.opponentScore,
    this.topScorer,
    this.topPoints,
  );
  final int round;
  final String title; // "North Round 1", "Quarterfinal"
  final PlayedGame game;
  final School opponent;
  final int championScore, opponentScore;
  final Player? topScorer; // the champion's leading scorer in this game
  final int topPoints;
  int get margin => championScore - opponentScore;
}

/// A lower seed beating a much higher one.
class Upset {
  Upset(
    this.round,
    this.title,
    this.winner,
    this.loser,
    this.winnerSeed,
    this.loserSeed,
    this.winnerScore,
    this.loserScore,
    this.overtimes,
  );
  final int round;
  final String title;
  final School winner, loser;
  final int winnerSeed, loserSeed, winnerScore, loserScore, overtimes;
  int get gap => winnerSeed - loserSeed;
}

/// Facts for a tournament champion's story: the whole run, the title game, the champion's leading
/// scorer over the tournament, the biggest upsets and any Cinderella. Like [GameFacts], the model
/// only ever sees words; every number is in [statLine] and comes from the box scores.
class TournamentFacts extends RecapFacts {
  TournamentFacts._({
    required this.league,
    required this.national,
    required this.name,
    required this.champion,
    required this.runnerUp,
    required this.run,
    required this.upsets,
    required this.semifinalists,
    required this.star,
    required this.starPoints,
    required this.starGames,
    required this.cinderella,
    required this.seedOf,
  });

  final League league;
  final bool national;
  final String name; // "National Tournament" / "Northeast Tournament"
  final School champion, runnerUp;
  final List<RunGame> run;
  final List<Upset> upsets; // biggest first, at most three
  final List<School> semifinalists; // Finishing Four / conference semifinal
  final Player? star;
  final int starPoints, starGames;
  final School? cinderella; // lowest seed (national 7+, conference 6+) to reach the semifinal round, if any
  final int Function(School) seedOf;

  /// Seeds this far apart (e.g. 12 over 5) count as an upset.
  static const upsetGap = 5;

  /// The national tournament ([conference] null) or a conference tournament, once its final is played.
  static TournamentFacts? build(League league, {String? conference}) {
    final national = conference == null;
    final rounds = national ? league.nationalTournament : league.conferenceTournament[conference];
    final total = national ? 6 : 4;
    if (rounds == null || rounds.length < total) return null;
    final firstWeek = national ? conferenceChampionshipWeek + 1 : regularSeasonFinaleWeek + 1;
    int seedOf(School s) => national ? s.seed : s.conferenceRanking;
    String title(int round, int index) => national
        ? League.nationalGameTitle(round, index)
        : const {1: 'First Round', 2: 'Quarterfinal', 3: 'Semifinal', 4: 'Final'}[round]!;
    PlayedGame? played(Matchup m, int round) => league.playedGame(m.home.id, firstWeek + round - 1);

    final finalGame = played(rounds[total - 1].first, total);
    if (finalGame == null) return null;
    final champ = finalGame.result.winner, runnerUp = finalGame.result.loser;

    final run = <RunGame>[];
    final starTotals = <Player, int>{};
    final upsets = <Upset>[];
    for (var r = 1; r <= total; r++) {
      for (final (i, m) in rounds[r - 1].indexed) {
        final g = played(m, r);
        if (g == null) continue;
        final res = g.result;
        final w = res.winner, l = res.loser;
        final ws = res.homeWon ? res.homeScore : res.awayScore, ls = res.homeWon ? res.awayScore : res.homeScore;
        if (seedOf(w) - seedOf(l) >= upsetGap) {
          upsets.add(Upset(r, title(r, i), w, l, seedOf(w), seedOf(l), ws, ls, res.overtimes));
        }
        if (w.id != champ.id) continue;
        final roster = w.id == res.home.id ? res.homeRoster : res.awayRoster;
        Player? top;
        var topPts = -1;
        for (final p in roster) {
          final pts = res.playerBox[p.id]?['points']?.toInt() ?? 0;
          starTotals[p] = (starTotals[p] ?? 0) + pts;
          if (pts > topPts) {
            top = p;
            topPts = pts;
          }
        }
        run.add(RunGame(r, title(r, i), g, l, ws, ls, top, topPts < 0 ? 0 : topPts));
      }
    }
    upsets.sort((a, b) => b.gap != a.gap ? b.gap.compareTo(a.gap) : a.round.compareTo(b.round));

    Player? star;
    var starPoints = 0;
    starTotals.forEach((p, pts) {
      if (pts > starPoints) {
        star = p;
        starPoints = pts;
      }
    });

    final semis = rounds[total - 2].expand((m) => [m.home, m.away]).toList();
    final longshots = semis.where((s) => seedOf(s) >= (national ? 7 : 6)).toList()
      ..sort((a, b) => seedOf(b).compareTo(seedOf(a)));

    return TournamentFacts._(
      league: league,
      national: national,
      name: national ? 'National Tournament' : '$conference Tournament',
      champion: champ,
      runnerUp: runnerUp,
      run: run,
      upsets: upsets.take(3).toList(),
      semifinalists: semis,
      star: star,
      starPoints: starPoints,
      starGames: run.length,
      cinderella: longshots.isEmpty ? null : longshots.first,
      seedOf: seedOf,
    );
  }

  RunGame get title => run.last;
  bool get anyOvertime => run.any((g) => g.game.result.overtimes > 0) || upsets.any((u) => u.overtimes > 0);

  // ------------------------------------------------------------------------------------- the model

  @override
  String get kind => 'tournament';

  /// The round names the facts use; numbers inside them ("Finishing Four") are allowed.
  static const roundPhrases = ['Super Sixteen', 'Excellent Eight', 'Finishing Four', 'Terrific Two', 'Final Four'];

  @override
  String get instructions =>
      'You write the championship story for a college basketball news desk. Use only the facts you are given. '
      'Never use digits or spell out numbers, scores, seeds or statistics; the results are listed separately. '
      'Never invent players, quotes, injuries, coaches, venues, dates or events. Use school, mascot, player and round '
      'names exactly as written. The headline is at most twelve words and must include the champion\'s school name, '
      '"${champion.school}". The lede is two or '
      'three sentences: first the title game and how the champion\'s run went, then the biggest upsets elsewhere in '
      'the bracket. Do not call a game an upset unless it is listed as one.';

  String _seedWords(School s) {
    final seed = seedOf(s);
    if (national) {
      if (seed == 1) return 'a top seed';
      if (seed <= 4) return 'a high seed';
      if (seed <= 9) return 'a middle seed';
      return 'a double-digit seed';
    }
    if (seed == 1) return 'the top seed';
    if (seed <= 4) return 'a high seed';
    if (seed <= 8) return 'a middle seed';
    return 'a low seed';
  }

  String _roundWords(int round) => national
      ? const {
          1: 'the opening round',
          2: 'the next round',
          3: 'the Super Sixteen',
          4: 'the Excellent Eight',
          5: 'the Finishing Four',
          6: 'the Terrific Two',
        }[round]!
      : const {1: 'the opening round', 2: 'the quarterfinals', 3: 'the semifinals', 4: 'the final'}[round]!;

  static String _how(int margin, int overtimes) {
    if (overtimes > 1) return 'in multiple overtimes';
    if (overtimes == 1) return 'in overtime';
    if (margin <= 3) return 'in a nail-biter';
    if (margin <= 9) return 'in a competitive game';
    if (margin <= 19) return 'comfortably';
    return 'in a blowout';
  }

  static const _grades = {1: 'freshman', 2: 'sophomore', 3: 'junior', 4: 'senior'};
  static const _positions = {
    1: 'point guard',
    2: 'shooting guard',
    3: 'small forward',
    4: 'power forward',
    5: 'center',
  };

  /// Close games of the run (single digits or overtime), toughest first.
  List<RunGame> get closeGames => run.where((g) => g.margin <= 9 || g.game.result.overtimes > 0).toList()
    ..sort((a, b) {
      final ot = b.game.result.overtimes.compareTo(a.game.result.overtimes);
      return ot != 0 ? ot : a.margin.compareTo(b.margin);
    });

  /// The best-seeded opponent beaten before the final, if it was a top-four seed.
  RunGame? get bestWin {
    final before = run.take(run.length - 1).where((g) => seedOf(g.opponent) <= 4).toList()
      ..sort((a, b) => seedOf(a.opponent).compareTo(seedOf(b.opponent)));
    return before.isEmpty ? null : before.first;
  }

  /// Upsets that didn't involve the champion (its own run is told separately), at most two.
  List<Upset> get otherUpsets =>
      upsets.where((u) => u.winner.id != champion.id && u.loser.id != champion.id).take(2).toList();

  /// The fact sheet is deliberately short and already summarised: a small on-device model handed a
  /// game-by-game list tends to over-generalise ("blowouts in each round"). The full run is in
  /// [statLine].
  @override
  String toPrompt() {
    final c = champion.school;
    final t = title;
    final b = StringBuffer()
      ..writeln('Tournament: the $name.')
      ..writeln('Champion: $c ${champion.mascot}, ${_seedWords(champion)}.')
      ..writeln(
        'Title game (${_roundWords(t.round)}): $c beat ${runnerUp.school} ${runnerUp.mascot}, '
        '${_seedWords(runnerUp)}, ${_how(t.margin, t.game.result.overtimes)}.',
      );

    // how the run went, summarised here rather than by the model
    final close = closeGames.where((g) => g != t).toList();
    if (close.isEmpty) {
      b.writeln('How the run went: $c won all of its games before the final comfortably.');
    } else if (close.length <= 2) {
      final g = close.first;
      b.writeln(
        'How the run went: $c won most of its games comfortably but needed to win '
        '${_how(g.margin, g.game.result.overtimes)} to get past ${g.opponent.school}, ${_seedWords(g.opponent)}, '
        'in ${_roundWords(g.round)}.',
      );
    } else {
      final g = close.first;
      b.writeln(
        'How the run went: $c survived several close games; the toughest was against ${g.opponent.school}, '
        '${_seedWords(g.opponent)}, in ${_roundWords(g.round)}.',
      );
    }
    final best = bestWin;
    if (best != null && best.opponent != (close.isEmpty ? null : close.first.opponent)) {
      b.writeln(
        'Its biggest win before the final: ${best.opponent.school}, ${_seedWords(best.opponent)}, '
        'in ${_roundWords(best.round)}.',
      );
    }
    if (seedOf(champion) >= TournamentFacts.upsetGap) b.writeln('$c won the title as an underdog.');

    final s = star;
    if (s != null) {
      b.writeln(
        'Leading scorer for $c across the tournament: ${s.name}, a ${_grades[s.gradeid]} '
        '${_positions[s.positionid]}.',
      );
    }

    final others = otherUpsets;
    if (others.isNotEmpty) {
      b.writeln('Biggest upsets elsewhere in the bracket:');
      for (final u in others) {
        b.writeln(
          '- ${u.winner.school}, ${_seedWords(u.winner)}, beat ${u.loser.school}, ${_seedWords(u.loser)}, '
          'in ${_roundWords(u.round)}.',
        );
      }
    } else {
      b.writeln('There were no big upsets elsewhere in the bracket.');
    }
    final cin = cinderella;
    if (cin != null && cin.id != champion.id) {
      b.writeln(
        cin.id == runnerUp.id
            ? '${cin.school}, ${_seedWords(cin)}, made a surprise run all the way to the title game.'
            : '${cin.school}, ${_seedWords(cin)}, made a surprise run to ${_roundWords(national ? 5 : 3)}.',
      );
    }
    b.writeln('Write only about these facts and do not describe any other game.');
    if (national) {
      b.writeln('Use the round names exactly as written.');
    }
    return b.toString();
  }

  /// Players the story may name.
  Iterable<Player> get _players => {?star};

  /// Schools the story may name: the champion, its opponents, the upsets and the semifinalists.
  Iterable<School> get _schools => {
    champion,
    runnerUp,
    for (final g in run) g.opponent,
    for (final u in upsets) ...[u.winner, u.loser],
    ...semifinalists,
  };

  @override
  bool isFaithfulRecap(String headline, String lede) {
    // the headline must name the champion exactly
    if (!headline.contains(champion.school)) return false;
    // a lede of two to four sentences, in the model's own words
    if (sentenceCount(lede, league) > 4 || copiesFactLabels(lede)) return false;
    // the title game's tone must match its margin
    final t = title, ot = t.game.result.overtimes;
    for (final sentence in '$headline. $lede'.split(RegExp(r'(?<=[.!?])\s+'))) {
      if (!RegExp(r'title|final|championship|Terrific Two', caseSensitive: false).hasMatch(sentence)) continue;
      if (t.margin >= 10 &&
          ot == 0 &&
          RegExp(r'\b(close|nail|tight|thrill)', caseSensitive: false).hasMatch(sentence)) {
        return false;
      }
      if (t.margin <= 3 && RegExp(r'\b(blowout|rout|easil|dominat|cruis)', caseSensitive: false).hasMatch(sentence)) {
        return false;
      }
    }
    return isFaithful('$headline. $lede');
  }

  @override
  bool isFaithful(String text) {
    if (!text.contains(champion.school)) return false; // the story is about the champion
    // sweeping claims about the whole run (over-generalising) and talk about the fact sheet itself
    if (RegExp(r'\b(every|each|listed|facts?)\b', caseSensitive: false).hasMatch(text)) return false;
    return faithfulText(
      text,
      league: league,
      schools: _schools,
      players: _players,
      overtime: anyOvertime,
      allowedPhrases: [...roundPhrases, 'next round', 'opening round'],
    );
  }

  // --------------------------------------------------------------------------------------- the code

  String _line(School a, int aSeed, int aPts, School b, int bSeed, int bPts, int ot) =>
      '($aSeed) ${a.school} $aPts, ($bSeed) ${b.school} $bPts${ot == 0
          ? ''
          : ot == 1
          ? ' (OT)'
          : ' (${ot}OT)'}';

  @override
  String statLine() {
    final b = StringBuffer("${champion.school}'s run (${champion.record}):\n");
    for (final g in run) {
      b.write(
        '• ${g.title}: ${_line(champion, seedOf(champion), g.championScore, g.opponent, seedOf(g.opponent), g.opponentScore, g.game.result.overtimes)}',
      );
      if (g.topScorer != null) b.write(' — ${g.topScorer!.name} ${g.topPoints}');
      b.writeln();
    }
    final s = star;
    if (s != null && starGames > 0) {
      b.writeln(
        '\nLeading scorer: ${s.name}, $starPoints points in $starGames games '
        '(${(starPoints / starGames).toStringAsFixed(1)} per game).',
      );
    }
    if (upsets.isNotEmpty) {
      b.writeln('\nBiggest upsets:');
      for (final u in upsets) {
        b.writeln(
          '• ${u.title}: ${_line(u.winner, u.winnerSeed, u.winnerScore, u.loser, u.loserSeed, u.loserScore, u.overtimes)}',
        );
      }
    }
    final cin = cinderella;
    if (cin != null && cin.id != champion.id) {
      b.writeln(
        '\nCinderella: (${seedOf(cin)}) ${cin.school} reached the '
        '${cin.id == runnerUp.id ? (national ? 'Terrific Two' : 'final') : (national ? 'Finishing Four' : 'semifinals')}.',
      );
    }
    return b.toString().trimRight();
  }

  @override
  ({String headline, String lede}) templateStory() {
    final c = champion.school;
    final t = title;
    final headline = national ? '$c wins the National Tournament' : '$c wins the $name';
    final ot = t.game.result.overtimes;
    final lede = StringBuffer(
      '$c, ${national ? 'a' : 'the'} No. ${seedOf(champion)} seed, beat ${runnerUp.school} ${t.championScore}-${t.opponentScore}'
      '${ot > 0 ? ' in overtime' : ''} in the ${national ? 'Terrific Two' : 'final'} to finish a '
      '${run.length}-game run.',
    );
    final s = star;
    if (s != null) lede.write(' ${s.name} led the way with $starPoints points over the tournament.');
    if (upsets.isNotEmpty) {
      final u = upsets.first;
      lede.write(
        ' The biggest shock came in ${national ? u.title : 'the ${u.title}'}, when No. ${u.winnerSeed} seed ${u.winner.school} '
        'knocked off No. ${u.loserSeed} seed ${u.loser.school}.',
      );
    }
    final cin = cinderella;
    if (cin != null && cin.id != champion.id) {
      lede.write(
        cin.id == runnerUp.id
            ? ' No. ${seedOf(cin)} seed ${cin.school} made it all the way to the ${national ? 'Terrific Two' : 'final'}.'
            : ' No. ${seedOf(cin)} seed ${cin.school} made it all the way to the '
                  '${national ? 'Finishing Four' : 'semifinals'}.',
      );
    }
    return (headline: headline, lede: lede.toString());
  }
}
