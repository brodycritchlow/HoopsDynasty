import 'package:material_ui/material_ui.dart';

import '../model/school.dart';

/// Which interface to draw: the original 0.8.33 look, or the refreshed one.
enum UiMode { original, modern }

Color hexToColor(String hex) {
  final h = hex.replaceAll('#', '').trim();
  final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16) ?? 0xFF9E9E9E;
  return Color(v);
}

/// Black or white, whichever reads better on [bg] (the original's createContrast).
Color contrastOn(Color bg) => bg.computeLuminance() > 0.45 ? Colors.black : Colors.white;

Color schoolPrimary(School s) => hexToColor(s.primaryColor);
Color schoolSecondary(School s) => hexToColor(s.secondaryColor);

/// A school colour that stays visible on the current background (schoolColorSensitive).
Color schoolColorSensitive(School s, {required bool dark}) {
  final p = schoolPrimary(s);
  final lum = p.computeLuminance();
  if (dark && lum < 0.06) return schoolSecondary(s);
  if (!dark && lum > 0.8) return schoolSecondary(s);
  return p;
}

/// Shared visual vocabulary. Screens only talk to this, so both looks stay in sync.
abstract class AppStyle {
  const AppStyle(this.dark);
  final bool dark;

  UiMode get mode;
  bool get usesDrawer;

  ThemeData theme(School? school);

  Color get backColor;
  Color get frontColor;
  Color get textColor;
  Color get greyText;

  TextStyle plain({Color? color, double? size}) =>
      TextStyle(fontFamily: 'Ciutadella', color: color ?? greyText, fontSize: size);
  TextStyle bold({Color? color, double? size}) =>
      TextStyle(fontFamily: 'Ciutadella', color: color ?? textColor, fontSize: size, fontWeight: FontWeight.w700);

  /// A titled card section (cardTitle + Card in the original).
  Widget section({String? title, required List<Widget> children, EdgeInsetsGeometry? padding, Widget? trailing});

  PreferredSizeWidget appBar(
    BuildContext context, {
    required String title,
    School? school,
    PreferredSizeWidget? bottom,
    List<Widget>? actions,
    Widget? leading,
  });

  Widget statRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        Expanded(child: Text(label, style: plain(size: 14))),
        const SizedBox(width: 12),
        Flexible(
          child: Text(value, textAlign: TextAlign.right, style: bold(size: 14)),
        ),
      ],
    ),
  );
}

class OriginalStyle extends AppStyle {
  const OriginalStyle({bool dark = false}) : super(dark);

  @override
  UiMode get mode => UiMode.original;
  @override
  bool get usesDrawer => true;

  // functions/style.dart: backColor F3F3F0 / 222222, frontColor white / 3E3E3F, textColor black / DDDDDD
  @override
  Color get backColor => dark ? hexToColor('222222') : hexToColor('F3F3F0');
  @override
  Color get frontColor => dark ? hexToColor('3E3E3F') : Colors.white;
  @override
  Color get textColor => dark ? hexToColor('DDDDDD') : Colors.black;
  @override
  Color get greyText => Colors.grey;

  static const cdPrimary = Color(0xFF2196F3);
  static const cdSecondary = Color(0xFF003D66);

