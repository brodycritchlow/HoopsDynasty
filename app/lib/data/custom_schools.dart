import 'dart:convert';
import 'dart:io';

import 'game_data.dart';

/// readSchoolData: a schools TXT file (rows separated by `;`, fields by `,`):
/// school, mascot, abbreviation, conference, primary hex, secondary hex, prestige, home state,
/// pipeline states (separated by `.`), plus optional `font:`, `ic_rival:` and `ooc_rival:` fields.
/// Header rows ("SCHOOL NAME", "CONFERENCE NAME") and HTML lines are skipped.
List<Map<String, dynamic>> readSchoolData(String text, {List<Map<String, dynamic>> defaults = const []}) {
  final rows = text.split(';').map((r) => r.trim()).where((r) {
    if (r.isEmpty) return false;
    if (r.contains('SCHOOL NAME') || r.contains('CONFERENCE NAME')) return false;
    if (r.contains('<')) return false;
    return true;
  }).toList();
  final out = <Map<String, dynamic>>[];
  for (var id = 0; id < rows.length; id++) {
    final fields = rows[id].split(',').map((f) => f.trim()).toList();
    String? tagged(String tag) {
      for (final f in fields) {
        if (f.toLowerCase().startsWith('$tag:')) return f.split(':').last.trim();
      }
      return null;
    }

    final plain = fields
        .where((f) => !RegExp(r'^(font|ic_rival|ooc_rival):', caseSensitive: false).hasMatch(f))
        .toList();
    String at(int i) => i < plain.length ? plain[i] : '';
    out.add({
      'id': id,
      'school': at(0),
      'mascot': at(1),
      'abbreviation': at(2),
      'conference': at(3),
      'primaryColor': at(4).replaceAll('#', ''),
      'secondaryColor': at(5).replaceAll('#', ''),
      'font': tagged('font') ?? (id < defaults.length ? '${defaults[id]['font']}' : '0'),
      'prestige': at(6),
      'state': at(7),
      'states': at(8).isEmpty ? <String>[] : at(8).split('.').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
      'icRival': tagged('ic_rival'),
      'oocRival': tagged('ooc_rival'),
    });
  }
  return out;
}

/// customSchoolsNetwork's validate + universe checks; returns the error messages (empty = valid).
List<String> validateSchools(List<Map<String, dynamic>> schools, List<String> states) {
  final errors = <String>[];
  final hex = RegExp(r'^[0-9a-fA-F]{6}$');
  for (final m in schools) {
    final name = m['school'];
    if ((name as String).isEmpty) errors.add('Empty school name (row ${m['id'] + 1}).');
    final abbr = m['abbreviation'] as String;
    if (abbr.length < 2 || abbr.length > 6) {
      errors.add('Invalid abbreviation ($abbr) for $name. Abbreviations must be between 2 and 6 characters.');
    }
    if (!hex.hasMatch(m['primaryColor'] as String) || !hex.hasMatch(m['secondaryColor'] as String)) {
      errors.add('Invalid colors for $name. Colors must be six-digit hex codes.');
    }
    final p = int.tryParse(m['prestige'] as String);
    if (p == null || p > 95 || p < 15) {
      errors.add('Invalid prestige (${m['prestige']}) for $name. Prestige must be valid integer between 15 and 95.');
    }
    if (!(m['states'] as List).every(states.contains)) {
      errors.add(
        'Invalid pipeline states (${(m['states'] as List).join('.')}) for $name. Each state must a valid two-digit '
        'state abbreviation (or DC) separated by a period.',
      );
    }
    if (!states.contains(m['state'])) {
      errors.add(
        'Invalid home state (${m['state']}) for $name. State must a valid two-digit state abbreviation (or DC).',
      );
    }
  }
  // any universe size: at least 32 schools, conferences of 4-20 (sizes may differ)
  final n = schools.length;
  if (n < 32) errors.add('Invalid number of schools ($n). Universe must contain at least 32 schools.');
  final conferences = <String, int>{};
  for (final m in schools) {
    conferences[m['conference'] as String] = (conferences[m['conference']] ?? 0) + 1;
  }
  if (conferences.length < 2) {
    errors.add('Invalid number of conferences (${conferences.length}). Universe must contain at least 2 conferences.');
  }
  final bad = [
    for (final e in conferences.entries)
      if (e.value < 4 || e.value > 20) '${e.key} (${e.value})',
  ];
  if (bad.isNotEmpty) {
    errors.add('Invalid conference size: ${bad.join(', ')}. Each conference must have between 4 and 20 schools.');
  }
  final names = <String>{};
  for (final m in schools) {
    if (!names.add((m['school'] as String).toLowerCase())) errors.add('Duplicate school name: ${m['school']}.');
  }
  return errors;
}

/// customSchoolsLocal: parse and validate a picked schools file. Returns (schools, errors).
(List<Map<String, dynamic>>?, List<String>) parseCustomSchools(String text, GameData data) {
  final schools = readSchoolData(text, defaults: data.schoolsList);
  final errors = validateSchools(schools, data.states);
  return (errors.isEmpty ? schools : null, errors);
}

/// customSchoolsNetwork: download, parse and validate a schools file. Returns (schools, errors).
Future<(List<Map<String, dynamic>>?, List<String>)> downloadCustomSchools(String url, GameData data) async {
  final uri = Uri.tryParse(url.trim());
  if (url.trim().isEmpty) return (null, ['Empty URL']);
  if (uri == null || !uri.hasScheme || !(uri.isScheme('http') || uri.isScheme('https'))) return (null, ['Invalid URL']);
  try {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final req = await client.getUrl(uri);
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    client.close();
    return parseCustomSchools(text, data);
  } catch (e) {
    return (null, ['Could not download the file ($e).']);
  }
}
