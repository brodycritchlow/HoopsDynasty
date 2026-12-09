import '../create/program_type.dart';
import '../create/schedule_create.dart';
import '../model/school.dart';
import 'league.dart';
import 'nit.dart';

/// A mid-season tournament (not in the original): an 8-school bracket on neutral courts in weeks 5-7,
/// like the real November events. Winners play winners and losers play losers, so every school plays
/// three games and finishes 1st-8th. [field] is seeded, best first. [tier] 1 (elite) to 4 (showcase)
/// says who gets invited.
class MidseasonEvent {
  MidseasonEvent({required this.name, required this.tier, required this.field});
  final String name;
  final int tier;
  final List<int> field;

  Map<String, dynamic> toJson() => {'name': name, 'tier': tier, 'field': field};
  factory MidseasonEvent.fromJson(Map<String, dynamic> j) =>
      MidseasonEvent(name: j['name'] as String, tier: j['tier'] as int, field: (j['field'] as List).cast<int>());
}

/// An event the user's school can join: [partner] (a member of similar prestige) takes the user's place
/// in the event it was planned for. The user's own planned event has no partner.
typedef EventInvitation = ({MidseasonEvent event, int? partner});

extension MidseasonEvents on League {
  /// The week of round 1 (rounds in weeks 5, 6 and 7, Feast Week-ish).
  static const firstWeek = 5;
  static const rounds = 3;
  static const size = 8;

  /// Share of schools in an event (most real Division I teams play in one).
  static const share = 0.8;

  /// The tiers' share of the events, best first: a few elite fields, then major, mid-major, showcase.
  static const tierShares = [0.12, 0.25, 0.33, 0.30];
  static const tierLabels = ['Elite', 'Major', 'Mid-Major', 'Showcase'];

  /// The events by rank (the best event keeps the first name every year). Invented, in the style of the
  /// game's own tournament names.
  static const names = [
    'Paradise Isle Invitational',
    'Harvest Moon Classic',
    'Coral Reef Showdown',
    'Golden Gobbler Championship',
    'Tradewinds Classic',
    'Bluegrass Feast Showcase',
    'Lighthouse Invitational',
    'Redwood Hoops Classic',
    'Sunset Coast Shootout',
    'Big Sky Holiday Classic',
    'Riverboat Invitational',
    'Cranberry Classic',
    'Pinewood Tip-Off',
    'Desert Mirage Classic',
    'Lakeshore Shootout',
    'Bayou Bash',
    'Gaslight Classic',
    'Northern Lights Invitational',
    'Canyon Country Classic',
    'Magnolia Tip-Off',
    'Prairie Fire Classic',
    'Seaside Showcase',
    'Old Mill Invitational',
    'Cornucopia Classic',
    'Timberline Tip-Off',
    'Lone Star Holiday Hoops',
    'Boardwalk Classic',
    'Maple Leaf Invitational',
    'Sandhills Shootout',
    'Steel Valley Classic',
    'Orchard Invitational',
    'Blue Ridge Tip-Off',
    'Harbor Lights Classic',
    'Wildflower Invitational',
    'Iron Range Shootout',
    'Cactus Classic',
    'Pumpkin Patch Invitational',
    'Delta Tip-Off',
    'Copper Kettle Classic',
    'Evergreen Showcase',
    'Gulf Breeze Invitational',
    'High Plains Classic',
    'Cobblestone Tip-Off',
    'Fall Classic of the Rockies',
    'Lantern Bay Invitational',
    'Riverside Showcase',
    'Frontier Classic',
    'Stone Bridge Tip-Off',
    'Twin Rivers Invitational',
    'Bonfire Classic',
  ];

  static String _name(int i) => i < names.length ? names[i] : 'Holiday Classic ${i - names.length + 2}';

  /// The events' fields as schools, seeded (for the schedule).
  List<List<School>> get eventFields => [
    for (final e in events) [for (final id in e.field) schoolById[id]!],
  ];

  bool isEventWeek(int week) => week >= firstWeek && week < firstWeek + rounds;