  @override
  ThemeData theme(School? school) {
    final primary = school == null ? cdPrimary : schoolPrimary(school);
    return ThemeData(
      useMaterial3: false,
      brightness: dark ? Brightness.dark : Brightness.light,
      fontFamily: 'Ciutadella',
      scaffoldBackgroundColor: backColor,
      canvasColor: backColor,
      cardColor: frontColor,
      primaryColor: primary,
      colorScheme: (dark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary: primary,
        secondary: school == null ? cdSecondary : schoolSecondary(school),
        surface: frontColor,
      ),
      appBarTheme: AppBarTheme(backgroundColor: primary, foregroundColor: contrastOn(primary), elevation: 4),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: school == null ? cdSecondary : schoolSecondary(school),
        foregroundColor: contrastOn(school == null ? cdSecondary : schoolSecondary(school)),
      ),
      dividerColor: dark ? Colors.white12 : Colors.black12,
    );
  }

  @override
  Widget section({String? title, required List<Widget> children, EdgeInsetsGeometry? padding, Widget? trailing}) {
    // cardShape: radius 8, standardElevation 6, equalMarginSlim 8
    return Card(
      color: frontColor,
      elevation: 6,
      margin: const EdgeInsets.all(8),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
      child: Padding(
        padding: padding ?? EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              // cardTitle: centered plain title
              ListTile(
                title: Center(child: Text(title, style: plain(size: 17))),
                trailing: trailing,
              ),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  PreferredSizeWidget appBar(
    BuildContext context, {
    required String title,
    School? school,
    PreferredSizeWidget? bottom,
    List<Widget>? actions,
    Widget? leading,
  }) {
    final bg = school == null ? cdPrimary : schoolPrimary(school);
    return AppBar(
      backgroundColor: bg,
      foregroundColor: contrastOn(bg),
      leading: leading,
      title: Text(title, style: bold(color: contrastOn(bg), size: 20)),
      bottom: bottom,
      actions: actions,
    );
  }
}

class ModernStyle extends AppStyle {
  const ModernStyle({bool dark = false}) : super(dark);

  @override
  UiMode get mode => UiMode.modern;
  @override
  bool get usesDrawer => false;

  @override
  Color get backColor => dark ? const Color(0xFF141416) : const Color(0xFFF6F5F1);
  @override
  Color get frontColor => dark ? const Color(0xFF222226) : Colors.white;
  @override
  Color get textColor => dark ? const Color(0xFFECECEC) : const Color(0xFF16161A);
  @override
  Color get greyText => dark ? const Color(0xFF9A9AA2) : const Color(0xFF6E6E76);

  @override
  ThemeData theme(School? school) {
    final seed = school == null ? OriginalStyle.cdPrimary : schoolPrimary(school);
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(surface: frontColor);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Ciutadella',
      scaffoldBackgroundColor: backColor,
      cardTheme: CardThemeData(
        color: frontColor,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: dark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: frontColor,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Ciutadella', fontSize: 12, color: textColor)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: backColor,
        foregroundColor: textColor,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
    );
  }

  @override
  Widget section({String? title, required List<Widget> children, EdgeInsetsGeometry? padding, Widget? trailing}) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding ?? const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        style: plain(size: 12).copyWith(letterSpacing: 1.1, fontWeight: FontWeight.w700),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  PreferredSizeWidget appBar(
    BuildContext context, {
    required String title,
    School? school,
    PreferredSizeWidget? bottom,
    List<Widget>? actions,
    Widget? leading,
  }) {
    final accent = school == null ? OriginalStyle.cdPrimary : schoolColorSensitive(school, dark: dark);
    return AppBar(
      leading: leading,
      title: Text(title, style: bold(size: 22)),
      actions: actions,
      bottom:
          bottom ??
          PreferredSize(
            preferredSize: const Size.fromHeight(3),
            child: Container(height: 3, color: accent),
          ),
    );
  }
}

/// functions/style.dart fontSizeMap: base size of each wordmark font ("0".."11").
const fontSizeMap = {
  0: 18.0,
  1: 18.0,
  2: 18.0,
  3: 18.0,
  4: 18.0,
  5: 20.0,
  6: 12.0,
  7: 18.0,
  8: 18.0,
  9: 18.0,
  10: 18.0,
  11: 18.0,
};

/// _schoolAvatar: primary-coloured circle with a white first letter in the wordmark font.
/// [white] gives _schoolAvatarWhite: white circle, letter in the primary colour (schedules, job list).
class SchoolAvatar extends StatelessWidget {
  const SchoolAvatar(this.school, {super.key, this.size = 40, this.white = false, this.eliminated = false});
  final School school;
  final double size;
  final bool white;
  final bool eliminated;

  @override
  Widget build(BuildContext context) {
    var primary = hexToColor(school.primaryColor);
    if (eliminated) primary = primary.withValues(alpha: 0.5);
    return letterAvatar(
      letter: school.school.isEmpty ? '?' : school.school[0],
      font: school.font,
      color: white ? primary : Colors.white.withValues(alpha: eliminated ? 0.8 : 1),
      background: white ? Colors.white : primary,
      size: size,
    );
  }

  static Widget letterAvatar({
    required String letter,
    required String font,
    required Color color,
    Color background = Colors.white,
    double size = 40,
  }) {
    final f = int.tryParse(font) ?? -1;
    final base = fontSizeMap[f] ?? 18.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Text(
        letter,
        style: TextStyle(
          fontFamily: f >= 0 && f <= 11 ? '$f' : 'Ciutadella',
          fontSize: base * size / 40,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// School name: bold Ciutadella like the original lists (wordmark fonts are only used in avatars).
class SchoolName extends StatelessWidget {
  const SchoolName(this.school, {super.key, this.size = 16, this.color, this.prefix});
  final School school;
  final double size;
  final Color? color;
  final String? prefix;

  @override
  Widget build(BuildContext context) => Text(
    '${prefix ?? ''}${school.school}',
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontFamily: 'Ciutadella', fontWeight: FontWeight.w700, fontSize: size, color: color),
  );
}

/// coachHairColor (functions/style.dart): hair/beard tint by age bracket.
Color coachHairColor(String hc, int age) {
  final palette = age < 55
      ? {'1': 'a08052', '2': '342417', '3': '000000'}
      : age < 65
      ? {'1': 'b5aba2', '2': '574646', '3': '2d2d2f'}
      : {'1': 'd7cfd8', '2': '7d7d7d', '3': '514f4f'};
  return hexToColor(palette[hc] ?? '000000');
}

/// Coach avatar: suit, tie, skin (`csc_SC`), hair (`hs_SCHS`) and beard (`cbs_BS`) layers.
/// [appearance] is "sc_hc_hs_bs" (writeAppearance).
class CoachAvatar extends StatelessWidget {
  const CoachAvatar(this.appearance, {super.key, this.radius = 50, this.age = 30, this.background});
  final String appearance;
  final double radius;
  final int age;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final p = appearance.split('_');
    if (p.length < 4) return CircleAvatar(radius: radius);
    final sc = p[0], hc = p[1], hs = p[2], bs = p[3];
    final tint = coachHairColor(hc, age);
    Widget layer(String asset, {Color? color}) =>
        Image.asset(asset, color: color, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox());
    return CircleAvatar(
      radius: radius,
      backgroundColor: background ?? Colors.transparent,
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            layer('assets/images/suit.png'),
            layer('assets/images/tie.png', color: Colors.grey),
            layer('assets/images/sc/csc_$sc.png'),
            layer('assets/images/hs/hs_$sc$hs.png', color: tint),
            if (bs != '0') layer('assets/images/bs/cbs_$bs.png', color: tint),
          ],
        ),
      ),
    );
  }
}

/// hairColor (functions/style.dart): player hair/beard tints.
Color playerHairColor(String hc) =>
    hexToColor(const {'1': 'a08052', '2': '7e4028', '3': '342417', '4': '000000'}[hc] ?? '000000');

/// _playerAvatar: jersey (primary), collar (secondary), skin, hair, beard, jersey number (font "1").
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.appearance,
    required this.jersey,
    required this.school,
    this.scale = 1.0,
    this.background,
    this.primaryHex,
    this.secondaryHex,
  });

  /// A recruit (jersey in his high school's colour, white collar).
  const PlayerAvatar.recruit({
    super.key,
    required this.appearance,
    required this.jersey,
    required String color,
    this.scale = 1.0,
    this.background,
  }) : school = null,
       primaryHex = color,
       secondaryHex = 'FFFFFF';
  final String appearance;
  final String jersey;
  final School? school;
  final String? primaryHex, secondaryHex;
  final double scale;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final p = appearance.split('_');
    final radius = 20.0 * scale;
    if (p.length < 4) return CircleAvatar(radius: radius, backgroundColor: background);
    final sc = p[0], hc = p[1], hs = p[2], bs = p[3];
    Widget layer(String asset, {Color? color}) =>
        Image.asset(asset, color: color, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox());
    return CircleAvatar(
      radius: radius,
      backgroundColor: background ?? Colors.transparent,
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.center,
          children: [
            layer('assets/images/jersey.png', color: hexToColor(primaryHex ?? school!.primaryColor)),
            layer('assets/images/collar_wide.png', color: hexToColor(secondaryHex ?? school!.secondaryColor)),
            layer('assets/images/sc/sc_$sc.png'),
            layer('assets/images/hs/hs_$sc$hs.png', color: playerHairColor(hc)),
            if (bs != '0') layer('assets/images/bs/bs_1$bs.png', color: playerHairColor(hc)),
            // jerseyAvatar: number in font "1", 10*scale, 33*scale from the top
            Padding(
              padding: EdgeInsets.only(top: 33.0 * scale),
              child: Align(
                alignment: Alignment.topCenter,
                child: Text(
                  jersey,
                  style: TextStyle(
                    fontFamily: '1',
                    fontSize: 10.0 * scale,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ScaffoldOverlay: dims the page and shows the one-time "It's time to ..." tutorial card.
class TutorialOverlay extends StatelessWidget {
  const TutorialOverlay({
    super.key,
    required this.show,
    required this.title,
    required this.body,
    required this.onOk,
    required this.child,
  });
  final bool show;
  final String title, body;
  final VoidCallback onOk;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (show)
          Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.82),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Ciutadella',
                              fontWeight: FontWeight.w700,
                              fontSize: 24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            body,
                            style: const TextStyle(fontFamily: 'Ciutadella', fontSize: 16, color: Colors.white70),
                          ),
                        ),
                        const SizedBox(height: 20),
                        TextButton(
                          onPressed: onOk,
                          child: const Text(
                            'OK',
                            style: TextStyle(
                              fontFamily: 'Ciutadella',
                              fontWeight: FontWeight.w700,
                              fontSize: 24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
