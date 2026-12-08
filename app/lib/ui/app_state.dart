import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../util/app_log.dart';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/game_data.dart';
import '../league/league.dart';
import '../league/sanity.dart';
import '../league/save_store.dart';
import '../news/news_ai.dart';
import 'style.dart';

/// App-wide state. Preferences (interface style, dark mode, dismissed tutorials) are persisted the way
/// the original used `preferences` (initNewCoach, initDashboard, darkMode, ...).
class AppState extends ChangeNotifier {
  AppState({SharedPreferences? prefs, this.saves}) : _prefs = prefs {
    final p = prefs;
    if (p != null) {
      mode = p.getString(_kMode) == UiMode.modern.name ? UiMode.modern : UiMode.original;
      dark = p.getBool(_kDark) ?? false;
      seenTutorials.addAll(p.getStringList(_kTutorials) ?? const []);
      enhancedNews = p.getBool(_kEnhancedNews) ?? true;
    }
  }

  static const _kMode = 'uiMode';
  static const _kDark = 'darkMode';
  static const _kTutorials = 'seenTutorials';
  static const _kEnhancedNews = 'enhancedNews';

  static Future<AppState> load() async {
    final state = AppState(
      prefs: await SharedPreferences.getInstance(),
      saves: SaveStore(getApplicationDocumentsDirectory),
    );
    // warm up Apple Intelligence in the background so the first story is quick
    if (state.enhancedNews) unawaited(state.newsAi.prewarm());
    return state;
  }

  /// Save slots (null in widget tests that don't exercise saving).
  final SaveStore? saves;
  Future<void> _saving = Future.value();
  Object? lastSaveError;

  final SharedPreferences? _prefs;
  GameData? data;
  League? league;
  UiMode mode = UiMode.original;
  bool dark = false;

  /// Enhanced News: game stories written by the on-device model (Apple Intelligence on iOS).
  bool enhancedNews = true;
  NewsAi newsAi = NewsAi();

  /// "It's time to ..." tutorials already dismissed (original keys: initNewCoach, initNewGame, ...).
  final Set<String> seenTutorials = {};

  AppStyle get style => mode == UiMode.original ? OriginalStyle(dark: dark) : ModernStyle(dark: dark);

  Future<GameData> loadData() async =>
      data ??= await GameData.load((n) => rootBundle.loadString('assets/data/$n.json', cache: false));

  void setMode(UiMode m) {
    mode = m;
    _prefs?.setString(_kMode, m.name);
    notifyListeners();
  }

  void setDark(bool v) {
    dark = v;
    _prefs?.setBool(_kDark, v);
    notifyListeners();
  }

  void setEnhancedNews(bool v) {
    enhancedNews = v;
    _prefs?.setBool(_kEnhancedNews, v);
    notifyListeners();
  }

  bool tutorialSeen(String key) => seenTutorials.contains(key);

  void markTutorialSeen(String key) {
    if (seenTutorials.add(key)) _prefs?.setStringList(_kTutorials, seenTutorials.toList());
    notifyListeners();
  }

  /// Settings > Reset Tutorials.
  void resetTutorials() {
    seenTutorials.clear();
    _prefs?.remove(_kTutorials);
    notifyListeners();
  }

  /// New game or loaded game. A new game is saved right away so it shows up under Load Game.
  void startLeague(League l) {
    appLog.step('League: ${l.userSchool.school}, season ${l.userSeason}, week ${l.userWeek}');
    league = l;
    checkLeague('new game');
    notifyListeners();
    if (l.saveId == null) save();
  }

  /// Every change to the league autosaves, like the original, which wrote straight to SQLite.
  void leagueChanged({bool save = true}) {
    checkLeague(league?.currentWeekName ?? 'change');
    notifyListeners();
    if (save) this.save();
  }

  /// Queues a save of the current league; saves run one at a time, in order. Completes when this one is written.
  /// Dev Screen Gallery leagues are throwaway: nothing is written while this is on (debug builds only).
  bool sandbox = false;

  Future<void> save() {
    final l = league, store = saves;
    if (l == null || store == null || sandbox) return _saving;
    return _saving = _saving.then((_) async {
      try {
        await store.save(l);
        lastSaveError = null;
      } on Object catch (e) {
        lastSaveError = e;
        appLog.error(e, StackTrace.current, context: 'Save failed');
      }
    });
  }

  /// Runs the league's consistency checks and logs new issues ([where]: what just happened). Never throws.
  void checkLeague(String where) {
    final l = league;
    if (l == null) return;
    try {
      appLog.checkState(l.sanityIssues(), where: where);
    } on Object catch (e, st) {
      appLog.error(e, st, context: 'Consistency check after $where');
    }
  }

  /// One line on the open game for bug reports.
  String? describeGame() {
    final l = league;
    if (l == null) return null;
    return '${l.userSchool.school} (slot ${l.saveId}), season ${l.userSeason} (${l.seasonYear}), '
        'week ${l.userWeek} ${l.currentWeekName}${l.offseasonStep == null ? '' : ', ${l.offseasonStep}'}, '
        '${l.schools.length} schools';
  }

  /// Load Game: open a save slot.
  Future<void> loadSave(int id) async {
    appLog.info('Load Game: slot $id');
    final League l;
    try {
      l = await saves!.load(await loadData(), id);
    } on Object catch (e, st) {
      appLog.error(e, st, context: 'Load Game slot $id');
      rethrow;
    }
    appLog.step('Loaded: ${l.userSchool.school}, season ${l.userSeason}, week ${l.userWeek}');
    league = l;
    checkLeague('load');
    notifyListeners();
  }

  /// Quit to Main Menu: finish any pending save first.
  Future<void> closeLeague() async {
    await _saving;
    league = null;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension AppContext on BuildContext {
  AppState get app => AppScope.of(this);
  AppStyle get style => AppScope.of(this).style;
}
