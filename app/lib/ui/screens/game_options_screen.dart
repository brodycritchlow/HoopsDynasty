import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/custom_schools.dart';
import '../../data/game_data.dart';
import '../../league/league.dart';
import '../app_state.dart';
import '../style.dart';
import 'choose_school_screen.dart';

/// NewSettings ("Game Options"): Lite Mode, Auto Upgrade, Unlimited Age.
class GameOptionsScreen extends StatefulWidget {
  const GameOptionsScreen({super.key, required this.coach});
  final UserCoachSetup coach;

  @override
  State<GameOptionsScreen> createState() => _GameOptionsScreenState();
}

class _GameOptionsScreenState extends State<GameOptionsScreen> {
  bool _lite = false, _autoUpgrade = false, _unlimitedAge = false;

  /// NewSettings "Custom": a picked or downloaded universe of any size (Lite Mode does not apply).
  GameData? _custom;

  Future<void> _customDialog() async {
    final app = context.app;
    final style = context.style;
    final controller = TextEditingController();
    final result = await showDialog<GameData>(
      context: context,
      builder: (ctx) {
        var busy = false;
        String? error;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            backgroundColor: style.frontColor,
            title: Text('Download Custom Schools', style: style.bold(size: 20)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Paste the link to a plain-text schools file (see "?" for the format).',
                    style: style.plain(color: style.textColor, size: 14),
                  ),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'URL to Custom File:'),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error!, style: style.plain(size: 13, color: Colors.red)),
                    ),
                  if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('Cancel', style: style.plain()),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        setLocal(() => busy = true);
                        final (schools, errors) = await downloadCustomSchools(controller.text, app.data!);
                        if (!ctx.mounted) return;
                        if (schools == null) {
                          setLocal(() {
                            busy = false;
                            error = errors.join('\n');
                          });
                          return;
                        }
                        Navigator.of(ctx).pop(app.data!.withSchools(schools));
                      },
                child: Text('Submit', style: style.bold()),
              ),
            ],
          ),
        );
      },
    );
    if (result == null || !mounted) return;
    await _useUniverse(result);
  }

  Widget _pill({required Widget child, required String tooltip, required VoidCallback onPressed}) => Tooltip(
    message: tooltip,
    child: SizedBox(
      height: 56,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: OriginalStyle.cdSecondary.withValues(alpha: 0.45),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        child: child,
      ),
    ),
  );

  /// Adopts a custom universe (Lite Mode off); then "Success".
  Future<void> _useUniverse(GameData data) async {
    final style = context.style;
    setState(() {
      _custom = data;
      _lite = false; // a custom universe sets its own size
    });
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        title: Text('Success', style: style.bold(size: 20)),
        content: Text(
          'Custom universe loaded: ${data.schoolsList.length} schools.',
          style: style.plain(color: style.textColor, size: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('OK', style: style.plain()),
          ),
        ],
      ),
    );
  }

  /// customSchoolsLocal: pick a schools TXT file from the device.
  Future<void> _pickFile() async {
    final app = context.app;
    final style = context.style;
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['txt']);
    if (file == null || !mounted) return;
    final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    final data = app.data!;
    final (schools, errors) = parseCustomSchools(text, data);
    if (!mounted) return;
    if (schools == null) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: style.frontColor,
          title: Text('Invalid File', style: style.bold(size: 20)),
          content: SingleChildScrollView(
            child: Text(errors.join('\n'), style: style.plain(size: 14, color: Colors.red)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('OK', style: style.plain()),
            ),
          ],
        ),
      );
      return;
    }
    await _useUniverse(data.withSchools(schools));
  }

  /// _showCustomSchoolsGuide.
  void _showGuide() {
    final style = context.style;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        content: Text(
          'To create a custom schools TXT file, use this template (Save Template puts it in your Files). '
          'The file can hold any number of schools (32 or more) in conferences of 4 to 20 schools each. '
          'Pick the edited file with "Custom", or host it as plain text and paste its link with the cloud button.',
          style: style.plain(color: style.textColor, size: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _downloadTemplate();
            },
            child: Text('Save Template', style: style.plain()),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('OK', style: style.plain()),
          ),
        ],
      ),
    );
  }

  /// _downloadCustomSchools' template: the default schools file, saved as schools_default.txt in the app's
  /// documents (visible in Files).
  Future<void> _downloadTemplate() async {
    final style = context.style;
    final text = await rootBundle.loadString('assets/data/schools_default.txt');
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/schools_default.txt');
    await file.writeAsString(text);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        title: Text('Success', style: style.bold(size: 20)),
        content: Text('Saved schools_default.txt to your files.', style: style.plain(color: style.textColor, size: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('OK', style: style.plain()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    Widget toggle(String title, String subtitle, bool value, ValueChanged<bool> onChanged) => ListTile(
      title: Text(title, style: style.bold(size: 16)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(subtitle, style: style.plain(size: 14)),
      ),
      trailing: Switch(value: value, onChanged: onChanged, activeThumbColor: OriginalStyle.cdPrimary),
    );
    return TutorialOverlay(
      show: !app.tutorialSeen('newSettings'),
      title: "It's time to set up your game preferences!",
      body: 'Choose how many schools you want to exist in your universe, how hands-on you want to be in training your players, and how much effort you will put towards finding the Fountain of Youth.',
      onOk: () => app.markTutorialSeen('newSettings'),
      child: Scaffold(
        backgroundColor: style.backColor,
        appBar: AppBar(
          backgroundColor: style.backColor,
          foregroundColor: style.greyText,
          elevation: style.mode == UiMode.original ? 4 : 0,
          centerTitle: true,
          title: Text('Game Options', style: style.plain(color: style.textColor, size: 22)),
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            // NewSettings: the three options, then Help / Custom / Download
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  toggle(
                    'Lite Mode',
                    _custom == null
                        ? 'Number of schools in game will be reduced from 256 to 128.\n* Cannot be changed later *'
                        : 'Not available with a custom universe.',
                    _lite,
                    (v) => setState(() => _lite = _custom != null ? false : v),
                  ),
                  toggle(
                    'Auto Upgrade',
                    'Your players will be automatically upgraded as they gain experience.',
                    _autoUpgrade,
                    (v) => setState(() => _autoUpgrade = v),
                  ),
                  toggle(
                    'Unlimited Age',
                    'Your coach will not retire when turning 75. If disabled, option will be given to start as new coach in same universe.',
                    _unlimitedAge,
                    (v) => setState(() => _unlimitedAge = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _pill(
                    child: const Icon(Icons.help_outline, size: 30),
                    tooltip: 'Custom Schools Guide',
                    onPressed: _showGuide,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _pill(
                      tooltip: 'Custom',
                      onPressed: _pickFile,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_custom == null ? Icons.upload : Icons.check_circle, size: 26),
                            const SizedBox(width: 12),
                            Text(
                              _custom == null ? 'Custom' : 'Custom (${_custom!.schoolsList.length})',
                              style: style.bold(size: 18, color: Colors.white).copyWith(letterSpacing: 1.2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  _pill(
                    child: const Icon(Icons.cloud_download, size: 30),
                    tooltip: 'Download Custom Schools',
                    onPressed: _customDialog,
                  ),
                ],
              ),
            ),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'continue',
          backgroundColor: style.mode == UiMode.original ? OriginalStyle.cdSecondary : null,
          foregroundColor: style.mode == UiMode.original ? Colors.white : null,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChooseSchoolScreen(
                coach: widget.coach,
                data: _custom,
                options: GameOptions(liteMode: _lite, autoUpgrade: _autoUpgrade, unlimitedAge: _unlimitedAge),
              ),
            ),
          ),
          icon: const Icon(Icons.arrow_forward),
          label: Text(
            'Continue',
            style: style
                .bold(size: 18, color: style.mode == UiMode.original ? Colors.white : null)
                .copyWith(letterSpacing: 1.2),
          ),
        ),
      ),
    );
  }
}
