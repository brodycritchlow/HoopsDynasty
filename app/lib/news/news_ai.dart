import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import 'recap_facts.dart';

enum AiAvailability {
  available,
  deviceNotEligible,
  appleIntelligenceNotEnabled,
  modelNotReady,
  osTooOld,
  unsupportedPlatform,
  unavailable,
}

extension AiAvailabilityText on AiAvailability {
  String get message => switch (this) {
    AiAvailability.available => 'Written on-device by Apple Intelligence',
    AiAvailability.deviceNotEligible => 'This device does not support Apple Intelligence',
    AiAvailability.appleIntelligenceNotEnabled => 'Turn on Apple Intelligence in Settings to enable',
    AiAvailability.modelNotReady => 'Apple Intelligence is still downloading',
    AiAvailability.osTooOld => 'Requires iOS 26 or later',
    AiAvailability.unsupportedPlatform => 'Not available on this platform yet',
    AiAvailability.unavailable => 'Apple Intelligence is unavailable',
  };
}

enum RecapSource { ai, template }

class Recap {
  const Recap(this.headline, this.lede, this.stats, this.source);
  final String headline, lede, stats;
  final RecapSource source;
}

/// Enhanced News: the on-device model (Apple Foundation Models on iOS) writes the headline and lede;
/// stats always come from the code ([RecapFacts.statLine]). Falls back to [RecapFacts.templateStory].
class NewsAi {
  NewsAi({MethodChannel? channel, bool? isIOS})
    : _channel = channel ?? const MethodChannel('campus_dynasty/news_ai'),
      _isIOS = isIOS ?? Platform.isIOS;

  final MethodChannel _channel;
  final bool _isIOS;

  /// Longest wait for one model attempt (stories usually take 1-3 s once the model is warm).
  static const attemptTimeout = Duration(seconds: 20);

  /// Loads the on-device model ahead of the first story (LanguageModelSession.prewarm).
  Future<void> prewarm() async {
    if (await availability() != AiAvailability.available) return;
    try {
      await _channel.invokeMethod<void>('prewarm');
    } on PlatformException {
      // best effort
    } on MissingPluginException {
      // best effort
    }
  }

  AiAvailability? _availability;

  Future<AiAvailability> availability({bool refresh = false}) async {
    if (!_isIOS) return AiAvailability.unsupportedPlatform;
    if (_availability != null && !refresh) return _availability!;
    try {
      final s = await _channel.invokeMethod<String>('availability');
      _availability = AiAvailability.values.firstWhere((a) => a.name == s, orElse: () => AiAvailability.unavailable);
    } on MissingPluginException {
      _availability = AiAvailability.unsupportedPlatform;
    } on PlatformException {
      _availability = AiAvailability.unavailable;
    }
    return _availability!;
  }

  /// Up to three AI attempts; output that fails [RecapFacts.isFaithful] falls back to the template.
  Future<Recap> recap(RecapFacts facts, {bool enabled = true}) async {
    final stats = facts.statLine();
    if (enabled && await availability() == AiAvailability.available) {
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          // a slow attempt is abandoned so a story never keeps the reader waiting long
          final out = await _channel
              .invokeMapMethod<String, String>('recap', {
                'instructions': facts.instructions,
                'facts': facts.toPrompt(),
                'kind': facts.kind,
              })
              .timeout(attemptTimeout);
          final h = (out?['headline'] ?? '').trim().replaceAll(RegExp(r'[.]$'), '');
          final l = (out?['lede'] ?? '').trim();
          if (h.isNotEmpty && l.isNotEmpty && facts.isFaithfulRecap(h, l)) return Recap(h, l, stats, RecapSource.ai);
        } on PlatformException {
          break;
        } on TimeoutException {
          break; // the model is still busy with that request; retrying would only queue behind it
        }
      }
    }
    final t = facts.templateStory();
    return Recap(t.headline, t.lede, stats, RecapSource.template);
  }
}
