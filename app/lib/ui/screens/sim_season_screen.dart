import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../app_state.dart';
import '../style.dart';

/// LoadingSimWeek with simSeason / simRegularSeason set (Settings > Sim Season / Sim Regular Season):
/// simulates week after week, through the regular season (and with [wholeSeason] the conference and
/// national tournaments), showing the progress and a cancel button ("Cancelling Simulation..."), then
/// returns to the dashboard.
class SimSeasonScreen extends StatefulWidget {
  const SimSeasonScreen({super.key, required this.wholeSeason});
  final bool wholeSeason;

  @override
  State<SimSeasonScreen> createState() => _SimSeasonScreenState();
}

class _SimSeasonScreenState extends State<SimSeasonScreen> {
  bool _stop = false;
  bool _done = false;

  bool _more(League l) => widget.wholeSeason ? l.canSimWeek : l.userWeek <= regularSeasonFinaleWeek;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    while (mounted && !_stop && _more(league)) {
      league.simWeek();
      if (mounted) setState(() {});
      // let the progress repaint between weeks
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    await app.save();
    if (!mounted) return;
    _done = true;
    app.leagueChanged(save: false);
    // goHome: back to the dashboard
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final title = _stop ? 'Cancelling Simulation...' : 'Simulating Season...';
    return PopScope(
      canPop: _done,
      child: Scaffold(
        backgroundColor: style.backColor,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(color: OriginalStyle.cdPrimary),
                    ),
                    const SizedBox(height: 20),
                    Text(title, textAlign: TextAlign.center, style: style.plain(size: 17)),
                    const SizedBox(height: 6),
                    Text(
                      '${weekName(league.userWeek)} - ${league.seasonYear}',
                      textAlign: TextAlign.center,
                      style: style.plain(color: style.greyText, size: 15),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  tooltip: 'Cancel Simulation',
                  icon: Icon(Icons.close, color: style.greyText),
                  onPressed: _stop ? null : () => setState(() => _stop = true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
