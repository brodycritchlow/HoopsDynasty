import '../league/league.dart';
import '../league/midseason.dart';
import '../model/player.dart';
import '../model/school.dart';
import 'recap_facts.dart';

/// One player's line in a game.
class PlayerLine {
  PlayerLine(this.player, this.school, this.points, this.rebounds, this.assists, this.threes);
  final Player player;
  final School school;
  final int points, rebounds, assists, threes;
}

/// Everything a recap may say about one game.
///
/// The on-device model only writes the story (headline + lede) from qualitative facts and is not
/// allowed to use numbers; every statistic shown to the player comes from [statLine], which is
/// generated here from the box score. [isFaithful] rejects model output that slips numbers in,
/// misnames a player or drags in a school that wasn't in the game.
class GameFacts extends RecapFacts {
  GameFacts._(
    this.league,
    this.game,
    this.winner,
    this.loser,
    this.winnerScore,
    this.loserScore,
    this.winnerLines,
    this.loserLines,
    this.rivalry,
    this.winnerStreak,
    this.neutral,
    this.homeTeam,
    this.winnerFg,
    this.loserFg,
    this.winner3,
    this.loser3,
  );

  final League league;
  final PlayedGame game;
  final School winner, loser;
  final int winnerScore, loserScore;
  final List<PlayerLine> winnerLines, loserLines; // top two scorers
  final String? rivalry; // 'conference' | 'national'
  final int winnerStreak;
  final bool neutral;
  final School homeTeam;
  final int winnerFg, loserFg;
  final (int, int) winner3, loser3; // made, attempted

  int get margin => winnerScore - loserScore;
  int get overtimes => game.result.overtimes;
  bool get upset => winner.nationalRanking > 25 && loser.nationalRanking <= 25;

  static GameFacts build(League league, PlayedGame g) {
    final r = g.result;
    final w = r.winner, l = r.loser;
    List<PlayerLine> lines(School s) {
      final roster = s.id == r.home.id ? r.homeRoster : r.awayRoster;
      final b = r.playerBox;
      final out = [
        for (final p in roster)
          if (b[p.id]!['minutes']! > 0)
            PlayerLine(
              p,
              s,
              b[p.id]!['points']!.toInt(),
              b[p.id]!['rebounds']!.toInt(),
              b[p.id]!['assists']!.toInt(),
              b[p.id]!['tpm']!.toInt(),
            ),
      ]..sort((a, c) => c.points.compareTo(a.points));
      return out.take(2).toList();
    }

    final wBox = w.id == r.home.id ? r.homeBox : r.awayBox;
    final lBox = w.id == r.home.id ? r.awayBox : r.homeBox;
    int pct(Map<String, num> x) => x['fga'] == 0 ? 0 : (100 * x['fgm']! / x['fga']!).round();

    String? rivalry;
    if (w.conferenceRival == l.id) rivalry = 'conference';
    if (w.nationalRival == l.id) rivalry = 'national';

    var streak = 0;
    for (final pg in league.games.reversed.where((x) => x.involves(w.id) && x.season == g.season && x.week <= g.week)) {
      if (!pg.wonBy(w.id)) break;
      streak++;
    }

    return GameFacts._(
      league,
      g,
      w,
      l,
      r.homeWon ? r.homeScore : r.awayScore,
      r.homeWon ? r.awayScore : r.homeScore,
      lines(w),
      lines(l),
      rivalry,
      streak,
      league.isNeutralGame(g),
      r.home,
      pct(wBox),
      pct(lBox),
      (wBox['tpm']!.toInt(), wBox['tpa']!.toInt()),
      (lBox['tpm']!.toInt(), lBox['tpa']!.toInt()),
    );
  }

  static const _grades = {1: 'freshman', 2: 'sophomore', 3: 'junior', 4: 'senior'};
  static const _positions = {
    1: 'point guard',
    2: 'shooting guard',
    3: 'small forward',
    4: 'power forward',
    5: 'center',
  };

  String _poll(School s) => s.nationalRanking <= 10
      ? 'a top-ten team in the national poll'
      : s.nationalRanking <= 25
      ? 'a ranked team in the national poll'
      : 'unranked';

  String get _result {
    if (overtimes > 1) return 'won in multiple overtimes';
    if (overtimes == 1) return 'won in overtime';
    if (margin <= 3) return 'won a nail-biter that came down to the final possessions';
    if (margin <= 9) return 'won a competitive game';
    if (margin <= 19) return 'won comfortably';
    return 'won in a blowout';
  }