  MidseasonEvent? eventOf(int school) => events.where((e) => e.field.contains(school)).firstOrNull;

  /// A neutral site's key: the week and both schools, in either order.
  static int siteKey(int week, int a, int b) => (week * 10000 + (a < b ? a : b)) * 10000 + (a < b ? b : a);

  /// Keeps the neutral sites [factory] made for this season's schedule.
  void keepNeutralSites(ScheduleFactory factory) {
    neutralSiteKeys = {for (final (i, h, a) in factory.neutralSites) siteKey(i + 1, h, a)};
  }

  /// The schools' program types (non-conference schedule targets) by today's conference prestige.
  ProgramTypes get programTypes =>
      ProgramTypes(schools, conferencePrestige: {for (final c in conferences) c.name: c.prestige});

  /// Played on a neutral court: postseason games, mid-season event games and showcases.
  bool isNeutralSite(int week, int home, int away) {
    // the postseason is on neutral floors, except the NIT's early rounds at the better seed's gym
    if (week > regularSeasonFinaleWeek) return !isNitHomeGame(week, home, away);
    if (neutralSiteKeys.contains(siteKey(week, home, away))) return true;
    if (!isEventWeek(week)) return false;
    final e = eventOf(home);
    return e != null && e.field.contains(away);
  }

  /// [events] are this season's: an older game is neutral only in the postseason.
  bool isNeutralGame(PlayedGame g) =>
      g.season == userSeason ? isNeutralSite(g.week, g.home.id, g.away.id) : g.week > regularSeasonFinaleWeek;

  // ------------------------------------------------------------------------------------------ fields

  /// Next season's events from the schools' prestige now: [share] of the schools (chosen at random),
  /// ordered by prestige with some noise, filled eight at a time with no two conference mates in an event;
  /// the best fields are the elite tier.
  List<MidseasonEvent> planEvents() {
    final count = (schools.length * share / size).floor();
    if (count < 1) return [];
    final pool = [...schools];
    rng.shuffleList(pool);
    final picked = pool.take(count * size).toList();
    final noisy = {for (final s in picked) s.id: s.prestige + rng.nextDouble() * 12 - 6};
    picked.sort((a, b) => noisy[b.id]!.compareTo(noisy[a.id]!));
    final fields = <List<School>>[];
    final remaining = [...picked];
    for (var i = 0; i < count; i++) {
      final field = <School>[];
      for (final s in [...remaining]) {
        if (field.length == size) break;
        if (field.any((f) => f.conference == s.conference)) continue;
        field.add(s);
        remaining.remove(s);
      }
      // the last fields may be short of distinct conferences: fill with whoever is left
      while (field.length < size && remaining.isNotEmpty) {
        field.add(remaining.removeAt(0));
      }
      fields.add(field);
    }
    _separateConferenceMates(fields);
    final out = <MidseasonEvent>[];
    for (var i = 0; i < fields.length; i++) {
      final field = fields[i]..sort((a, b) => b.prestige.compareTo(a.prestige));
      out.add(MidseasonEvent(name: _name(i), tier: _tierOf(i, count), field: [for (final s in field) s.id]));
    }
    return out;
  }

  /// Trades a school sharing a conference with a field mate for one of the nearest-ranked fields whose
  /// school fits (each ends up without a conference mate), until no trade helps.
  static void _separateConferenceMates(List<List<School>> fields) {
    bool fits(List<School> f, School s, School leaving) =>
        f.every((o) => identical(o, leaving) || o.conference != s.conference);
    for (var pass = 0; pass < 4; pass++) {
      var changed = false;
      for (var i = 0; i < fields.length; i++) {
        final f = fields[i];
        for (final x in [...f]) {
          if (!f.any((o) => !identical(o, x) && o.conference == x.conference)) continue;
          // nearest fields first, so prestige tiers stay intact
          final order = [
            for (var d = 1; d < fields.length; d++) ...[i - d, i + d],
          ].where((j) => j >= 0 && j < fields.length);
          swap:
          for (final j in order) {
            final g = fields[j];
            for (final y in g) {
              if (fits(f, y, x) && fits(g, x, y)) {
                f[f.indexOf(x)] = y;
                g[g.indexOf(y)] = x;
                changed = true;
                break swap;
              }
            }
          }
        }
      }
      if (!changed) return;
    }
  }

