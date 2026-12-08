import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../util/app_log.dart';

import '../data/game_data.dart';
import 'archive.dart';
import 'league.dart';
import 'save_codec.dart';

/// One row of the original `Saves` table (DBSaveHelper): what the Load Game list shows without
/// opening the save.
class SaveMeta {
  SaveMeta({
    required this.id,
    required this.dateCreated,
    required this.dateModified,
    required this.season,
    required this.week,
    required this.usercoach,
    required this.userschool,
    required this.ssnw,
    required this.ssnl,
    required this.progw,
    required this.progl,
    required this.coachw,
    required this.coachl,
    required this.userschoolname,
    required this.userschoolmascot,
    required this.color,
    required this.font,
  });

  factory SaveMeta.of(League l, {required int id, required DateTime created}) {
    final s = l.userSchool;
    return SaveMeta(
      id: id,
      dateCreated: created,
      dateModified: DateTime.now(),
      season: l.userSeason,
      week: l.userWeek,
      usercoach: l.userCoach.id,
      userschool: s.id,
      ssnw: s.ssnw,
      ssnl: s.ssnl,
      progw: s.progw,
      progl: s.progl,
      coachw: l.userCoach.wins,
      coachl: l.userCoach.losses,
      userschoolname: s.school,
      userschoolmascot: s.mascot,
      color: s.primaryColor,
      font: s.font,
    );
  }

  factory SaveMeta.fromJson(Map<String, dynamic> j) => SaveMeta(
    id: j['id'] as int,
    dateCreated: DateTime.fromMillisecondsSinceEpoch(j['dateCreated'] as int),
    dateModified: DateTime.fromMillisecondsSinceEpoch(j['dateModified'] as int),
    season: j['season'] as int,
    week: j['week'] as int,
    usercoach: j['usercoach'] as int,
    userschool: j['userschool'] as int,
    ssnw: j['ssnw'] as int,
    ssnl: j['ssnl'] as int,
    progw: j['progw'] as int,
    progl: j['progl'] as int,
    // saves written before coach records were stored fall back to the program record
    coachw: (j['coachw'] ?? j['progw']) as int,
    coachl: (j['coachl'] ?? j['progl']) as int,
    userschoolname: j['userschoolname'] as String,
    userschoolmascot: j['userschoolmascot'] as String,
    color: j['color'] as String,
    font: j['font'] as String,
  );

  final int id;
  final DateTime dateCreated, dateModified;
  final int season, week, usercoach, userschool, ssnw, ssnl, progw, progl;

  /// The user coach's career record (what the Load Game list shows).
  final int coachw, coachl;
  final String userschoolname, userschoolmascot, color, font;

  int get seasonYear => season + 2018;

  Map<String, dynamic> toJson() => {
    'id': id,
    'dateCreated': dateCreated.millisecondsSinceEpoch,
    'dateModified': dateModified.millisecondsSinceEpoch,
    'season': season,
    'week': week,
    'usercoach': usercoach,
    'userschool': userschool,
    'ssnw': ssnw,
    'ssnl': ssnl,
    'progw': progw,
    'progl': progl,
    'coachw': coachw,
    'coachl': coachl,
    'userschoolname': userschoolname,
    'userschoolmascot': userschoolmascot,
    'color': color,
    'font': font,
  };
}

/// Save slots on disk: `saves/<id>.meta.json` (the Saves row) and `saves/<id>.save.gz` (the league).
/// The original used one SQLite database per save. Plain gzip'd JSON keeps this dependency-free and
/// readable. A season of box scores is about 0.5 MB compressed.
class SaveStore {
  SaveStore(this._root);

  /// Directory provider, so tests can point at a temp folder (the app uses the documents directory).
  final Future<Directory> Function() _root;

