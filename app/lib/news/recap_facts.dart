import '../league/league.dart';
import '../model/player.dart';
import '../model/school.dart';

/// What NewsAi needs to write any story: a number-free fact sheet for the on-device model, a
/// validator for what it writes back, the exact stats (always written by code) and a template
/// fallback.
abstract class RecapFacts {
  /// Tells the native side which output shape to use ('game' or 'tournament').
  String get kind;
  String get instructions;
  String toPrompt();
  bool isFaithful(String text);
  String statLine();
  ({String headline, String lede}) templateStory();

  /// Checks the model's headline and lede; stories with extra rules for either part override this.
  bool isFaithfulRecap(String headline, String lede) => isFaithful('$headline. $lede');
}

const numberWords = {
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
  'sixth',
};

/// Claims no fact sheet supports.
const bannedWords = {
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
  'opener',
  'wire-to-wire',
};

/// The shared validator: no digits or number words (except the round names and phrases the facts
/// themselves use), no abbreviations or schools beyond [schools], players only with their real first
/// names, no overtime unless [overtime], no banned claims, no stuttered words ("State State").
bool faithfulText(
  String text, {
  required League league,
  required Iterable<School> schools,
  required Iterable<Player> players,
  required bool overtime,
  Iterable<String> allowedPhrases = const [],
}) {
  if (RegExp(r'\d').hasMatch(text)) return false;
  var lower = text.toLowerCase().replaceAll(RegExp(r'top[- ]ten'), 'topten');
  for (final p in allowedPhrases) {
    lower = lower.replaceAll(p.toLowerCase(), ' ');
  }
  final words = lower.split(RegExp(r"[^a-z\-']+"));
  for (final w in words) {
    if (w == 'three-point' || w == 'three-pointer' || w == 'three-pointers') continue;
    if (w.split('-').any(numberWords.contains)) return false;
    if (bannedWords.contains(w)) return false;
  }
  if (!overtime && words.contains('overtime')) return false;
  if (RegExp(r'\b(\w+) \1\b', caseSensitive: false).hasMatch(text)) return false;
  if (hasWrongMascot(text, league)) return false;
  if (RegExp(r'start to finish', caseSensitive: false).hasMatch(text)) return false;

  final allowed = schools.toSet();
  // round names ("Finishing Four") are not misspelled school or mascot names ("Fighting ...")
  var named = text;
  for (final p in allowedPhrases) {
    named = named.replaceAll(RegExp(RegExp.escape(p), caseSensitive: false), ' ');
  }
  if (hasNearMissName(named, allowed, players: players)) return false;
  final abbrs = {...allowed.map((s) => s.abbr), for (final p in players) p.suffixname.replaceAll('.', '')};
  for (final m in RegExp(r'\b[A-Z]{2,5}\b').allMatches(text)) {
    if (!abbrs.contains(m.group(0))) return false;
  }
  // other schools, after removing names that legitimately appear (a player named "Austin")
  var rest = text;
  final names = [
    for (final p in players) p.name,
    for (final s in allowed) ...['${s.school} ${s.mascot}', s.school],
  ]..sort((a, b) => b.length.compareTo(a.length));
  for (final n in names) {
    rest = rest.replaceAll(n, ' ');
  }
  for (final s in league.schools) {
    if (allowed.contains(s)) continue;
    if (RegExp('\\b${RegExp.escape(s.school)}\\b').hasMatch(rest)) return false;
  }
  for (final p in players) {
    for (final m in RegExp("([A-Z][a-zA-Z.'\\-]*) ${RegExp.escape(p.lastname)}\\b").allMatches(text)) {
      if (m.group(1) != p.firstname) return false;
    }
  }
  return true;
}

/// A school named with someone else's mascot ("Lawrence Lions" for the Jayhawks).
bool hasWrongMascot(String text, League league) {
  final mascotWords = {for (final s in league.schools) s.mascot.split(' ').first};
  for (final s in league.schools) {
    for (final m in RegExp('\\b${RegExp.escape(s.school)} ([A-Z][a-z]+)').allMatches(text)) {
      final word = m.group(1)!;
      if (mascotWords.contains(word) && !s.mascot.startsWith(word)) return true;
    }
  }
  return false;
}

/// Fact-sheet labels copied into the story ("Star of the game: ...").
bool copiesFactLabels(String lede) => RegExp(r'\b[A-Z][a-z]+(?: [a-z]+)*: ').hasMatch(lede);

/// Sentences in [text], not counting periods inside school names ("St. James").
int sentenceCount(String text, League league) {
  var plain = text;
  for (final s in league.schools) {
    if (s.school.contains('.')) plain = plain.replaceAll(s.school, 'X');
  }
  return RegExp(r'[.!?](\s|$)').allMatches(plain).length;
}

/// Capitalised headline words that are not names ("Stuns" is not a misspelled "Storrs").
const _headlineWords = {
  'Stuns',
  'Edges',
  'Holds',
  'Rolls',
  'Beats',
  'Falls',
  'Takes',
  'Routs',
  'Rally',
  'Rallies',
  'Cruises',
  'Survives',
  'Outlasts',
  'Escapes',
  'Upsets',
  'Powers',
  'Pulls',
  'Slips',
  'Sinks',
  'Knocks',
  'Claims',
  'Storms',
  'Stays',
  'Stops',
  'Blows',
  'Comes',
  'Finds',
  'Makes',
  'Keeps',
  'Earns',
  'Rides',
  'Tops',
  'Downs',
  'Topples',
  'Thumps',
  'Hands',
  'Grabs',
  'Seals',
  'Snaps',
  'Steals',
  'Wins',
  'Fends',
  'Finishing',
  'Terrific',
  'Sweet',
  'Elite',
  'Final',
  'Title',
  'Champions',
};

int _editDistance(String a, String b) {
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = [i, ...List<int>.filled(b.length, 0)];
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// A misspelled school ("Tucson" for Tuscon, "Opioid" for Opelika): a capitalized word that starts
/// like one of [schools]' names and is close to it, but isn't it.
bool hasNearMissName(String text, Iterable<School> schools, {Iterable<Player> players = const []}) {
  final playerWords = {for (final p in players) ...p.name.split(' ')};
  final names = {
    for (final s in schools) ...s.school.split(RegExp(r'[ .()]+')).where((w) => w.length >= 5),
    for (final s in schools) ...s.mascot.split(' ').where((w) => w.length >= 5),
  };
  for (final m in RegExp(r'\b[A-Z][a-z]{4,}\b').allMatches(text)) {
    final w = m.group(0)!;
    if (names.contains(w) || playerWords.contains(w) || _headlineWords.contains(w)) continue;
    for (final n in names) {
      if (w.substring(0, 2) == n.substring(0, 2) && _editDistance(w, n) <= 4 && _editDistance(w, n) < n.length - 2) {
        return true;
      }
    }
  }
  return false;
}
