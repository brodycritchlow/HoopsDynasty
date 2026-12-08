import '../model/school.dart';
import '../util/app_log.dart';
import 'history.dart';
import '../create/rivals.dart';
import 'league.dart';
import 'rivalry_heat.dart';

/// A conference move (not in the original). Announced at the end of season [announced]; the school
/// plays one more (lame-duck) season in [from] and joins [to] for season [effective].
class Realignment {
  Realignment({
    required this.school,
    required this.from,
    required this.to,
    required this.announced,
    required this.effective,
    this.done = false,
  });
  final int school, announced, effective;
  String from, to;

  /// Applied: the school is in [to] now.
  bool done;

  Map<String, dynamic> toJson() => {
    'school': school,
    'from': from,
    'to': to,
    'announced': announced,
    'effective': effective,
    if (done) 'done': true,
  };
  factory Realignment.fromJson(Map<String, dynamic> j) => Realignment(
    school: j['school'] as int,
    from: j['from'] as String,
    to: j['to'] as String,
    announced: j['announced'] as int,
    effective: j['effective'] as int,
    done: (j['done'] as bool?) ?? false,
  );
}

/// One conference that wants the user's school: [conference] and the member that would leave for the
/// user's old conference in its place.
class InvitationOffer {
  InvitationOffer({required this.conference, required this.outgoing});
  final String conference;
  final int outgoing;

  Map<String, dynamic> toJson() => {'conference': conference, 'outgoing': outgoing};
  factory InvitationOffer.fromJson(Map<String, dynamic> j) =>
      InvitationOffer(conference: j['conference'] as String, outgoing: j['outgoing'] as int);
}

/// A wave reached the user's school (not in the original): instead of being moved, the user picks one of
/// the [offers] or stays (the Conference Invitation screen, before the season review).
class ConferenceInvitation {
  ConferenceInvitation({required this.season, required this.offers});
  final int season;
  final List<InvitationOffer> offers;

  Map<String, dynamic> toJson() => {
    'season': season,
    'offers': [for (final o in offers) o.toJson()],
  };
  factory ConferenceInvitation.fromJson(Map<String, dynamic> j) => ConferenceInvitation(
    season: j['season'] as int,
    offers: [for (final o in j['offers'] as List) InvitationOffer.fromJson(o as Map<String, dynamic>)],
  );
}

/// Conference realignment. Moves are swaps so every conference keeps its size (and the 16-school
/// schedule): a program that has been winning moves up to a stronger conference, and that
/// conference's weakest, struggling member takes its place. Real moves are rare and announced well
/// ahead, so:
///  * a wave is considered at the end of a season, at most once every [cooldown] seasons, never in
///    the first [minSeasons] seasons, and only goes ahead with chance [waveChance];
///  * a wave moves at most [maxSwaps] pairs, each conference in at most one of them;
///  * the move takes effect a season later (the schools play a lame-duck season first).
/// Expect a move every 6-10 seasons. Conference prestige and its prestige bounds stay with the
/// conference, so the riser can grow past its old ceiling and the outgoing school is capped by its
/// new one. The user's school is never pushed out; when a wave would move it up, the user gets an
/// invitation from every conference that would take it and chooses (or stays).
extension ConferenceRealignment on League {
  static const minSeasons = 4;
  static const cooldown = 5;
  static const waveChance = 0.5;
  static const maxSwaps = 2;

  /// Seasons of results a school is judged on.
  static const window = 3;

  /// [school]'s conference in [season] (moves applied after that season are undone).
  String conferenceIn(int school, int season) {
    var conf = schoolById[school]!.conference;
    final applied = realignments.where((r) => r.school == school && r.done).toList()
      ..sort((a, b) => b.effective.compareTo(a.effective));
    for (final r in applied) {
      if (r.effective > season) conf = r.from;
    }
    return conf;
  }

  /// The announced move [school] has not made yet.
  Realignment? pendingMove(int school) => realignments.where((r) => r.school == school && !r.done).firstOrNull;

  /// End of season (offseasonRecords, after the history rows): announced moves due next season are
  /// made, then a new wave may be announced.
  void offseasonRealignment() {
    // an invitation left unanswered (only outside the app, which asks before the season review) lapses
    final stale = conferenceInvitation;
    if (stale != null && stale.season < userSeason) declineInvitation();
    _applyDueMoves();
    _maybeAnnounce();
  }