  static int _tierOf(int index, int count) {
    var edge = 0.0;
    for (var t = 0; t < tierShares.length; t++) {
      edge += tierShares[t];
      if (index < (edge * count).round()) return t + 1;
    }
    return tierShares.length;
  }

  /// The events the user's school can choose from in [planned]: its own, and up to three others a tier
  /// either side whose field it fits (a member of similar prestige swaps places, no conference mates).
  /// A school planned outside every event is invited to the ones its prestige fits best.
  List<EventInvitation> eventInvitations(List<MidseasonEvent> planned) {
    final me = userSchool;
    final mine = planned.where((e) => e.field.contains(me.id)).firstOrNull;
    final invitations = <EventInvitation>[if (mine != null) (event: mine, partner: null)];
    final myTier = mine?.tier ?? _fitTier(planned, me);
    double avg(MidseasonEvent e) => e.field.fold<int>(0, (a, id) => a + schoolById[id]!.prestige) / e.field.length;
    final others = planned.where((e) => e != mine && (e.tier - myTier).abs() <= 1).toList()
      ..sort((a, b) => (avg(a) - me.prestige).abs().compareTo((avg(b) - me.prestige).abs()));
    for (final e in others) {
      if (invitations.length >= 4) break;
      final partner = _swapPartner(e, mine);
      if (partner != null) invitations.add((event: e, partner: partner));
    }
    return invitations;
  }

  /// The tier whose fields' prestige is closest to the user's.
  int _fitTier(List<MidseasonEvent> planned, School me) {
    var best = tierShares.length;
    var gap = double.infinity;
    for (final e in planned) {
      final avg = e.field.fold<int>(0, (a, id) => a + schoolById[id]!.prestige) / e.field.length;
      if ((avg - me.prestige).abs() < gap) {
        gap = (avg - me.prestige).abs();
        best = e.tier;
      }
    }
    return best;
  }

  /// The member of [target] that would trade places with the user (closest in prestige), or null when a
  /// conference mate would end up in either field.
  int? _swapPartner(MidseasonEvent target, MidseasonEvent? mine) {
    final me = userSchool;
    final candidates = [for (final id in target.field) schoolById[id]!]
      ..sort((a, b) => (a.prestige - me.prestige).abs().compareTo((b.prestige - me.prestige).abs()));
    for (final p in candidates) {
      final targetOk = target.field.every((id) => id == p.id || schoolById[id]!.conference != me.conference);
      final mineOk =
          mine == null || mine.field.every((id) => id == me.id || schoolById[id]!.conference != p.conference);
      if (targetOk && mineOk) return p.id;
    }
    return null;
  }

  /// The user takes [inv]: the user and the partner trade places (seeds re-sorted). A user planned
  /// outside every event simply replaces the partner.
  void chooseEvent(List<MidseasonEvent> planned, EventInvitation inv) {
    final partner = inv.partner;
    if (partner == null) return;
    final me = userSchoolId;
    final mine = planned.where((e) => e.field.contains(me)).firstOrNull;
    void reseed(MidseasonEvent e) => e.field.sort((a, b) => schoolById[b]!.prestige.compareTo(schoolById[a]!.prestige));
    final target = inv.event;
    target.field[target.field.indexOf(partner)] = me;
    reseed(target);
    if (mine != null) {
      mine.field[mine.field.indexOf(me)] = partner;
      reseed(mine);
    }
  }

  // ----------------------------------------------------------------------------------------- bracket

