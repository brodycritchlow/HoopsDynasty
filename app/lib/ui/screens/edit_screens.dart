import 'package:material_ui/material_ui.dart';

import '../../create/player_create.dart';
import '../../create/rivals.dart';
import '../../model/player.dart';
import '../../model/school.dart';
import '../../util/helpers.dart';
import '../app_state.dart';
import '../style.dart';

/// Shared form scaffold of EditConference / EditSchool / EditPlayer: fields, then Save.
class _EditScaffold extends StatelessWidget {
  const _EditScaffold({required this.title, required this.formKey, required this.children, required this.onSave});
  final String title;
  final GlobalKey<FormState> formKey;
  final List<Widget> children;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    return Scaffold(
      backgroundColor: style.backColor,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: style.backColor,
        centerTitle: true,
        title: Text(title, style: style.plain(color: style.textColor, size: 22)),
        actions: [IconButton(tooltip: 'Save', icon: const Icon(Icons.check), onPressed: onSave)],
      ),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 12), child: c)],
        ),
      ),
    );
  }
}

String? _length(String? v, String empty, int min, int max, String invalid) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return empty;
  if (t.length < min || t.length > max) return invalid;
  return null;
}

String? _range(String? v, int lo, int hi) {
  final n = int.tryParse((v ?? '').trim());
  if (n == null) return 'Empty';
  if (n < lo || n > hi) return '$lo-$hi';
  return null;
}

String? _hex(String? v) => RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch((v ?? '').trim()) ? null : 'Invalid Color';

// -------------------------------------------------------------------------------------- conference

/// EditConference: Name (1-30), Prestige (15-95), Upper Limit (60-95), Lower Limit (15-50).
class EditConferenceScreen extends StatefulWidget {
  const EditConferenceScreen({super.key, required this.conference});
  final String conference;

  @override
  State<EditConferenceScreen> createState() => _EditConferenceScreenState();
}

class _EditConferenceScreenState extends State<EditConferenceScreen> {
  final _form = GlobalKey<FormState>();
  late final Conference c = context.app.league!.conferences.firstWhere((c) => c.name == widget.conference);
  late final _name = TextEditingController(text: c.name);
  late final _prestige = TextEditingController(text: '${c.prestige}');
  late final _upper = TextEditingController(text: '${c.upper}');
  late final _lower = TextEditingController(text: '${c.lower}');

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = context.app;
    final league = app.league!;
    final name = _name.text.trim();
    final old = c.name;
    final renamed = Conference(
      id: c.id,
      name: name,
      prestige: int.parse(_prestige.text.trim()),
      upper: int.parse(_upper.text.trim()),
      lower: int.parse(_lower.text.trim()),
    );
    final i = league.conferences.indexOf(c);
    league.conferences[i] = renamed;
    for (final s in league.schools.where((s) => s.conference == old)) {
      s
        ..conference = name
        ..prestige = bind(s.prestige, renamed.lower, renamed.upper);
    }
    for (final r in league.realignments) {
      if (r.from == old) r.from = name;
      if (r.to == old) r.to = name;
    }
    final bracket = league.conferenceTournament.remove(old);
    if (bracket != null) league.conferenceTournament[name] = bracket;
    app.leagueChanged();
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => _EditScaffold(
    title: 'Edit Conference',
    formKey: _form,
    onSave: _save,
    children: [
      TextFormField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Name'),
        validator: (v) => _length(v, 'Empty Name', 1, 30, 'Invalid Length (1-30)'),
      ),
      TextFormField(
        controller: _prestige,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Prestige'),
        validator: (v) => _range(v, 15, 95),
      ),
      TextFormField(
        controller: _upper,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Upper Limit'),
        validator: (v) => _range(v, 60, 95),
      ),
      TextFormField(
        controller: _lower,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Lower Limit'),
        validator: (v) => _range(v, 15, 50),
      ),
    ],
  );
}

// -------------------------------------------------------------------------------------------- school

/// EditSchool: School (1-21), Mascot (1-21), Abbr. (2-6), Font, Primary / Secondary Color.
class EditSchoolScreen extends StatefulWidget {
  const EditSchoolScreen({super.key, required this.school});
  final School school;

  @override
  State<EditSchoolScreen> createState() => _EditSchoolScreenState();
}

