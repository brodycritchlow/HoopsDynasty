import 'package:material_ui/material_ui.dart';

import '../league/league.dart';
import '../model/player.dart';
import '../model/school.dart';
import 'app_state.dart';
import 'style.dart';

/// scoreTile: two ListTiles (home over away) with avatars, names and scores; the loser is greyed.
class ScoreTile extends StatelessWidget {
  const ScoreTile({
    super.key,
    required this.home,
    required this.away,
    this.homeScore,
    this.awayScore,
    this.caption,
    this.onTap,
    this.rankOf,
  });
  final School home, away;
  final int? homeScore, awayScore;
  final String? caption;
  final VoidCallback? onTap;
  final int Function(School)? rankOf;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final played = homeScore != null && awayScore != null;
    Widget row(School s, int? score, bool won) {
      final dim = played && !won;
      final rank = rankOf?.call(s) ?? 0;
      return ListTile(
        dense: style.mode == UiMode.original,
        leading: SchoolAvatar(s, size: 36),
        title: Row(
          children: [
            if (rank > 0 && rank <= 25) Text('$rank ', style: style.plain(size: 13)),
            Flexible(child: SchoolName(s, size: 17, color: dim ? style.greyText : style.textColor)),
          ],
        ),
        subtitle: Text(s.record, style: style.plain(size: 13)),
        trailing: score == null
            ? null
            : Text('$score', style: style.bold(size: 26, color: dim ? style.greyText : style.textColor)),
      );
    }

    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(away, awayScore, played && awayScore! > homeScore!),
          row(home, homeScore, played && homeScore! > awayScore!),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(caption!, style: style.plain(size: 13), textAlign: TextAlign.right),
            ),
        ],
      ),
    );
  }
}

/// donutChart: 60x60 ring, value = bind((rating - 50) * 2, 0, 100) / 100, number in the middle.
class RatingDonut extends StatelessWidget {
  const RatingDonut({super.key, required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final frac = (((value - 50) * 2).clamp(0, 100)) / 100;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 60,
          height: 60,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: frac.toDouble(),
                  strokeWidth: 4,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.25),
                ),
              ),
              Text('$value', style: style.bold(size: 22)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(label, style: style.plain(size: 14)),
      ],
    );
  }
}

class JerseyAvatar extends StatelessWidget {
  const JerseyAvatar(this.player, this.school, {super.key, this.size = 40});
  final Player player;
  final School school;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bg = schoolPrimary(school);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(context.style.mode == UiMode.original ? size / 2 : 10),
      ),
      child: Text(
        player.jersey,
        style: TextStyle(
          fontFamily: 'Ciutadella',
          fontWeight: FontWeight.w700,
          color: contrastOn(bg),
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}

String heightDisplay(Player p) => "${p.heightInches ~/ 12}'${p.heightInches % 12}\"";

String perGame(int total, int games) => games == 0 ? '0.0' : (total / games).toStringAsFixed(1);

String gameCaption(League league, PlayedGame g) =>
    'Final${g.result.overtimes > 0 ? ' (${g.result.overtimes > 1 ? '${g.result.overtimes}' : ''}OT)' : ''} · ${weekName(g.week)}';
