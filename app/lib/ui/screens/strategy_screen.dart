import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../style.dart';
import 'shell.dart';

/// Strategy: the user coach's offensive / defensive schemes (same items as Create Coach page 2).
class StrategyScreen extends StatelessWidget {
  const StrategyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final data = league.data;
    final coach = league.userCoach;
    Widget item(int n, bool offense) {
      final selected = (offense ? coach.offensiveScheme : coach.defensiveScheme) == n;
      return ListTile(
        title: Text((offense ? data.offensiveSchemes : data.defensiveSchemes)[n]!, style: style.bold(size: 16)),
        subtitle: Text(
          (offense ? data.offensiveSchemesDescriptions : data.defensiveSchemesDescriptions)[n] ?? '',
          style: style.plain(size: 14),
        ),
        trailing: selected ? const Icon(Icons.check, color: OriginalStyle.cdPrimary) : null,
        onTap: () {
          if (offense) {
            coach.offensiveScheme = n;
          } else {
            coach.defensiveScheme = n;
          }
          app.leagueChanged();
        },
      );
    }

    return Scaffold(
      backgroundColor: style.backColor,
      appBar: plainAppBar(context, 'Strategy'),
      body: ListView(
        children: [
          style.section(title: 'Offensive Scheme', children: [for (var n = 1; n <= 5; n++) item(n, true)]),
          style.section(title: 'Defensive Scheme', children: [for (var n = 1; n <= 5; n++) item(n, false)]),
        ],
      ),
    );
  }
}