  void _applyDueMoves() {
    final due = realignments.where((r) => !r.done && r.effective <= userSeason + 1).toList();
    // swaps were announced in pairs: same season, opposite directions
    final handled = <Realignment>{};
    for (final a in due) {
      if (handled.contains(a)) continue;
      final b = due.where((r) => r != a && !handled.contains(r) && r.from == a.to && r.to == a.from).firstOrNull;
      handled.add(a);
      if (b != null) handled.add(b);
      final sa = schoolById[a.school]!;
      final sb = b == null ? null : schoolById[b.school]!;
      sa.conference = a.to;
      a.done = true;
      if (sb != null) {
        sb.conference = b!.to;
        b.done = true;
        final ra = schoolById[sa.conferenceRival], rb = schoolById[sb.conferenceRival];
        _swapConferenceRivals(sa, sb);
        // regional rivalries survive the move: the old arch rivals become national rivals (rivalry week)
        for (final (s, old) in [(sa, ra), (sb, rb)]) {
          if (old == null || old == s || old.conference == s.conference) continue;
          NationalRivals.set(schoolById, s, old);
          addHeat(s.id, old.id, RivalryHeat.splitRivals); // after: a national rival's heat is news only red hot
          _story(
            s,
            s.id == userSchoolId || old.id == userSchoolId
                ? 'You and ${(s.id == userSchoolId ? old : s).school} will keep your rivalry alive as national rivals.'
                : '${s.school} and ${old.school} will keep their rivalry alive as national rivals.',
          );
        }
      }
      _story(sa, '${_name(sa)} joined the ${a.to}.');
      if (sb != null) _story(sb, '${_name(sb)} joined the ${b!.to}.');
    }
  }

  /// [a] and [b] traded conferences: each takes over the other's conference arch rival.
  void _swapConferenceRivals(School a, School b) {
    final ra = schoolById[a.conferenceRival];
    final rb = schoolById[b.conferenceRival];
    if (ra == null || rb == null || ra == a || rb == b) return;
    a.conferenceRival = rb.id;
    rb.conferenceRival = a.id;
    b.conferenceRival = ra.id;
    ra.conferenceRival = b.id;
  }

  /// The season of the last wave: moves announced, or an invitation the user answered.
  int get lastRealignmentWave =>
      realignments.fold<int>(realignmentWaveSeason, (m, r) => r.announced > m ? r.announced : m);

  void _maybeAnnounce() {
    if (conferences.length < 2 || userSeason < minSeasons) return;
    if (realignments.any((r) => !r.done) || conferenceInvitation != null) return;
    final last = lastRealignmentWave;
    if (last > 0 && userSeason - last < cooldown) return;
    final swaps = realignmentCandidates();
    if (swaps.isEmpty || rng.nextDouble() >= waveChance) return;
    realignmentWaveSeason = userSeason;
    final others = [
      for (final p in swaps)
        if (p.$1.id != userSchoolId) p,
    ];
    if (others.isNotEmpty) announceRealignment(others);
    if (others.length < swaps.length) {
      _invite(
        taken: {
          for (final (a, b) in others) ...[a.conference, b.conference],
        },
      );
    }
  }

  /// The user's school is wanted: an offer from every stronger conference that would take it (not one
  /// already in this wave's moves), the strongest first.
  void _invite({required Set<String> taken}) {
    final me = userSchool;
    final home = conferences.where((c) => c.name == me.conference).firstOrNull;
    if (home == null) return;
    final offers = <InvitationOffer>[];
    for (final c in _targetsFor(me, home)) {
      if (taken.contains(c.name)) continue;
      final out = _outgoingMember(me, c.name, home.name, _recentHistory());
      if (out != null) offers.add(InvitationOffer(conference: c.name, outgoing: out.id));
    }
    if (offers.isEmpty) return;
    conferenceInvitation = ConferenceInvitation(season: userSeason, offers: offers);
    news.add(
      NewsStory(
        season: userSeason,
        week: userWeek,
        story:
            '${offers.length == 1 ? 'The ${offers.single.conference} has' : '${offers.length} conferences have'} '
            'invited ${me.school} to join.',
        link: me.id,
        linktype: 'School',
      ),
    );
    notifications.add(news.length - 1);
    appLog.game('Conference invitation: ${offers.map((o) => o.conference).join(', ')}');
  }

  /// Invites the user's school now, whatever the wave timing and chance (a commissioner's override):
  /// judged on the seasons through [season] (default: the last finished one) and treated as announced
  /// then. Returns the invitation, or null when no stronger conference has a member to swap out.
  ConferenceInvitation? forceInvitation({int? season}) {
    final saved = userSeason;
    userSeason = season ?? (userWeek > nationalChampionshipWeek ? userSeason : userSeason - 1);
    try {
      conferenceInvitation = null;
      _invite(taken: const {});
      if (conferenceInvitation != null) realignmentWaveSeason = userSeason;
      return conferenceInvitation;
    } finally {
      userSeason = saved;
    }
  }

  /// The user takes [offer]: the swap is announced like any other (effective after a lame-duck season).
  void acceptInvitation(InvitationOffer offer) {
    final inv = conferenceInvitation!;
    conferenceInvitation = null;
    appLog.game('Accepted the ${offer.conference} invitation');
    final saved = userSeason;
    userSeason = inv.season;
    announceRealignment([(userSchool, schoolById[offer.outgoing]!)]);
    userSeason = saved;
  }

