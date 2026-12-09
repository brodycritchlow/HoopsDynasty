import 'package:material_ui/material_ui.dart';

import '../../util/app_log.dart';
import '../app_state.dart';

/// About: the blurb and the version (the original logo was removed).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static String get version => appVersion.split('+').first;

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
          const SizedBox(height: 16),
          style.section(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Hoops Dynasty is a realistic college basketball simulation game inspired by fans everywhere.',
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
