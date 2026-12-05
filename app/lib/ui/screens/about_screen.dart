import 'package:material_ui/material_ui.dart';

import '../app_state.dart';

/// About: the horizontal logo, the blurb and the version.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const version = '0.8.33';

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
        title: Text('About', style: style.plain(color: style.textColor, size: 22)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Image.asset('assets/images/cdblueh.png', fit: BoxFit.contain, height: 90),
          const SizedBox(height: 16),
          style.section(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Campus Dynasty is a realistic college basketball simulation game inspired by fans everywhere.',
                  style: style.plain(color: style.textColor, size: 16),
                ),
              ),
            ],
          ),
          style.section(children: [style.statRow('Version', version)]),
        ],
      ),
    );
  }
}