  /// Round [round] (1-3) of [e]: four games, or null until the round before is played. Round 1: seeds
  /// 1v8, 4v5, 2v7, 3v6. Round 2: winners of games 1-2 and 3-4, losers likewise. Round 3: the final,
  /// third place, fifth place, seventh place. The better seed is listed as home (the court is neutral).
  List<Matchup>? eventRound(MidseasonEvent e, int round) {
    Matchup seeded(School a, School b) {
      final ia = e.field.indexOf(a.id), ib = e.field.indexOf(b.id);
      return ia <= ib ? (home: a, away: b) : (home: b, away: a);
    }

    if (round == 1) {
      final f = [for (final id in e.field) schoolById[id]!];
      return [seeded(f[0], f[7]), seeded(f[3], f[4]), seeded(f[1], f[6]), seeded(f[2], f[5])];
    }
    final prev = eventRound(e, round - 1);
    if (prev == null) return null;
    final week = firstWeek + round - 2;
    final winners = <School>[], losers = <School>[];
    for (final m in prev) {
      final g = playedGame(m.home.id, week);
      if (g == null) return null;
      winners.add(g.result.winner);
      losers.add(g.result.loser);
    }
    return round == 2
        ? [
            seeded(winners[0], winners[1]),
            seeded(winners[2], winners[3]),
            seeded(losers[0], losers[1]),
            seeded(losers[2], losers[3]),
          ]
        : [
            seeded(winners[0], winners[1]),
            seeded(losers[0], losers[1]),
            seeded(winners[2], winners[3]),
            seeded(losers[2], losers[3]),
          ];
  }

  /// What game [index] of [round] is called.
  static String gameLabel(int round, int index) => switch (round) {
    1 => 'Quarterfinal',
    2 => index < 2 ? 'Semifinal' : 'Consolation',
    _ => const ['Championship', 'Third Place', 'Fifth Place', 'Seventh Place'][index],
  };

  /// The label of [school]'s game in [week] of its event ('Paradise Isle Invitational · Semifinal').
  String? eventGameLabel(int school, int week) {
    final e = eventOf(school);
    if (e == null || !isEventWeek(week)) return null;
    final round = week - firstWeek + 1;
    final games = eventRound(e, round);
    if (games == null) return '${e.name} · ${round == 2 ? 'Round 2' : 'Final Round'}';
    final i = games.indexWhere((m) => m.home.id == school || m.away.id == school);
    return '${e.name} · ${gameLabel(round, i)}';
  }

  /// After round [week] of the events: the next round's games join the schedule; after the last, each
  /// event's places are settled (news for the elite and major winners and the user's event).
  void advanceEvents(int week) {
    if (!isEventWeek(week)) return;
    final round = week - firstWeek + 1;
    if (round < rounds) {
      for (final e in events) {
        final next = eventRound(e, round + 1);
        if (next == null) continue;
        final slot = schedule[week]; // schedule index = week number - 1, so this is next week
        slot.removeWhere((m) => e.field.contains(m.home.id) || e.field.contains(m.away.id));
        slot.addAll(next);
      }
      return;
    }
    for (final e in events) {
      final placing = eventPlacing(e);
      if (placing == null) continue;
      final champ = schoolById[placing.first]!;
      final mine = e.field.contains(userSchoolId);
      if (e.tier <= 2 || mine) {
        news.add(
          NewsStory(
            season: userSeason,
            week: week,
            story: '${champ.school} won the ${e.name}.',
            link: champ.id,
            linktype: 'School',
          ),
        );
      }
      if (mine) {
        final place = placing.indexOf(userSchoolId) + 1;
        news.add(
          NewsStory(
            season: userSeason,
            week: week,
            story: place == 1 ? 'You won the ${e.name}!' : 'You finished ${_ordinal(place)} at the ${e.name}.',
            link: userSchoolId,
            linktype: 'School',
          ),
        );
        notifications.add(news.length - 1);
      }
    }
  }

  /// [e]'s final order (school ids, champion first), or null before its last round is played.
  List<int>? eventPlacing(MidseasonEvent e) {
    final last = eventRound(e, rounds);
    if (last == null) return null;
    final week = firstWeek + rounds - 1;
    final out = <int>[];
    for (final m in last) {
      final g = playedGame(m.home.id, week);
      if (g == null) return null;
      out
        ..add(g.result.winner.id)
        ..add(g.result.loser.id);
    }
    return out;
  }

  static String _ordinal(int n) => switch (n) {
    1 => '1st',
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };
}
