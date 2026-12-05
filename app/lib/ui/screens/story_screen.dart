import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../news/game_facts.dart';
import '../../news/news_ai.dart';
import '../../news/recap_facts.dart';
import '../../news/tournament_facts.dart';
import '../app_state.dart';
import '../widgets.dart';
import 'box_score_screen.dart';
import 'conference_tournament_screen.dart';
import 'shell.dart';

/// A news story opened from the News tab: headline, final score, the story (written on-device by
/// Apple Intelligence when Enhanced News is on) and the exact box-score line. A tournament champion's
/// story recaps the whole run and the tournament's upsets instead of one game.
class StoryScreen extends StatefulWidget {
  const StoryScreen({super.key, required this.story});
  final NewsStory story;

  @override
  State<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends State<StoryScreen> {
  Recap? _recap;
  AiAvailability? _availability;
  bool _writing = false;

  @override
  void initState() {
    super.initState();
    final cached = widget.story.recap;
    if (cached is Recap) _recap = cached;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(force: false));
  }

  /// 'national', a conference name, or null. Stories saved before the field existed are recognised
  /// by their text ("... won the National Tournament.").
  String? get _tournament {
    final t = widget.story.tournament;
    if (t != null) return t;
    final m = RegExp(r'won the (.+) Tournament\.$').firstMatch(widget.story.story);
    if (m == null) return null;
    return m.group(1) == 'National' ? 'national' : m.group(1);
  }

  RecapFacts? _facts() {
    final league = context.app.league!;
    final t = _tournament;
    if (t != null && widget.story.season == league.userSeason) {
      return TournamentFacts.build(league, conference: t == 'national' ? null : t);
    }
    final game = widget.story.game;
    return game == null ? null : GameFacts.build(league, game);
  }

  /// The final, for stories saved before champion stories carried it.
  PlayedGame? get _game {
    final g = widget.story.game;
    if (g != null) return g;
    final facts = _tournament == null ? null : _facts();
    return facts is TournamentFacts ? facts.title.game : null;
  }

  Future<void> _load({required bool force}) async {
    final app = context.app;
    final facts = _facts();
    if (facts == null) return;
    final ai = app.newsAi;
    final availability = await ai.availability();
    if (!mounted) return;
    setState(() => _availability = availability);
    if (_recap != null && !force) return;
    setState(() => _writing = true);
    final recap = await ai.recap(facts, enabled: app.enhancedNews);
    if (!mounted) return;
    widget.story.recap = recap;
    setState(() {
      _recap = recap;
      _writing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final story = widget.story;
    final game = _game;
    final tournament = _tournament;
    final recap = _recap;
    final aiOn = app.enhancedNews && _availability == AiAvailability.available;

    Widget sourceNote() {
      final String text;
      if (recap?.source == RecapSource.ai) {
        text = AiAvailability.available.message;
      } else if (!app.enhancedNews) {
        text = 'Enhanced News is off';
      } else if (_availability != null && _availability != AiAvailability.available) {
        text = _availability!.message;
      } else {
        text = 'Standard recap';
      }
      return Row(
        children: [
          Icon(
            recap?.source == RecapSource.ai ? Icons.auto_awesome : Icons.article_outlined,
            size: 16,
            color: style.greyText,
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: style.plain(size: 13))),
        ],
      );
    }

    return Scaffold(
      backgroundColor: style.backColor,
      appBar: plainAppBar(context, weekName(story.week)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (game != null)
            style.section(
              children: [
                ScoreTile(
                  home: game.home,
                  away: game.away,
                  homeScore: game.result.homeScore,
                  awayScore: game.result.awayScore,
                  rankOf: (s) => s.nationalRanking,
                  caption: gameCaption(app.league!, game),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: game))),
                ),
              ],
            ),
          style.section(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: _writing && recap == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(story.story, style: style.bold(size: 20)),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                              const SizedBox(width: 12),
                              Text(aiOn ? 'Writing the story...' : 'Loading...', style: style.plain(size: 15)),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(recap?.headline ?? story.story, style: style.bold(size: 22)),
                          const SizedBox(height: 12),
                          if (recap != null) ...[
                            Text(
                              recap.lede,
                              style: style.plain(size: 17, color: style.textColor).copyWith(height: 1.35),
                            ),
                            const SizedBox(height: 12),
                            Text(recap.stats, style: style.plain(size: 15).copyWith(height: 1.35)),
                            const SizedBox(height: 16),
                          ],
                          sourceNote(),
                        ],
                      ),
              ),
              if (game != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => BoxScoreScreen(game: game))),
                        icon: const Icon(Icons.scoreboard_outlined),
                        label: Text(tournament != null ? 'Final' : 'Box Score'),
                      ),
                      if (tournament != null &&
                          story.season == app.league!.userSeason &&
                          (tournament == 'national' || tournament == app.league!.userSchool.conference))
                        TextButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => tournament == 'national'
                                  ? const NationalTournamentScreen()
                                  : const ConferenceTournamentScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.account_tree_outlined),
                          label: const Text('Bracket'),
                        ),
                      const Spacer(),
                      if (aiOn)
                        TextButton.icon(
                          onPressed: _writing ? null : () => _load(force: true),
                          icon: _writing
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.refresh),
                          label: const Text('Rewrite'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
