import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Optional spoken turn-by-turn navigation guidance using flutter_tts.
class VoiceGuidanceService {
  VoiceGuidanceService._();
  static final VoiceGuidanceService instance = VoiceGuidanceService._();

  FlutterTts? _tts;
  bool _initialized = false;
  String? _lastSpokenPrompt;
  String? _lastSpokenKey;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _tts ??= FlutterTts();
      await _tts!.setLanguage('en-US');
      await _tts!.setSpeechRate(0.5);
      await _tts!.setPitch(1.0);
    } catch (_) {
      // Headless / test environment fallback.
    }
  }

  Future<void> speak(
    String prompt, {
    bool enabled = true,
    String? dedupeKey,
  }) async {
    if (!enabled) return;
    final clean = prompt.trim();
    if (clean.isEmpty) return;
    if (dedupeKey != null && dedupeKey == _lastSpokenKey) return;
    if (dedupeKey == null && clean == _lastSpokenPrompt) return;
    _lastSpokenPrompt = clean;
    _lastSpokenKey = dedupeKey;
    await _ensureInit();
    try {
      await _tts?.stop();
      await _tts?.speak(clean);
    } catch (_) {
      // Safe no-op in tests.
    }
  }

  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  void resetSession() {
    _lastSpokenPrompt = null;
    _lastSpokenKey = null;
  }
}

class VoiceNavigationEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setEnabled(bool enabled) => state = enabled;
  void toggle() => state = !state;
}

final voiceNavigationEnabledProvider =
    NotifierProvider<VoiceNavigationEnabledNotifier, bool>(
  VoiceNavigationEnabledNotifier.new,
);

final voiceGuidanceServiceProvider = Provider<VoiceGuidanceService>(
  (ref) => VoiceGuidanceService.instance,
);