  /// The user stays: the invitation counts as this wave (no new one for [cooldown] seasons).
  void declineInvitation() {
    final inv = conferenceInvitation!;
    conferenceInvitation = null;
    final me = userSchool;
    appLog.game('Declined conference invitations, staying in the ${me.conference}');
    news.add(
      NewsStory(
        season: inv.season,
        week: userWeek,
        story:
            '${me.school} turned down ${inv.offers.map((o) => 'the ${o.conference}').join(' and ')} to stay in the ${me.conference}.',
        link: me.id,
        linktype: 'School',
      ),
    );
  }

  /// Announces [swaps] (riser, outgoing school): they trade conferences after next season.
  void announceRealignment(List<(School, School)> swaps) {
    for (final (riser, faller) in swaps) {
      final up = riser.conference, down = faller.conference;
      realignments
        ..add(Realignment(school: riser.id, from: up, to: down, announced: userSeason, effective: userSeason + 2))
        ..add(Realignment(school: faller.id, from: down, to: up, announced: userSeason, effective: userSeason + 2));
      final year = seasonYear + 2;
      _story(riser, '${_name(riser)} will leave the $up for the $down in $year.');
      _story(faller, '${_name(faller)} will leave the $down for the $up in $year.');
    }
  }

  /// Each school's rows in the last [window] seasons.
  Map<int, List<SchoolSeason>> _recentHistory() {
    final recent = <int, List<SchoolSeason>>{};
    for (final h in schoolHistory) {
      if (h.season > userSeason - window && h.season <= userSeason) recent.putIfAbsent(h.school, () => []).add(h);
    }
    return recent;
  }

  static double _avg(List<SchoolSeason> rows, int Function(SchoolSeason) f) =>
      rows.fold<int>(0, (a, h) => a + f(h)) / rows.length;

  /// The conferences that would take [riser]: a step (5+ prestige) above [home], and the school is at
  /// their level. Strongest first.
  List<Conference> _targetsFor(School riser, Conference home) =>
      conferences.where((c) => c.prestige >= home.prestige + 5 && riser.prestige >= c.prestige).toList()
        ..sort((a, b) => b.prestige.compareTo(a.prestige));

  /// The member of [target] that would leave for [home] to make room for [riser]: bottom quarter of the
  /// standings, no tournament bid over the window, lower prestige; the weakest such school.
  School? _outgoingMember(School riser, String target, String home, Map<int, List<SchoolSeason>> recent) {
    final size = schools.where((s) => s.conference == target).length;
    final fallers = schools.where((s) {
      if (s.conference != target || s.id == userSchoolId || pendingMove(s.id) != null) return false;
      final rows = recent[s.id];
      if (rows == null || rows.length < window || rows.any((h) => h.round > 0)) return false;
      if (_avg(rows, (h) => h.conferenceRank) < size * 0.75) return false;
      if (s.prestige >= riser.prestige) return false;
      // national rivals never end up in the same conference
      if (_rivalIn(riser, target) || _rivalIn(s, home)) return false;
      return true;
    }).toList()..sort((a, b) => a.prestige.compareTo(b.prestige));
    return fallers.firstOrNull;
  }

  /// The swaps a wave would make now: (riser, outgoing member of the riser's new conference).
  List<(School, School)> realignmentCandidates() {
    final confByName = {for (final c in conferences) c.name: c};
    final recent = _recentHistory();
    final topRank = (schools.length * 0.15).ceil();

    // risers: 2+ tournament bids and a top-15% average national rank over the window
    final risers = <School>[];
    for (final s in schools) {
      final rows = recent[s.id];
      if (rows == null || rows.length < window || pendingMove(s.id) != null) continue;
      if (rows.where((h) => h.round > 0).length < 2) continue;
      if (_avg(rows, (h) => h.nationalRank) > topRank) continue;
      risers.add(s);
    }
    risers.sort(
      (a, b) => _avg(recent[a.id]!, (h) => h.nationalRank).compareTo(_avg(recent[b.id]!, (h) => h.nationalRank)),
    );

    final used = <String>{};
    final swaps = <(School, School)>[];
    for (final riser in risers) {
      if (swaps.length >= maxSwaps) break;
      final home = confByName[riser.conference];
      if (home == null || used.contains(home.name)) continue;
      for (final target in _targetsFor(riser, home)) {
        if (used.contains(target.name)) continue;
        final out = _outgoingMember(riser, target.name, home.name, recent);
        if (out == null) continue;
        swaps.add((riser, out));
        used
          ..add(home.name)
          ..add(target.name);
        break;
      }
    }
    return swaps;
  }

  bool _rivalIn(School s, String conference) => schoolById[s.nationalRival]?.conference == conference;

  String _name(School s) => s.id == userSchoolId ? 'You' : s.school;

  void _story(School s, String text) {
    news.add(NewsStory(season: userSeason, week: userWeek, story: text, link: s.id, linktype: 'School'));
    notifications.add(news.length - 1);
  }
}
