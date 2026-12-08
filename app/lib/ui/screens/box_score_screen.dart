import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoSegmentedControl;
import 'package:material_ui/material_ui.dart';

import '../../engine/game_engine.dart';
import '../../league/league.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../app_state.dart';
import '../style.dart';

/// Port of LiveBoxScoreState (the original "gameFeed" route).
///
/// [live]: the game is replayed play by play. The delay before the next play is
/// `((min(|clock gap|, 60) * 60 + 200) * (5 - speed)^3) ~/ 9` ms, speed slider 2.0-4.5 (starts at 2.75).
/// The bottom button is "Sim Game" (jump to the final) until the game ends, then "Continue".
/// Not live: the same screen opened on the final state (box scores from news, schedule, dashboard).
class BoxScoreScreen extends StatefulWidget {
  const BoxScoreScreen({super.key, required this.game, this.initialTab = 0, this.live = false});
  final PlayedGame game;
  final int initialTab; // 0 Gamecast, 1 Team Stats, 2 Box Score
  final bool live;

  @override
  State<BoxScoreScreen> createState() => _BoxScoreScreenState();
}

class _BoxScoreScreenState extends State<BoxScoreScreen> {
  late final List<FeedEvent> _feed = widget.game.result.feed;
  late int _tile = widget.live ? 1 : _feed.length; // number of plays shown (f20)
  double _speed = 2.75; // f21
  bool _paused = false;
  bool _homeSelected = true; // box score toggle (f17)
  Timer? _timer;
  Color? _homeColor, _awayColor;

  School get _home => widget.game.home;
  School get _away => widget.game.away;
  bool get _finished => _tile >= _feed.length;
  FeedEvent get _current => _feed[math.max(_tile - 1, 0)];

  @override
  void initState() {
    super.initState();
    if (widget.live) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (widget.live) widget.game.result.releaseLiveSnapshots();
    super.dispose();
  }

  /// incrementTileCount
  void _schedule() {
    if (_finished) return;
    final int ms;
    if (_paused) {
      ms = 400;
    } else {
      final gap = math.min((_feed[_tile].time - _current.time).abs(), 60);
      ms = ((gap * 60 + 200) * math.pow(5.0 - _speed, 3)).toInt() ~/ 9;
    }
    _timer = Timer(Duration(milliseconds: ms), () {
      if (!mounted) return;
      if (!_paused && _tile < _feed.length) setState(() => _tile++);
      _schedule();
    });
  }

  /// _simGame: jump straight to the final.
  void _simToEnd() {
    _timer?.cancel();
    setState(() => _tile = _feed.length);
  }

  void _teamColors(AppStyle style) {
    if (_homeColor != null) return;
    final h = schoolColorSensitive(_home, dark: style.dark);
    var a = schoolColorSensitive(_away, dark: style.dark);
    double dist(Color x, Color y) =>
        ((x.r - y.r) * (x.r - y.r) + (x.g - y.g) * (x.g - y.g) + (x.b - y.b) * (x.b - y.b)) * 255 * 255;
    if (dist(h, a) < 90 * 90) {
      // too close to tell apart: use the away school's secondary colour (or the text colour)
      final s = hexToColor(_away.secondaryColor);
      a = dist(h, s) >= 90 * 90 && (s.computeLuminance() - style.backColor.computeLuminance()).abs() > 0.1
          ? s
          : style.textColor;
    }
    _homeColor = h;
    _awayColor = a;
  }

  Color _colorOf(int schoolId) => schoolId == _home.id ? _homeColor! : _awayColor!;

