import 'package:material_ui/material_ui.dart';

import '../../league/realignment.dart';
import '../app_state.dart';
import '../style.dart';

/// Conference Invitation (not in the original): a realignment wave reached the user's school. Laid out
/// like Available Jobs: a header strip, one row per conference that wants the school (prestige in a ring of
/// the school's colour), tap a row to accept it in a dialog; the button below stays put.
class ConferenceInvitationScreen extends StatefulWidget {
  const ConferenceInvitationScreen({super.key});

  @override
  State<ConferenceInvitationScreen> createState() => _ConferenceInvitationScreenState();
}

class _ConferenceInvitationScreenState extends State<ConferenceInvitationScreen> {
  void _answer(InvitationOffer? offer) {
    final app = context.app;
    final league = app.league!;
    if (offer == null) {
      league.declineInvitation();
    } else {
      league.acceptInvitation(offer);
    }
    app.leagueChanged();
    Navigator.of(context).pop();
  }

  /// The offer in full (members, who swaps out, rivals), then Accept / Decline as in the carousel.
  Future<void> _open(InvitationOffer offer) async {
    final style = context.style;
    final league = context.app.league!;
    final me = league.userSchool;
    final conf = league.conferences.firstWhere((c) => c.name == offer.conference);
    final outgoing = league.schoolById[offer.outgoing]!;
    final members = league.schools.where((s) => s.conference == conf.name && s.id != outgoing.id).toList()
      ..sort((a, b) => b.prestige.compareTo(a.prestige));
    final newArch = league.schoolById[outgoing.conferenceRival];
    final oldArch = league.schoolById[me.conferenceRival];
    // announced for the invitation's season: one lame-duck season, then the move
    final joins = league.conferenceInvitation!.season + 2 + (league.seasonYear - league.userSeason);
    final accept = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        title: Text('Join the ${conf.name}?', style: style.bold(size: 20)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You play ${joins - 1} in the ${me.conference} and join the ${conf.name} in $joins. '
                '${outgoing.school} takes your place in the ${me.conference}.',
                style: style.plain(color: style.textColor, size: 16),
              ),
              if (newArch != null && newArch.id != me.id) ...[
                const SizedBox(height: 10),
                Text(
                  'New arch rival: ${newArch.school}.'
                  '${oldArch != null && oldArch.id != me.id ? ' ${oldArch.school} becomes your national rival.' : ''}',
                  style: style.plain(color: style.textColor, size: 16),
                ),
              ],
              const SizedBox(height: 10),
              Text('Members', style: style.bold(size: 16)),
              const SizedBox(height: 4),
              for (final s in members)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SchoolAvatar(s, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(s.school, style: style.plain(color: style.textColor, size: 15)),
                      ),
                      Text('${s.prestige}', style: style.plain(size: 15)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Decline', style: style.plain()),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Accept', style: style.bold()),
          ),
        ],
      ),
    );
    if (accept == true && mounted) _answer(offer);
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final league = context.app.league!;
    final inv = league.conferenceInvitation;
    if (inv == null) return const SizedBox.shrink();
    final me = league.userSchool;
    final home = league.conferences.where((c) => c.name == me.conference).firstOrNull;
    final original = style.mode == UiMode.original;
    final ring = schoolColorSensitive(me, dark: style.dark);

    Widget offer(InvitationOffer o) {
      final conf = league.conferences.firstWhere((c) => c.name == o.conference);
      final size = league.schools.where((s) => s.conference == conf.name).length;
      final diff = home == null ? 0 : conf.prestige - home.prestige;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: SchoolAvatar(league.schoolById[o.outgoing]!, size: 44),
        title: Text(conf.name, style: style.bold(size: 18)),
        subtitle: Text(
          '$size schools${diff > 0 ? ' · +$diff prestige' : ''} · ${league.schoolById[o.outgoing]!.school} swaps out',
          style: style.plain(size: 15),
        ),
        trailing: SizedBox(
          width: 46,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: conf.prestige / 100,
                strokeWidth: 2.5,
                color: ring,
                backgroundColor: Colors.transparent,
              ),
              Text('${conf.prestige}', style: style.bold(size: 16)),
            ],
          ),
        ),
        onTap: () => _open(o),
      );
    }

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          backgroundColor: style.backColor,
          centerTitle: true,
          title: Text('Conference Invitation', style: style.plain(color: style.textColor, size: 22)),
        ),
        body: Column(
          children: [
            Container(
              color: style.frontColor,
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  for (final (label, value) in [
                    ('Conference', me.conference),
                    ('Prestige', '${home?.prestige ?? '-'}'),
                    ('Offers', '${inv.offers.length}'),
                  ])
                    Expanded(
                      child: Column(
                        children: [
                          Text(label, style: style.plain(color: style.greyText, size: 15)),
                          Text(value, style: style.bold(size: 19), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 96),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      '${me.school}\'s run has been noticed. Tap a conference to see the offer.',
                      style: style.plain(color: style.greyText, size: 15),
                    ),
                  ),
                  style.section(children: [for (final o in inv.offers) offer(o)]),
                ],
              ),
            ),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: null,
          backgroundColor: original ? OriginalStyle.cdSecondary : null,
          foregroundColor: original ? Colors.white : null,
          onPressed: () => _answer(null),
          icon: const Icon(Icons.arrow_forward),
          label: Text(
            'Stay in the ${me.conference}',
            style: style.bold(size: 18, color: original ? Colors.white : null),
          ),
        ),
      ),
    );
  }
}
