// ignore_for_file: avoid_print
import 'dart:io';

import 'package:campus_dynasty/data/game_data.dart';
import 'package:campus_dynasty/league/league.dart';
import 'package:campus_dynasty/league/realignment.dart';
import 'package:campus_dynasty/league/save_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Read-only conference realignment report on an exported save (scripts/realignment_report.py runs it):
/// every move so far, what's pending, when the next wave can come, and where the user's school stands
/// against the rules in league/realignment.dart. Report lines start with '│ ' so the script can drop
/// Flutter's own output.
void main() {
  const directory = String.fromEnvironment('SAVE_BACKUP');
  const slot = int.fromEnvironment('SAVE_SLOT', defaultValue: 2);
  test('realignment report', () async {
    final data = await GameData.load((n) => File('assets/data/$n.json').readAsString());
    final l = await SaveStore(() async => Directory(directory)).load(data, slot);
    void out([String line = '']) => print('│ $line');
    int year(int season) => season + 2018;
    final me = l.userSchool;
    final confByName = {for (final c in l.conferences) c.name: c};

    out('${me.school} · ${me.conference} · season ${l.userSeason} (${l.seasonYear}) · ${l.currentWeekName}');
    out();

    out('MOVES SO FAR');
    final waves = <int, List<Realignment>>{};
    for (final r in l.realignments) {
      waves.putIfAbsent(r.announced, () => []).add(r);
    }
    if (waves.isEmpty) out('  none yet');
    for (final announced in waves.keys.toList()..sort()) {
      final moves = waves[announced]!;
      final effective = moves.first.effective;
      out(
        '  announced ${year(announced)}, effective ${year(effective)}${moves.every((r) => r.done) ? '' : ' (PENDING)'}',
      );
      for (final r in moves) {
        final s = l.schoolById[r.school]!;
        final up = (confByName[r.to]?.prestige ?? 0) > (confByName[r.from]?.prestige ?? 0);
        out('    ${up ? '↑' : '↓'} ${s.school}${s.id == l.userSchoolId ? ' (you)' : ''}: ${r.from} → ${r.to}');
      }
    }
    out();

    out('NEXT WAVE');
    final pending = l.realignments.where((r) => !r.done).toList();
    final last = l.lastRealignmentWave;
    if (pending.isNotEmpty) {
      out('  a wave is pending (effective ${year(pending.first.effective)}); no new one until it is done');
    } else {
      final earliest = [
        ConferenceRealignment.minSeasons,
        if (last > 0) last + ConferenceRealignment.cooldown,
        l.userSeason,
      ].reduce((a, b) => a > b ? a : b);
      out(
        '  earliest announcement: end of ${year(earliest)} '
        '(${(ConferenceRealignment.waveChance * 100).round()}% chance), effective ${year(earliest + 2)}',
      );
    }
    final candidates = l.realignmentCandidates();
    out(
      '  would move if a wave were rolled now: '
      '${candidates.isEmpty ? 'nobody' : candidates.map((p) => '${p.$1.school} ↔ ${p.$2.school}').join(', ')}',
    );
    out();

    out('YOUR STANDING (${me.school}, prestige ${me.prestige})');
    final invitation = l.conferenceInvitation;
    if (invitation != null) {
      out('  INVITED (answer on the Conference Invitation page):');
      for (final o in invitation.offers) {
        out(
          '    ${o.conference} (${confByName[o.conference]?.prestige}), ${l.schoolById[o.outgoing]!.school} would swap out',
        );
      }
    }
    final mine = l.pendingMove(me.id);
    if (mine != null) out('  moving: ${mine.from} → ${mine.to} in ${year(mine.effective)}');
    const window = ConferenceRealignment.window;
    final rows = l.schoolHistory.where((h) => h.school == me.id && h.season > l.userSeason - window - 1).toList()
      ..sort((a, b) => b.season.compareTo(a.season));
    final judged = rows.take(window).toList();
    final topRank = (l.schools.length * 0.15).ceil();
    for (final h in judged) {
      out(
        '  ${year(h.season)}: ${h.wins}-${h.losses}, national rank ${h.nationalRank}, '
        '${h.round > 0 ? 'tournament round ${h.round}' : 'no tournament'}, prestige ${h.prestigeAfter}',
      );
    }
    if (judged.length == window) {
      final bids = judged.where((h) => h.round > 0).length;
      final avg = judged.fold<int>(0, (a, h) => a + h.nationalRank) / window;
      out('  ${bids >= 2 ? '✓' : '✗'} tournament bids in the last $window seasons: $bids (need 2)');
      out('  ${avg <= topRank ? '✓' : '✗'} average national rank ${avg.toStringAsFixed(1)} (need top $topRank)');
    } else {
      out('  fewer than $window finished seasons on record');
    }
    final home = confByName[me.conference];
    if (home != null) {
      final ups = l.conferences.where((c) => c.prestige >= home.prestige + 5).toList()
        ..sort((a, b) => b.prestige.compareTo(a.prestige));
      if (ups.isEmpty) {
        out('  ✓ no conference is 5+ prestige above the ${home.name} (${home.prestige}): nowhere higher to go');
      } else {
        for (final c in ups) {
          final ok = me.prestige >= c.prestige;
          out(
            '  ${ok ? '✓' : '✗'} ${c.name} (${c.prestige}): ${ok ? 'prestige high enough' : 'need prestige ${c.prestige}'}',
          );
        }
      }
    }
    out('  you are never pushed out; when a wave picks you, you choose from every conference that would take you');
    out();

    out('RIVALS');
    out('  arch rival: ${l.schoolById[me.conferenceRival]?.school ?? 'none'}');
    out('  national rival: ${l.schoolById[me.nationalRival]?.school ?? 'none'}');
    out();

    out('CONFERENCES (prestige)');
    for (final c in l.conferences.toList()..sort((a, b) => b.prestige.compareTo(a.prestige))) {
      final members = l.schools.where((s) => s.conference == c.name).length;
      out(
        '  ${c.prestige.toString().padLeft(3)}  ${c.name}${c.name == me.conference ? '  ← you' : ''} ($members schools)',
      );
    }
    out();

    out('${me.conference.toUpperCase()} MEMBERS (prestige)');
    for (final s
        in l.schools.where((s) => s.conference == me.conference).toList()
          ..sort((a, b) => b.prestige.compareTo(a.prestige))) {
      out('  ${s.prestige.toString().padLeft(3)}  ${s.school}${s.id == me.id ? '  ← you' : ''}');
    }
  }, skip: directory.isEmpty ? 'Run scripts/realignment_report.py (or pass --dart-define=SAVE_BACKUP=<Documents dir>)' : false);
}
