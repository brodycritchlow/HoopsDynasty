import 'package:material_ui/material_ui.dart';

import '../../league/league.dart';
import '../../league/nil.dart';
import '../../league/transfers.dart';
import '../../model/player.dart';
import '../app_state.dart';
import '../style.dart';
import 'dashboard_tabs.dart' show openPlayer;
import 'loading_sim_screen.dart';
import 'recruiting_screen.dart';

Widget _header(BuildContext context, List<(String, String)> cells) {
  final style = context.style;
  return Container(
    color: style.frontColor,
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        for (final (label, value) in cells)
          Expanded(
            child: Column(
              children: [
                Text(label, style: style.plain(color: style.greyText, size: 15)),
                Text(value, style: style.bold(size: 19)),
              ],
            ),
          ),
      ],
    ),
  );
}

Widget _fab(BuildContext context, String label, VoidCallback onPressed) {
  final style = context.style;
  final original = style.mode == UiMode.original;
  return FloatingActionButton.extended(
    heroTag: null,
    backgroundColor: original ? OriginalStyle.cdSecondary : null,
    foregroundColor: original ? Colors.white : null,
    onPressed: onPressed,
    icon: const Icon(Icons.arrow_forward),
    label: Text(label, style: style.bold(size: 18, color: original ? Colors.white : null)),
  );
}

String _line(Player p) => '${p.position} · ${p.grade} · ${p.overall} OVR · ${p.pot} POT';

/// Who left for the transfer portal at retention (not in the original). Shown once, when the recruiting
/// screen opens after retention, even if the app was closed in between (the flag is saved).
Future<void> showTransferSummary(BuildContext context) async {
  final app = context.app;
  final league = app.league!;
  if (!league.transferSummaryPending) return;
  final style = context.style;
  final leavers = [for (final id in league.userTransfersOut) ?league.playerById(id)];
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: style.frontColor,
      title: Text(leavers.isEmpty ? 'Everyone Stayed' : 'Transfer Portal', style: style.bold(size: 20)),
      content: leavers.isEmpty
          ? Text(
              'Nobody from your team entered the transfer portal.',
              style: style.plain(color: style.textColor, size: 16),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${leavers.length} player${leavers.length == 1 ? '' : 's'} entered the transfer portal:',
                  style: style.plain(color: style.textColor, size: 15),
                ),
                const SizedBox(height: 8),
                for (final p in leavers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• ${p.position} ${p.name} · ${p.grade} · ${p.overall} OVR',
                      style: style.bold(size: 15),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Follow them (or recruit them back) under Transferred Out on the Commits tab.',
                  style: style.plain(size: 13),
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Continue', style: style.bold()),
        ),
      ],
    ),
  );
  // cleared once seen, so a dialog cut off by the app closing shows again
  league.transferSummaryPending = false;
  app.leagueChanged();
}

/// Retention (after the draft, not in the original): the user's players asking for NIL money. Pay keeps
/// him (the raise comes out of the NIL fund now); unpaid, he may enter the transfer portal.
class RetentionScreen extends StatefulWidget {
  const RetentionScreen({super.key});

  @override
  State<RetentionScreen> createState() => _RetentionScreenState();
}

class _RetentionScreenState extends State<RetentionScreen> {
  Future<void> _continue() async {
    final app = context.app;
    final league = app.league!;
    final nav = Navigator.of(context);
    await nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LoadingSimScreen(
          title: 'Opening the Transfer Portal...',
          work: () async {
            league.startRecruiting();
            await app.save();
          },
        ),
      ),
    );
    if (!mounted) return;
    app.leagueChanged(save: false);
    // the recruiting screen opens with who left (league.transferSummaryPending)
    nav.pushReplacement(MaterialPageRoute(builder: (_) => const RecruitingScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final league = app.league!;
    final me = league.userSchool;
    final asks = league.nilAsks;
    return TutorialOverlay(
      show: !app.tutorialSeen('retention'),
      title: 'Keep your players',
      body:
          'These players might enter the transfer portal: for more NIL money, because they never got any, or '
          'for playing time. Paying from your NIL fund cuts their risk a lot. Players who leave show up in '
          'recruiting as transfers (TR), where any school, you included, can recruit them.',
      onOk: () => app.markTutorialSeen('retention'),
      child: PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: style.backColor,
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            backgroundColor: style.backColor,
            centerTitle: true,
            title: Text('Player Retention', style: style.plain(color: style.textColor, size: 22)),
          ),
          body: Column(
            children: [
              _header(context, [
                ('NIL Fund', nilMoney(league.nilFund[me.id] ?? 0)),
                ('Asking', '${asks.length}'),
                ('Paid', '${asks.where((a) => a.paid == true).length}'),
              ]),
              Expanded(
                child: asks.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            'Nobody is thinking about transferring this year.',
                            textAlign: TextAlign.center,
                            style: style.plain(color: style.greyText, size: 18),
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 96),
                        children: [
                          style.section(
                            children: [
                              for (final a in asks)
                                if (league.playerById(a.player) case final p?) _askRow(context, league, a, p),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: _fab(context, 'Continue', _continue),
        ),
      ),
    );
  }

  Widget _askRow(BuildContext context, League league, NilAsk a, Player p) {
    final style = context.style;
    final paid = a.paid == true;
    final canPay = paid || a.raise <= (league.nilFund[league.userSchoolId] ?? 0);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: PlayerAvatar(appearance: p.appearance, jersey: p.jersey, school: league.userSchool),
      title: Text(p.name, style: style.bold(size: 17)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_line(p), style: style.plain(size: 13)),
          Text(
            'Asks ${nilMoney(a.ask)} (has ${a.current > 0 ? nilMoney(a.current) : 'no NIL'})',
            style: style.plain(color: style.textColor, size: 14),
          ),
          Text(
            '${switch (a.reason) {
              'minutes' => 'Wants playing time',
              'noNil' => 'Never got NIL',
              _ => 'Wants more NIL',
            }} · Transfer risk ${paid ? a.paidRisk : a.risk}%',
            style: style.bold(
              size: 13,
              color: (paid ? a.paidRisk : a.risk) >= 50
                  ? Colors.red
                  : ((paid ? a.paidRisk : a.risk) >= 25 ? Colors.orange : Colors.green),
            ),
          ),
        ],
      ),
      isThreeLine: true,
      trailing: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: paid ? style.greyText : schoolColorSensitive(league.userSchool, dark: style.dark),
          foregroundColor: Colors.white,
        ),
        onPressed: canPay
            ? () {
                setState(() => league.setUserRetention(a, !paid));
                context.app.save();
              }
            : null,
        child: Text(paid ? 'Undo' : 'Pay ${nilMoney(a.raise)}'),
      ),
      onTap: () => openPlayer(context, p),
    );
  }
}