  Future<Directory> _dir() async {
    final d = Directory('${(await _root()).path}/saves');
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  File _meta(Directory d, int id) => File('${d.path}/$id.meta.json');
  File _data(Directory d, int id) => File('${d.path}/$id.save.gz');

  /// A format 1 save, kept the first time it is rewritten in the archive format.
  File _backup(Directory d, int id) => File('${d.path}/$id.v1-backup.save.gz');

  /// The season archive (league/archive.dart): `season-<n>.json.gz` and `results-<n>.bin`, written once.
  Directory _archive(Directory d, int id) => Directory('${d.path}/$id.archive');
  File _seasonFile(Directory d, int id, int season) => File('${_archive(d, id).path}/season-$season.json.gz');
  File _resultsFile(Directory d, int id, int season) => File('${_archive(d, id).path}/results-$season.bin');

  Future<Map<String, dynamic>?> Function(int) _reader(Directory d, int id) => (season) async {
    final f = _seasonFile(d, id, season);
    if (!f.existsSync()) return null;
    return _decode(await f.readAsBytes());
  };

  /// Saves, most recently played first.
  Future<List<SaveMeta>> list() async {
    final d = await _dir();
    final out = <SaveMeta>[];
    await for (final f in d.list()) {
      if (f is! File || !f.path.endsWith('.meta.json')) continue;
      try {
        final meta = SaveMeta.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
        if (_data(d, meta.id).existsSync()) out.add(meta);
      } on Object {
        // unreadable row: skip it rather than hide every other save
      }
    }
    out.sort((a, b) => b.dateModified.compareTo(a.dateModified));
    return out;
  }

  /// Writes the league to its slot, assigning a new slot on the first save. Each file is written to a
  /// temp file and renamed, so a crash mid-save leaves the previous save intact.
  Future<SaveMeta> save(League l) async {
    final d = await _dir();
    if (l.saveId == null) {
      final ids = (await list()).map((m) => m.id);
      l.saveId = ids.isEmpty ? 1 : ids.reduce((a, b) => a > b ? a : b) + 1;
      l.dateCreated = DateTime.now();
    }
    final id = l.saveId!;
    final meta = SaveMeta.of(l, id: id, created: l.dateCreated ?? DateTime.now());
    // The map is built here (it reads the live league). Archived games and former players come
    // pre-encoded from per-item caches, so this part stays the same size however long the dynasty runs;
    // encoding, splicing and compressing run in a background isolate so the UI doesn't stutter.
    final sw = Stopwatch()..start();
    // the parts and the seasons to archive are taken together, so the save never lists a sealed season
    // whose file was not written first
    final parts = leagueSaveParts(l);
    final pending = List.of(l.pendingArchives);
    if (pending.isNotEmpty) {
      final dir = _archive(d, id);
      if (!dir.existsSync()) await dir.create(recursive: true);
      final files = await _encodeArchives([for (final a in pending) a.json]);
      for (var i = 0; i < pending.length; i++) {
        await _atomicWrite(_seasonFile(d, id, pending[i].season), files[i]);
        await _atomicWrite(_resultsFile(d, id, pending[i].season), pending[i].results.toBytes());
      }
      appLog.step('Archived seasons ${[for (final a in pending) a.season].join(', ')} of slot $id');
    }
    if (l.migratedSave) {
      final old = _data(d, id), backup = _backup(d, id);
      if (old.existsSync() && !backup.existsSync()) await old.copy(backup.path);
    }
    final bytes = await _encode(parts.rest, parts.games, parts.formerPlayers);
    await _atomicWrite(_data(d, id), bytes);
    l.pendingArchives.removeWhere(pending.contains);
    l.migratedSave = false;
    l.archiveReader = _reader(d, id);
    appLog.step(
      'Saved slot $id: ${(bytes.length / 1024 / 1024).toStringAsFixed(1)} MB compressed '
      '(${((parts.games.length + parts.formerPlayers.length) / 1024 / 1024).toStringAsFixed(0)} MB of games) '
      'in ${sw.elapsedMilliseconds} ms',
    );
    await _atomicWrite(_meta(d, id), utf8.encode(jsonEncode(meta.toJson())));
    return meta;
  }

  Future<League> load(GameData data, int id) async {
    final d = await _dir();
    final raw = await _data(d, id).readAsBytes();
    final json = await _decode(raw);
    final meta = SaveMeta.fromJson(jsonDecode(await _meta(d, id).readAsString()) as Map<String, dynamic>);
    final l = leagueFromSave(data, json)
      ..saveId = id
      ..dateCreated = meta.dateCreated
      ..archiveReader = _reader(d, id);
    for (final season in l.archivedSeasonsToRead) {
      final f = _resultsFile(d, id, season);
      if (f.existsSync()) l.archivedResults[season] = SeasonResults.fromBytes(season, await f.readAsBytes());
    }
    l.archivedSeasonsToRead.clear();
    return l;
  }

  Future<void> delete(int id) async {
    final d = await _dir();
    for (final f in [_meta(d, id), _data(d, id), _backup(d, id)]) {
      if (f.existsSync()) await f.delete();
    }
    final archive = _archive(d, id);
    if (archive.existsSync()) await archive.delete(recursive: true);
  }

  Future<void> _atomicWrite(File f, List<int> bytes) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
  }
}

// Top-level so the isolate closures capture only their argument, not the league or the store.
Future<List<int>> _encode(Map<String, dynamic> rest, String games, String formerPlayers) => Isolate.run(() {
  // Stream into gzip in small chunks. Building one giant JSON string and its UTF-8 copy at once
  // caused large memory spikes when saving decades of games, even in a background isolate.
  final bytes = BytesBuilder(copy: false);
  final compressed = gzip.encoder.startChunkedConversion(ByteConversionSink.withCallback(bytes.add));
  final sink = utf8.encoder.startChunkedConversion(compressed);
  void write(String value, [int? end]) {
    final length = end ?? value.length;
    const chunkSize = 64 * 1024;
    for (var start = 0; start < length; start += chunkSize) {
      sink.addSlice(value, start, start + chunkSize < length ? start + chunkSize : length, false);
    }
  }

  final header = jsonEncode(rest);
  write(header, header.length - 1);
  write(',"games":');
  write(games);
  write(',"formerPlayers":');
  write(formerPlayers);
  write('}');
  sink.close();
  return bytes.takeBytes();
});
Future<List<List<int>>> _encodeArchives(List<Map<String, dynamic>> seasons) =>
    Isolate.run(() => [for (final s in seasons) gzip.encode(utf8.encode(jsonEncode(s)))]);

Future<Map<String, dynamic>> _decode(List<int> raw) => Isolate.run(
  () async =>
      await Stream.value(raw).transform(gzip.decoder).transform(utf8.decoder).transform(json.decoder).single
          as Map<String, dynamic>,
);
