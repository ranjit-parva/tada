import 'dart:async';
import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';

/// Plays the sound files with `audioplayers` in low-latency mode (Android's SoundPool),
/// preloaded, a couple of voices per sound so quick ticks overlap. Silent under
/// `flutter test`, which has no audio plugins.
class SoundBackend {
  SoundBackend() : _enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  final bool _enabled;
  final Map<String, Future<void>> _loads = {};
  final Map<String, List<AudioPlayer>> _players = {};
  final Map<String, int> _next = {};

  // UI sounds: no audio focus (his music keeps playing), the system stream (follows
  // silent mode), mixed with other apps on iOS.
  static final AudioContext _context = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  /// Loads [asset] (a path such as `assets/sounds/pop.wav`) with [voices] players.
  Future<void> load(String asset, {int voices = 2}) =>
      _loads[asset] ??= _load(asset, voices);

  Future<void> _load(String asset, int voices) async {
    if (!_enabled) return;
    final players = <AudioPlayer>[];
    for (var i = 0; i < voices; i++) {
      final player = AudioPlayer();
      await player.setAudioContext(_context);
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setReleaseMode(ReleaseMode.stop);
      // AssetSource paths are relative to `assets/`.
      await player.setSource(AssetSource(asset.replaceFirst('assets/', '')));
      players.add(player);
    }
    _players[asset] = players;
  }

  /// Plays [asset] at [volume] (0..1), loading it first if needed.
  void play(String asset, double volume) {
    if (!_enabled) return;
    final players = _players[asset];
    if (players == null || players.isEmpty) {
      load(asset).then((_) => play(asset, volume), onError: (Object _) {});
      return;
    }
    final i = (_next[asset] ?? 0) % players.length;
    _next[asset] = i + 1;
    final player = players[i];
    unawaited(() async {
      try {
        // Low-latency players only start a new stream after a stop.
        await player.stop();
        await player.setVolume(volume);
        await player.resume();
      } catch (_) {
        // Fire and forget.
      }
    }());
  }

  /// Releases the players.
  void dispose() {
    for (final players in _players.values) {
      for (final player in players) {
        player.dispose().ignore();
      }
    }
    _players.clear();
    _loads.clear();
  }
}