  String _who(PlayerLine p) => '${p.player.name}, a ${_grades[p.player.gradeid]} ${_positions[p.player.positionid]}';

  /// Qualitative fact sheet for the model (deliberately free of numbers).
  @override
  String toPrompt() {
    final w = winner.school, l = loser.school;
    final b = StringBuffer()
      ..writeln('Winner: $w ${winner.mascot} ($w is ${_poll(winner)}).')
      ..writeln('Loser: $l ${loser.mascot} ($l is ${_poll(loser)}).')
      ..writeln('Result: $w $_result.')
      ..writeln(
        neutral
            ? 'The game was played on a neutral court.'
            : homeTeam.id == winner.id
            ? '$w won at home.'
            : '$w won on the road.',
      );
    if (upset) b.writeln('This was an upset: unranked $w beat ranked $l.');
    if (rivalry == 'conference') b.writeln('This was the conference arch-rivalry game between $w and $l.');
    if (rivalry == 'national') b.writeln('This was a national rivalry game between $w and $l.');
    if (winnerStreak >= 3) b.writeln('$w is on a winning streak.');
    if (winnerLines.isNotEmpty) b.writeln('Star of the game: ${_who(winnerLines.first)}, who led $w in scoring.');
    if (winnerLines.length > 1) b.writeln('Also strong for $w: ${_who(winnerLines[1])}.');
    if (loserLines.isNotEmpty) b.writeln('Best for $l: ${_who(loserLines.first)}.');
    final w3 = winner3.$2 == 0 ? 0 : winner3.$1 / winner3.$2, l3 = loser3.$2 == 0 ? 0 : loser3.$1 / loser3.$2;
    if (w3 - l3 > 0.15) b.writeln('$w was much better from three-point range.');
    if (winnerFg - loserFg >= 10) b.writeln('$w shot far better from the field.');
    if (loserFg > winnerFg) b.writeln('$l actually shot better from the field but still lost.');
    return b.toString();
  }

  @override
  String get kind => 'game';

  @override
  String get instructions => gameInstructions;

  static const gameInstructions =
      'You write headlines and ledes for a college basketball news desk. Use only the facts you are given. '
      'Never use digits or spell out numbers, scores, rankings or statistics; the box score is added separately. '
      'Never invent players, quotes, injuries, coaches, venues, dates or events. Use school, mascot and player names '
      'exactly as written. The headline is at most ten words. The lede is one or two sentences that tell the story of '
      'the game in a lively wire-service voice.';

  static const _numberWords = {
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
    'ten',
    'eleven',
    'twelve',
    'thirteen',
    'fourteen',
    'fifteen',
    'sixteen',
    'seventeen',
    'eighteen',
    'nineteen',
    'twenty',
    'thirty',
    'forty',
    'fifty',
    'sixty',
    'seventy',
    'eighty',
    'ninety',
    'hundred',
    'first',
    'second',
    'third',
    'fourth',
    'fifth',
  };

  /// Accepts model text only if it carries no numbers and gets every name right.
  /// The lede is one to three sentences in the model's own words.
  @override
  bool isFaithfulRecap(String headline, String lede) {
    if (sentenceCount(lede, league) > 3 || copiesFactLabels(lede)) return false;
    // the headline names the winner (school or mascot)
    if (!headline.contains(winner.school) && !headline.contains(winner.mascot.split(' ').first)) return false;
    if (RegExp(r'opener|start to finish|wire-to-wire', caseSensitive: false).hasMatch('$headline $lede')) return false;
    return isFaithful('$headline. $lede');
  }

