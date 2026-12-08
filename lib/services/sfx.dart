import 'package:audioplayers/audioplayers.dart';

/// Sound service interface so tests can run without platform plugins
/// (the game code never sees the difference - QA: no crashes, no sounds).
abstract class SfxService {
  bool get enabled;
  set enabled(bool value);
  Future<void> play(String name, {double rate});
  Future<void> playUi(String name, {double rate});
  Future<void> playLong(String name);
  void dispose();
}

/// No-op implementation for tests and as a silent fallback.
class NoopSfx implements SfxService {
  @override
  bool enabled = true;
  @override
  Future<void> play(String name, {double rate = 1.0}) async {}
  @override
  Future<void> playUi(String name, {double rate = 1.0}) async {}
  @override
  Future<void> playLong(String name) async {}
  @override
  void dispose() {}
}

/// Retro SFX player. All sounds are tiny generated WAVs shipped in
/// assets/sfx (original audio - no third-party assets). Failures are
/// silent: no sound is better than a crash.
class Sfx implements SfxService {
  final AudioPlayer _player = AudioPlayer();
  final AudioPlayer _uiPlayer = AudioPlayer();
  final AudioPlayer _loopPlayer = AudioPlayer();

  @override
  bool enabled = true;

  /// One-shot blip. [rate] raises the pitch (combo ladder: each
  /// consecutive hit raises pitch one step, spec 10.2).
  @override
  Future<void> play(String name, {double rate = 1.0}) async {
    if (!enabled) return;
    try {
      await _player.stop();
      await _player.setPlaybackRate(rate);
      await _player.play(AssetSource('sfx/$name.wav'));
    } catch (_) {}
  }

  /// Independent channel for UI sounds (does not cut game blips).
  @override
  Future<void> playUi(String name, {double rate = 1.0}) async {
    if (!enabled) return;
    try {
      await _uiPlayer.stop();
      await _uiPlayer.setPlaybackRate(rate);
      await _uiPlayer.play(AssetSource('sfx/$name.wav'));
    } catch (_) {}
  }

  /// Long sounds (win / lose fanfares) can overlap the blip channel.
  @override
  Future<void> playLong(String name) async {
    if (!enabled) return;
    try {
      await _loopPlayer.play(AssetSource('sfx/$name.wav'));
    } catch (_) {}
  }

  @override
  void dispose() {
    _player.dispose();
    _uiPlayer.dispose();
    _loopPlayer.dispose();
  }
}