class _EditSchoolScreenState extends State<EditSchoolScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.school.school);
  late final _mascot = TextEditingController(text: widget.school.mascot);
  late final _abbr = TextEditingController(text: widget.school.abbr);
  late final _primary = TextEditingController(text: widget.school.primaryColor);
  late final _secondary = TextEditingController(text: widget.school.secondaryColor);
  late String _font = widget.school.font;
  late int _rival = widget.school.nationalRival;

  /// National Rival (not in the original): schools in other conferences, nearest first. Played in
  /// rivalry week from next season's schedule on.
  Widget _nationalRival() {
    final league = context.app.league!;
    final options = NationalRivals.candidates(league.schools, league.data, widget.school);
    final current = league.schoolById[_rival];
    // a rival who has since joined the conference still shows (choosing None or another clears it)
    if (current != null && !options.contains(current)) options.insert(0, current);
    return DropdownButtonFormField<int>(
      initialValue: _rival < 0 ? -1 : _rival,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'National Rival',
        helperText: 'Out of conference, nearest first. Played in rivalry week from next season.',
      ),
      items: [
        const DropdownMenuItem(value: -1, child: Text('None')),
        for (final o in options)
          DropdownMenuItem(
            value: o.id,
            child: Text(
              '${o.school} (${o.homeState}, ${o.conference})'
              '${o.nationalRival >= 0 && o.nationalRival != widget.school.id ? ' - rival of ${league.schoolById[o.nationalRival]!.school}' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) => setState(() => _rival = v ?? -1),
    );
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = context.app;
    widget.school
      ..school = _name.text.trim()
      ..mascot = _mascot.text.trim()
      ..abbr = _abbr.text.trim().toUpperCase()
      ..font = _font
      ..primaryColor = _primary.text.trim().replaceAll('#', '').toUpperCase()
      ..secondaryColor = _secondary.text.trim().replaceAll('#', '').toUpperCase();
    final league = app.league!;
    NationalRivals.set(league.schoolById, widget.school, league.schoolById[_rival]);
    app.leagueChanged();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final style = context.style;
    final preview = School.fromJson({
      ...widget.school.toJson(),
      'school': _name.text,
      'font': _font,
      if (_hex(_primary.text) == null) 'primaryColor': _primary.text.replaceAll('#', ''),
      if (_hex(_secondary.text) == null) 'secondaryColor': _secondary.text.replaceAll('#', ''),
    });
    return _EditScaffold(
      title: 'Edit School',
      formKey: _form,
      onSave: _save,
      children: [
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SchoolAvatar(preview, size: 48),
              const SizedBox(width: 12),
              SchoolName(preview, size: 22, color: style.textColor),
            ],
          ),
        ),
        TextFormField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'School'),
          onChanged: (_) => setState(() {}),
          validator: (v) => _length(v, 'Empty School', 1, 21, 'Invalid Length (1-21)'),
        ),
        TextFormField(
          controller: _mascot,
          decoration: const InputDecoration(labelText: 'Mascot'),
          validator: (v) => _length(v, 'Empty Mascot', 1, 21, 'Invalid Length (1-21)'),
        ),
        TextFormField(
          controller: _abbr,
          decoration: const InputDecoration(labelText: 'Abbr.'),
          validator: (v) => _length(v, 'Empty', 2, 6, '(2-6)'),
        ),
        DropdownButtonFormField<String>(
          initialValue: fontSizeMap.containsKey(int.tryParse(_font)) ? _font : '0',
          decoration: const InputDecoration(labelText: 'Font'),
          items: [for (final f in fontSizeMap.keys) DropdownMenuItem(value: '$f', child: Text('Font $f'))],
          onChanged: (v) => setState(() => _font = v!),
        ),
        TextFormField(
          controller: _primary,
          decoration: const InputDecoration(labelText: 'Primary Color'),
          onChanged: (_) => setState(() {}),
          validator: _hex,
        ),
        TextFormField(
          controller: _secondary,
          decoration: const InputDecoration(labelText: 'Secondary Color'),
          onChanged: (_) => setState(() {}),
          validator: _hex,
        ),
        _nationalRival(),
      ],
    );
  }
}

// -------------------------------------------------------------------------------------------- player

const _suffixes = ['', 'Jr.', 'Sr.', 'II', 'III', 'IV'];
const _positions = ['PG', 'SG', 'SF', 'PF', 'C'];

/// EditPlayer: First / Last Name (1-21), suffix, Position (ratings follow the position), Skin Color,
/// Hair Color, Hair Style, Beard Style and Jersey Number.
class EditPlayerScreen extends StatefulWidget {
  const EditPlayerScreen({super.key, required this.player});
  final Player player;

  @override
  State<EditPlayerScreen> createState() => _EditPlayerScreenState();
}