  @override
  bool isFaithful(String text) {
    if (RegExp(r'\d').hasMatch(text)) return false;
    // "top-ten" / "top ten" comes from the facts themselves
    final words = text.toLowerCase().replaceAll(RegExp(r'top[- ]ten'), 'topten').split(RegExp(r"[^a-z\-']+"));
    // "three-point range" is fine; any other number word ("thirty-four", "seventy") is not
    for (final w in words) {
      if (w == 'three-point' || w == 'three-pointer' || w == 'three-pointers') continue;
      if (w.split('-').any(_numberWords.contains)) return false;
    }
    // invented abbreviations ("USC", "UVA") - only the two schools' own abbreviations are allowed
    final suffixes = {
      for (final p in [...winnerLines, ...loserLines]) p.player.suffixname.replaceAll('.', ''),
    };
    for (final m in RegExp(r'\b[A-Z]{2,5}\b').allMatches(text)) {
      final a = m.group(0)!;
      if (a != winner.abbr && a != loser.abbr && !suffixes.contains(a)) return false; // "IV" in a name is fine
    }
    // claims the facts can't support
    const banned = {
      'undefeated',
      'unbeaten',
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
      'career-high',
      'season-high',
      'injury',
      'injured',
      'coach',
      'crowd',
      'fans',
      'arena',
      'buzzer-beater',
    };
    for (final w in words) {
      if (banned.contains(w)) return false;
    }
    if (overtimes == 0 && words.contains('overtime')) return false;
    if (RegExp(r'\b(\w+) \1\b', caseSensitive: false).hasMatch(text)) return false; // "State State"
    if (hasWrongMascot(text, league)) return false;
    if (hasNearMissName(
      text,
      [winner, loser],
      players: [
        for (final p in [...winnerLines, ...loserLines]) p.player,
      ],
    )) {
      return false;
    } // "Ophelia" for Opelika
    // a player credited to the wrong team ("X ... for <other school>")
    for (final (mine, other) in [(winnerLines, loser), (loserLines, winner)]) {
      for (final p in mine) {
        if (RegExp('${RegExp.escape(p.player.name)}[^.]*\\bfor (the )?${RegExp.escape(other.school)}\\b')
            .hasMatch(text)) {
          return false;
        }
      }
    }
    // no other schools (after removing names that legitimately appear, e.g. a player named "Austin")
    var rest = text;
    for (final name in [
      for (final p in [...winnerLines, ...loserLines]) p.player.name,
      '${winner.school} ${winner.mascot}',
      '${loser.school} ${loser.mascot}',
      winner.school,
      loser.school,
    ]) {
      rest = rest.replaceAll(name, ' ');
    }
    for (final s in league.schools) {
      if (s.id == winner.id || s.id == loser.id) continue;
      if (RegExp('\\b${RegExp.escape(s.school)}\\b').hasMatch(rest)) return false;
    }
    // player last names must come with the right first name (or stand alone)
    for (final p in [...winnerLines, ...loserLines]) {
      final last = RegExp.escape(p.player.lastname);
      for (final m in RegExp("([A-Z][a-zA-Z.'\\-]*) $last\\b").allMatches(text)) {
        if (m.group(1) != p.player.firstname) return false;
      }
    }
    return true;
  }

  static String _n(int n, String one, String many) => '$n ${n == 1 ? one : many}';

  /// Box-score sentences, always exact.
  @override
  String statLine() {
    final b = StringBuffer();
    if (winnerLines.isNotEmpty) {
      final s = winnerLines.first;
      b.write(
        '${s.player.name} had ${_n(s.points, 'point', 'points')}, ${_n(s.rebounds, 'rebound', 'rebounds')} and '
        '${_n(s.assists, 'assist', 'assists')} for ${winner.school} (${winner.record})',
      );
      if (winnerLines.length > 1) {
        final t = winnerLines[1];
        b.write(', and ${t.player.name} added ${_n(t.points, 'point', 'points')}');
      }
      b.write('. ');
    }
    if (loserLines.isNotEmpty) {
      final s = loserLines.first;
      b.write('${s.player.name} scored ${s.points} for ${loser.school} (${loser.record}). ');
    }
    b.write(
      '${winner.school} shot $winnerFg percent from the field and ${winner3.$1} of ${winner3.$2} from three; '
      '${loser.school} shot $loserFg percent and ${loser3.$1} of ${loser3.$2} from three.',
    );
    return b.toString();
  }

  /// Template story used when Apple Intelligence is unavailable or its output is rejected.
  @override
  ({String headline, String lede}) templateStory() {
    final w = winner.school, l = loser.school;
    final verb = overtimes > 0
        ? 'outlasts'
        : margin >= 20
        ? 'routs'
        : margin >= 10
        ? 'rolls past'
        : margin <= 3
        ? 'edges'
        : 'beats';
    final headline = '$w $verb $l';
    final star = winnerLines.isEmpty ? null : winnerLines.first;
    final where = neutral ? 'on a neutral floor' : (homeTeam.id == winner.id ? 'at home' : 'on the road');
    final lede = StringBuffer(upset ? 'Unranked $w knocked off ranked $l $where' : '$w $_result $where against $l');
    if (rivalry != null) lede.write(' in a rivalry showdown');
    lede.write('.');
    if (star != null) lede.write(' ${star.player.name} led the way.');
    if (winnerStreak >= 3) lede.write(' The win keeps $w\'s streak alive.');
    return (headline: headline, lede: lede.toString());
  }
}