  static String _clock(int t) => '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    _teamColors(style);
    final original = style.mode == UiMode.original;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: style.backColor,
          foregroundColor: style.greyText,
          centerTitle: true,
          title: Text('${_home.abbr} vs. ${_away.abbr}', style: style.plain(color: style.textColor, size: 20)),
          actions: [
            if (widget.live && !_finished)
              IconButton(
                tooltip: _paused ? 'Play' : 'Pause',
                icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                onPressed: () => setState(() => _paused = !_paused),
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(184),
            child: Column(
              children: [
                _scoreTile(style),
                TabBar(
                  indicatorColor: style.textColor,
                  indicatorWeight: 2,
                  labelColor: style.textColor,
                  unselectedLabelColor: style.greyText,
                  labelStyle: style.bold(size: 15),
                  unselectedLabelStyle: style.plain(size: 15),
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(text: 'Gamecast'),
                    Tab(text: 'Team Stats'),
                    Tab(text: 'Box Score'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(children: [_gamecast(style), _teamStats(style), _boxScore(style)]),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: widget.live
            ? FloatingActionButton.extended(
                heroTag: null,
                tooltip: _finished ? 'Continue' : 'Sim to End',
                backgroundColor: original ? OriginalStyle.cdSecondary : null,
                foregroundColor: original ? Colors.white : null,
                onPressed: _finished ? () => Navigator.of(context).pop() : _simToEnd,
                icon: Icon(_finished ? Icons.arrow_forward : Icons.fast_forward),
                label: Text(
                  _finished ? 'Continue' : 'Sim Game',
                  style: style.bold(size: 17, color: original ? Colors.white : null).copyWith(letterSpacing: 1.1),
                ),
              )
            : null,
      ),
    );
  }

  // ------------------------------------------------------------------------------------- score

  Widget _scoreTile(AppStyle style) {
    final e = _finished ? null : _current;
    final homeScore = e?.homeScore ?? widget.game.result.homeScore;
    final awayScore = e?.awayScore ?? widget.game.result.awayScore;
    final String status;
    if (_finished) {
      final ot = widget.game.result.overtimes;
      status =
          'F${ot == 0
              ? ''
              : ot == 1
              ? '/OT'
              : '/${ot}OT'}';
    } else {
      status = '${e!.half < 3 ? 'Half ${e.half}' : 'Overtime ${e.half - 2}'}\n${_clock(e.time)}';
    }
    Widget row(School s, int score, int other) {
      final Color nameColor;
      final Color scoreColor;
      if (_finished) {
        nameColor = score > other ? style.textColor : style.greyText;
        scoreColor = nameColor;
      } else {
        nameColor = _colorOf(s.id);
        scoreColor = style.greyText;
      }
      return ListTile(
        leading: SchoolAvatar(s),
        title: Text(
          s.school,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _finished && score > other
              ? style.bold(size: 17, color: nameColor)
              : style.plain(size: 17, color: nameColor),
        ),
        trailing: Text('$score', style: style.bold(size: 32, color: scoreColor)),
      );
    }

    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [row(_home, homeScore, awayScore), row(_away, awayScore, homeScore)],
          ),
        ),
        SizedBox(
          width: 84,
          child: Text(status, textAlign: TextAlign.center, style: style.plain(size: 14)),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------------- gamecast

  Widget _gamecast(AppStyle style) {
    return Column(
      children: [
        if (widget.live)
          Container(
            height: 40,
            color: style.frontColor,
            alignment: Alignment.center,
            child: SizedBox(
              width: 200,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: style.textColor,
                  inactiveTrackColor: style.textColor.withValues(alpha: 0.3),
                  thumbColor: style.textColor,
                  trackHeight: 2,
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                child: Slider(
                  value: _speed,
                  min: 2.0,
                  max: 4.5,
                  onChanged: _finished ? null : (v) => setState(() => _speed = v),
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: _tile,
            itemBuilder: (context, i) => _event(style, _feed[_tile - i - 1]),
          ),
        ),
      ],
    );
  }

  /// _buildGameFlowEvent: 8px team stripe (solid for made shots), time, play, score.
  Widget _event(AppStyle style, FeedEvent e) {
    final made = e.event.contains('made');
    final neutral = e.school != _home.id && e.school != _away.id;
    final stripe = neutral ? style.backColor : _colorOf(e.school).withValues(alpha: made ? 1.0 : 0.375);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: stripe, width: 8),
          right: BorderSide(color: style.backColor, width: 8),
        ),
      ),
      child: ListTile(
        leading: SizedBox(width: 44, child: Text(_clock(e.time), style: style.plain(size: 15))),
        title: Text(
          e.event,
          style: made && !neutral ? style.bold(size: 15, color: _colorOf(e.school)) : style.plain(size: 15),
        ),
        trailing: Text('${e.homeScore}-${e.awayScore}', style: style.plain(size: 15)),
      ),
    );
  }

  // -------------------------------------------------------------------------------- team stats

  Map<String, num> _teamBox(School s) {
    final snap = _finished ? null : _current.schoolStats;
    if (snap != null && !_finished) return snap[s.id]!;
    final r = widget.game.result;
    return s.id == r.home.id ? r.homeBox : r.awayBox;
  }

  Map<String, num> _playerBox(Player p) {
    final snap = _finished ? null : _current.boxScore;
    if (snap != null && !_finished) return snap[p.id]!;
    return widget.game.result.playerBox[p.id]!;
  }

  Widget _teamStats(AppStyle style) {
    final h = _teamBox(_home), a = _teamBox(_away);
    const stats = [
      'fgm',
      'fga',
      'fgp',
      'tpm',
      'tpa',
      'tpp',
      'ftm',
      'fta',
      'ftp',
      'assists',
      'rebounds',
      'steals',
      'blocks',
      'turnovers',
      'fouls',
    ];
    num pct(Map<String, num> b, String k) {
      final m = b['${k}m']!, att = b['${k}a']!;
      return att == 0 ? 0 : (1000 * m / att).round() / 10;
    }

    Widget header() => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          for (final (label, color) in [(_home.abbr, _homeColor), ('Matchup', null), (_away.abbr, _awayColor)])
            Expanded(
              child: Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: color == null
                    ? null
                    : BoxDecoration(
                        border: Border(bottom: BorderSide(color: color, width: 3)),
                      ),
                child: Text(label, textAlign: TextAlign.center, style: style.bold(size: 16)),
              ),
            ),
        ],
      ),
    );

    Widget row(String stat) {
      final isPct = stat.endsWith('p');
      final hv = isPct ? pct(h, stat.substring(0, 2)) : h[stat]!;
      final av = isPct ? pct(a, stat.substring(0, 2)) : a[stat]!;
      final lowerBetter = stat == 'fouls' || stat == 'turnovers';
      final hBetter = lowerBetter ? hv < av : hv > av;
      final aBetter = lowerBetter ? av < hv : av > hv;
      final label = isPct
          ? '${stat.substring(0, 2).toUpperCase()}%'
          : stat.length > 3
          ? '${stat[0].toUpperCase()}${stat.substring(1)}'
          : stat.toUpperCase();
      String fmt(num v) => isPct ? v.toStringAsFixed(1) : '$v';
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: style.greyText.withValues(alpha: 0.2))),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                fmt(hv),
                textAlign: TextAlign.center,
                style: hBetter ? style.bold(size: 16) : style.plain(size: 16),
              ),
            ),
            Expanded(
              child: Text(label, textAlign: TextAlign.center, style: style.plain(size: 15)),
            ),
            Expanded(
              child: Text(
                fmt(av),
                textAlign: TextAlign.center,
                style: aBetter ? style.bold(size: 16) : style.plain(size: 16),
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [header(), for (final s in stats) row(s)],
    );
  }

  // --------------------------------------------------------------------------------- box score

  Widget _boxScore(AppStyle style) {
    final school = _homeSelected ? _home : _away;
    final r = widget.game.result;
    final roster =
        (school.id == r.home.id ? r.homeRoster : r.awayRoster).where((p) => r.playerBox[p.id]!['minutes']! > 0).toList()
          ..sort((x, y) {
            final c = x.lineup.compareTo(y.lineup);
            return c != 0 ? c : x.role.compareTo(y.role);
          });
    Color sel(bool home) => home ? _homeColor! : _awayColor!;

    Widget stat(String k, String v) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(k, style: style.plain(size: 14)),
        Text(' $v', style: style.bold(size: 14)),
      ],
    );

    Widget player(Player p) {
      final b = _playerBox(p);
      return ListTile(
        isThreeLine: true,
        leading: PlayerAvatar(appearance: p.appearance, jersey: p.jersey, school: school, background: style.frontColor),
        title: Text(p.name, style: style.bold(size: 17)),
        trailing: Text(p.position, style: style.plain(size: 14)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  stat('P:', '${b['points']}'),
                  stat('A:', '${b['assists']}'),
                  stat('R:', '${b['rebounds']}'),
                  stat('S:', '${b['steals']}'),
                  stat('B:', '${b['blocks']}'),
                  stat('TO:', '${b['turnovers']}'),
                  stat('F:', '${b['fouls']}'),
                ],
              ),
              Wrap(
                spacing: 16,
                children: [
                  stat('FG:', '${b['fgm']}/${b['fga']}'),
                  stat('3P:', '${b['tpm']}/${b['tpa']}'),
                  stat('FT:', '${b['ftm']}/${b['fta']}'),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: CupertinoSegmentedControl<bool>(
            groupValue: _homeSelected,
            selectedColor: sel(_homeSelected),
            borderColor: sel(_homeSelected),
            unselectedColor: style.backColor,
            pressedColor: sel(!_homeSelected).withValues(alpha: 0.15),
            children: {
              true: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _home.abbr,
                  style: style.plain(size: 15, color: _homeSelected ? contrastOn(sel(true)) : style.greyText),
                ),
              ),
              false: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _away.abbr,
                  style: style.plain(size: 15, color: !_homeSelected ? contrastOn(sel(false)) : style.greyText),
                ),
              ),
            },
            onValueChanged: (v) => setState(() => _homeSelected = v),
          ),
        ),
        for (final p in roster) player(p),
      ],
    );
  }
}
