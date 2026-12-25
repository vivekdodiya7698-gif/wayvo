import 'package:flutter/services.dart';

/// Plays the bundled local DEMO siren (`assets/audio/demo_siren.wav`) offline
/// via native platform audio (`MediaPlayer` on Android, `AVAudioPlayer` on iOS).
///
/// Strictly for DEMO / TEST MODE inside Weather Alert Testing — never triggers
/// real emergency notifications or backend alerts.
class DemoSirenService {
  DemoSirenService._();
  static final DemoSirenService instance = DemoSirenService._();

  static const MethodChannel _channel =
      MethodChannel('com.smarttourguide/demo_siren');

  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  Future<bool> startSiren() async {
    try {
      final ok = await _channel.invokeMethod<bool>('startSiren');
      _isPlaying = ok ?? false;
      return _isPlaying;
    } on MissingPluginException {
      // Safe fallback for widget tests / unsupported platforms.
      _isPlaying = true;
      return false;
    } on PlatformException {
      _isPlaying = false;
      return false;
    }
  }

  Future<void> stopSiren() async {
    try {
      await _channel.invokeMethod<bool>('stopSiren');
    } on MissingPluginException {
      // Ignore in widget tests / unsupported platforms.
    } on PlatformException {
      // Ignore safely.
    } finally {
      _isPlaying = false;
    }
  }
}