class _EditPlayerScreenState extends State<EditPlayerScreen> {
  final _form = GlobalKey<FormState>();
  late final Player p = widget.player;
  late final _first = TextEditingController(text: p.firstname);
  late final _last = TextEditingController(text: p.lastname);
  late String _suffix = _suffixes.contains(p.suffixname) ? p.suffixname : '';
  late String _position = p.position;
  late List<String> _look = () {
    final parts = p.appearance.split('_');
    return parts.length >= 4 ? parts.take(4).toList() : ['1', '1', '0', '0'];
  }();
  late String _jersey = p.jersey;

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = context.app;
    final league = app.league!;
    final taken = league.rosters[p.schoolid]!.where((o) => o.id != p.id).map((o) => o.jersey).toSet();
    if (taken.contains(_jersey)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('#$_jersey is already taken.')));
      return;
    }
    final suffix = _suffix;
    p
      ..firstname = _first.text.trim()
      ..lastname = _last.text.trim()
      ..suffixname = suffix
      ..name = '${_first.text.trim()} ${_last.text.trim()}${suffix.isEmpty ? '' : ' $suffix'}'
      ..appearance = _look.join('_')
      ..jersey = _jersey;
    if (_position != p.position) {
      p
        ..position = _position
        ..positionid = _positions.indexOf(_position) + 1
        ..offense = bind(PlayerFactory.offRating(p.sho, p.ins, p.mid, p.tpt, p.pas, p.drb, p.reb, p.positionid), 40, 99)
        ..defense = bind(PlayerFactory.defRating(p.reb, p.stl, p.ped, p.blk, p.ind, p.positionid), 40, 99);
      p.overall = bind(PlayerFactory.ovrRating(p.offense, p.defense), 40, 99);
    }
    app.leagueChanged();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final league = context.app.league!;
    final school = league.schoolById[p.schoolid]!;
    Widget pick(String label, int index, List<String> values, String Function(String) name) =>
        DropdownButtonFormField<String>(
          initialValue: values.contains(_look[index]) ? _look[index] : values.first,
          decoration: InputDecoration(labelText: label),
          items: [for (final v in values) DropdownMenuItem(value: v, child: Text(name(v)))],
          onChanged: (v) => setState(() => _look = [..._look]..[index] = v!),
        );
    return _EditScaffold(
      title: 'Edit Player',
      formKey: _form,
      onSave: _save,
      children: [
        Center(
          child: PlayerAvatar(appearance: _look.join('_'), jersey: _jersey, school: school, scale: 2.5),
        ),
        TextFormField(
          controller: _first,
          decoration: const InputDecoration(labelText: 'First Name'),
          validator: (v) => _length(v, 'Empty First Name', 1, 21, 'Invalid Length (1-21)'),
        ),
        TextFormField(
          controller: _last,
          decoration: const InputDecoration(labelText: 'Last Name'),
          validator: (v) => _length(v, 'Empty Last Name', 1, 21, 'Invalid Length (1-21)'),
        ),
        DropdownButtonFormField<String>(
          initialValue: _suffix,
          decoration: const InputDecoration(labelText: 'Suffix'),
          items: [for (final s in _suffixes) DropdownMenuItem(value: s, child: Text(s.isEmpty ? 'None' : s))],
          onChanged: (v) => setState(() => _suffix = v!),
        ),
        DropdownButtonFormField<String>(
          initialValue: _position,
          decoration: const InputDecoration(labelText: 'Position'),
          items: [for (final s in _positions) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => setState(() => _position = v!),
        ),
        pick('Skin Color', 0, ['1', '2', '3'], (v) => const {'1': 'Light', '2': 'Medium', '3': 'Dark'}[v]!),
        pick('Hair Color', 1, [
          '1',
          '2',
          '3',
          '4',
        ], (v) => const {'1': 'Blond', '2': 'Red', '3': 'Brown', '4': 'Black'}[v]!),
        pick('Hair Style', 2, [for (var i = 0; i < 10; i++) '$i'], (v) => 'Style ${int.parse(v) + 1}'),
        pick('Beard Style', 3, [for (var i = 0; i < 5; i++) '$i'], (v) => v == '0' ? 'None' : 'Style $v'),
        DropdownButtonFormField<String>(
          initialValue: _jersey,
          decoration: const InputDecoration(labelText: 'Jersey Number'),
          items: [
            for (final j in {
              _jersey,
              for (var i = 0; i <= 5; i++)
                for (var k = 0; k <= 5; k++) '${i == 0 ? '' : i}$k',
            })
              DropdownMenuItem(value: j, child: Text('#$j')),
          ],
          onChanged: (v) => setState(() => _jersey = v!),
        ),
      ],
    );
  }
}
