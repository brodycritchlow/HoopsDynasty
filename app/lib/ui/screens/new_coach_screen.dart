import 'package:material_ui/material_ui.dart';

import '../../create/player_create.dart';
import '../../league/league.dart';
import '../../util/helpers.dart';
import '../app_state.dart';
import '../style.dart';
import 'game_options_screen.dart';

/// NewCoach: page 1 name + appearance, page 2 strategy; Continue moves through, then to Game Options.
class NewCoachScreen extends StatefulWidget {
  const NewCoachScreen({super.key, this.onCreated, this.reachedRetirement = false});

  /// newCoach(sameUniverse): the new coach is handed back instead of starting a new game.
  final void Function(UserCoachSetup coach)? onCreated;

  /// The coach turned 75 without Unlimited Age: first ask whether to keep him (enabling Unlimited Age).
  final bool reachedRetirement;

  @override
  State<NewCoachScreen> createState() => _NewCoachScreenState();
}

class _NewCoachScreenState extends State<NewCoachScreen> {
  static const suffixes = ['', 'Jr.', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
  final _pages = PageController();
  final _firstKey = GlobalKey<FormFieldState<String>>();
  final _lastKey = GlobalKey<FormFieldState<String>>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  int _page = 0;
  bool _validate = true; // the original shows "Empty ..." until both names are filled in
  UserCoachSetup? _coach;
  late Map<String, String> _look; // sc, hc, hs, bs

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_coach == null) _init();
  }

  @override
  void initState() {
    super.initState();
    if (widget.reachedRetirement) WidgetsBinding.instance.addPostFrameCallback((_) => _retireCoach());
  }

  /// NewCoachState._retireCoach: Continue keeps the coach (Unlimited Age on); Retire stays here to create
  /// the new coach.
  Future<void> _retireCoach() async {
    if (!mounted) return;
    final style = context.style;
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: style.frontColor,
        content: Text(
          'You have reached retirement age. Would you like to continue with your current coach by enabling '
          'Unlimited Age mode or would you like to start fresh with a new coach in the same universe?',
          style: style.plain(color: style.textColor, size: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Continue', style: style.plain()),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Retire', style: style.bold()),
          ),
        ],
      ),
    );
    if (keep != true || !mounted) return;
    final app = context.app;
    final league = app.league!;
    league.options = league.options.copyWith(unlimitedAge: true);
    app.leagueChanged();
    Navigator.of(context).pop();
  }

  Future<void> _init() async {
    final data = await context.app.loadData();
    final rng = Rng();
    final look = PlayerFactory(data, rng).getRandomAppearance(coach: true).split('_');
    if (!mounted) return;
    setState(() {
      _look = {'sc': look[0], 'hc': look[1], 'hs': look[2], 'bs': look[3]};
      _coach = UserCoachSetup(
        appearance: look.join('_'),
        offensiveScheme: rng.nextInt(5) + 1,
        defensiveScheme: rng.nextInt(5) + 1,
      );
    });
  }

  String? _nameError(String? s) {
    if (!_validate) return null;
    final v = (s ?? '').trim();
    if (v.isEmpty) return null; // shown as the label hint below instead
    return v.length > 21 ? 'Invalid Length (1-21)' : null;
  }

  void _continue() {
    final coach = _coach!;
    if (_page == 0) {
      setState(() => _validate = true);
      final first = _first.text.trim(), last = _last.text.trim();
      if (first.isEmpty || last.isEmpty || first.length > 21 || last.length > 21) return;
      coach
        ..firstname = first
        ..lastname = last;
      _pages.jumpToPage(1);
      setState(() => _page = 1);
      return;
    }
    coach.appearance = '${_look['sc']}_${_look['hc']}_${_look['hs']}_${_look['bs']}';
    if (widget.onCreated != null) {
      widget.onCreated!(coach);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameOptionsScreen(coach: coach)));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final style = context.style;
    final coach = _coach;
    return TutorialOverlay(
      show: !app.tutorialSeen('newCoach'),
      title: "It's time to create your coach!",
      body: "Fill out your name (or a random one), customize your appearance, and choose your strategy. Descriptions for each strategy are listed below the title...don't worry if you don't fully understand strategies yet: they can be changed later!",
      onOk: () => app.markTutorialSeen('newCoach'),
      child: PopScope(
        canPop: _page == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _page == 1) {
            _pages.jumpToPage(0);
            setState(() => _page = 0);
          }
        },
        child: Scaffold(
          backgroundColor: style.backColor,
          appBar: AppBar(
            backgroundColor: style.backColor,
            foregroundColor: style.greyText,
            elevation: style.mode == UiMode.original ? 4 : 0,
            centerTitle: true,
            title: Text('Create Coach', style: style.plain(color: style.textColor, size: 22)),
          ),
          body: coach == null
              ? const Center(child: CircularProgressIndicator())
              : PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [_createCoach(style), _createStrategy(style, coach)],
                ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: coach == null
              ? null
              : FloatingActionButton.extended(
                  heroTag: 'continue',
                  backgroundColor: style.mode == UiMode.original ? OriginalStyle.cdSecondary : null,
                  foregroundColor: style.mode == UiMode.original ? Colors.white : null,
                  onPressed: _continue,
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(
                    'Continue',
                    style: style
                        .bold(size: 18, color: style.mode == UiMode.original ? Colors.white : null)
                        .copyWith(letterSpacing: 1.2),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _createCoach(AppStyle style) {
    InputDecoration deco(String label, TextEditingController c) => InputDecoration(
      labelText: label,
      labelStyle: style.plain(size: 18),
      floatingLabelStyle: style.plain(size: 14),
      isDense: true,
      border: InputBorder.none,
      errorText: _validate && c.text.trim().isEmpty ? 'Empty $label' : null,
    );
    Widget slider(String label, String key, double min, double max) => ListTile(
      dense: true,
      title: Slider(
        value: double.parse(_look[key]!),
        min: min,
        max: max,
        divisions: (max - min).round(),
        label: _look[key],
        onChanged: (v) => setState(() => _look[key] = v.round().toString()),
      ),
      subtitle: Center(child: Text(label, style: style.plain(size: 15))),
    );
    final appearance = '${_look['sc']}_${_look['hc']}_${_look['hs']}_${_look['bs']}';
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        style.section(
          children: [
            ListTile(
              title: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 8,
                    child: TextFormField(
                      key: _firstKey,
                      controller: _first,
                      textCapitalization: TextCapitalization.words,
                      style: style.bold(size: 18),
                      decoration: deco('First Name', _first),
                      validator: _nameError,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const Spacer(flex: 1),
                  Expanded(
                    flex: 8,
                    child: TextFormField(
                      key: _lastKey,
                      controller: _last,
                      textCapitalization: TextCapitalization.words,
                      style: style.bold(size: 18),
                      decoration: deco('Last Name', _last),
                      validator: _nameError,
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const Spacer(flex: 1),
                  Expanded(
                    flex: 3,
                    child: DropdownButton<String>(
                      value: _coach!.suffixname,
                      isExpanded: true,
                      underline: const SizedBox(),
                      dropdownColor: style.frontColor,
                      items: [
                        for (final s in suffixes)
                          DropdownMenuItem(
                            value: s,
                            child: Text(s, style: style.bold(size: 16)),
                          ),
                      ],
                      onChanged: (v) => setState(() => _coach!.suffixname = v ?? ''),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        style.section(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Center(child: Text('Appearance', style: style.plain(size: 20))),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CoachAvatar(appearance, radius: 50, background: style.frontColor)),
            ),
            slider('Skin Color', 'sc', 1, 3),
            slider('Hair Color', 'hc', 1, 3),
            slider('Hair Style', 'hs', 0, 9),
            slider('Beard Style', 'bs', 0, 4),
            const SizedBox(height: 8),
          ],
        ),
      ],
    );
  }

  Widget _createStrategy(AppStyle style, UserCoachSetup coach) {
    final data = context.app.data!;
    Widget item(String name, int n, bool offense) {
      final selected = (offense ? coach.offensiveScheme : coach.defensiveScheme) == n;
      return ListTile(
        title: Text(name, style: style.bold(size: 16)),
        subtitle: Text(
          (offense ? data.offensiveSchemesDescriptions : data.defensiveSchemesDescriptions)[n] ?? '',
          style: style.plain(size: 14),
        ),
        trailing: selected ? const Icon(Icons.check, color: OriginalStyle.cdPrimary) : null,
        onTap: () => setState(() {
          if (offense) {
            coach.offensiveScheme = n;
          } else {
            coach.defensiveScheme = n;
          }
        }),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        style.section(
          title: 'Offensive Scheme',
          children: [for (var n = 1; n <= 5; n++) item(data.offensiveSchemes[n]!, n, true)],
        ),
        style.section(
          title: 'Defensive Scheme',
          children: [for (var n = 1; n <= 5; n++) item(data.defensiveSchemes[n]!, n, false)],
        ),
      ],
    );
  }
}
