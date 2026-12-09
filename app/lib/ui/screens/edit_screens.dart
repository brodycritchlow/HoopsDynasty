import 'dart:math' as math;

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

/// The jersey numbers [p] can wear (Cache.getJerseyNumbers): 0-55 less his teammates' numbers.
List<int> jerseyChoices(List<Player> roster, Player p) {
  final taken = {
    for (final o in roster)
      if (o.id != p.id) int.tryParse(o.jersey),
  };
  return [
    for (var n = 0; n <= 55; n++)
      if (!taken.contains(n)) n,
  ];
}

/// editPlayer: the Edit Player dialog; true when saved.
Future<bool?> editPlayer(BuildContext context, Player player) => showDialog<bool>(
  context: context,
  builder: (_) => EditPlayerDialog(player: player),
);

/// EditPlayer (an AlertDialog, as in the original): First Name, Last Name with the suffix dropdown,
/// Position (ratings follow the position), the avatar, then sliders for Skin Color (1-3), Hair Color
/// (1-4), Hair Style (0-9), Beard Style (0-4) and Jersey Number (the free numbers); Cancel / Save.
class EditPlayerDialog extends StatefulWidget {
  const EditPlayerDialog({super.key, required this.player});
  final Player player;

  @override
  State<EditPlayerDialog> createState() => _EditPlayerDialogState();
}

class _EditPlayerDialogState extends State<EditPlayerDialog> {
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
  late final List<int> _jerseys = () {
    final list = jerseyChoices(context.app.league!.rosters[p.schoolid]!, p);
    final mine = int.tryParse(p.jersey);
    if (mine != null && !list.contains(mine)) {
      list
        ..add(mine)
        ..sort();
    }
    return list;
  }();
  late int _jerseyIndex = math.max(0, _jerseys.indexOf(int.tryParse(p.jersey) ?? -1));
  String get _jersey => '${_jerseys[_jerseyIndex]}';

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = context.app;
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
    final style = context.style;
    final league = context.app.league!;
    final school = league.schoolById[p.schoolid]!;
    final edit = style.bold(size: 20, color: OriginalStyle.cdPrimary);
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      labelStyle: style.plain(size: 18),
      isDense: true,
      border: InputBorder.none,
      counterText: '',
    );
    Widget slider(String label, double value, double min, double max, String text, ValueChanged<int> set) => ListTile(
      dense: true,
      title: Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: math.max(1, (max - min).round()),
        label: text,
        onChanged: (v) => setState(() => set(v.round())),
      ),
      subtitle: Center(child: Text(label, style: style.plain(size: 15))),
    );
    Widget look(String label, int index, int min, int max) => slider(
      label,
      double.tryParse(_look[index]) ?? min.toDouble(),
      min.toDouble(),
      max.toDouble(),
      _look[index],
      (v) => _look = [..._look]..[index] = '$v',
    );
    return AlertDialog(
      backgroundColor: style.frontColor,
      elevation: 6,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
      contentPadding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: TextFormField(
                    controller: _first,
                    maxLength: 21,
                    textCapitalization: TextCapitalization.words,
                    style: edit,
                    decoration: deco('First Name'),
                    validator: (v) => _length(v, 'Empty First Name', 1, 21, 'Invalid Length (1-21)'),
                  ),
                ),
                ListTile(
                  title: TextFormField(
                    controller: _last,
                    maxLength: 21,
                    textCapitalization: TextCapitalization.words,
                    style: edit,
                    decoration: deco('Last Name'),
                    validator: (v) => _length(v, 'Empty Last Name', 1, 21, 'Invalid Length (1-21)'),
                  ),
                  trailing: DropdownButton<String>(
                    value: _suffix,
                    underline: const SizedBox.shrink(),
                    dropdownColor: style.frontColor,
                    items: [
                      for (final s in _suffixes)
                        DropdownMenuItem(
                          value: s,
                          child: Text(s, style: edit),
                        ),
                    ],
                    onChanged: (v) => setState(() => _suffix = v!),
                  ),
                ),
                ListTile(
                  leading: Text('Position', style: style.plain(size: 20)),
                  trailing: DropdownButton<String>(
                    value: _position,
                    dropdownColor: style.frontColor,
                    items: [
                      for (final s in _positions)
                        DropdownMenuItem(
                          value: s,
                          child: Text(s, style: edit),
                        ),
                    ],
                    onChanged: (v) => setState(() => _position = v!),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: PlayerAvatar(appearance: _look.join('_'), jersey: _jersey, school: school, scale: 2.5),
                ),
                look('Skin Color', 0, 1, 3),
                look('Hair Color', 1, 1, 4),
                look('Hair Style', 2, 0, 9),
                look('Beard Style', 3, 0, 4),
                slider(
                  'Jersey Number',
                  _jerseyIndex.toDouble(),
                  0,
                  (_jerseys.length - 1).toDouble(),
                  _jersey,
                  (v) => _jerseyIndex = v,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancel', style: style.plain(size: 18)),
        ),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            backgroundColor: OriginalStyle.cdPrimary,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
          ),
          child: Text('Save', style: style.bold(size: 18, color: Colors.white)),
        ),
      ],
    );
  }
}
