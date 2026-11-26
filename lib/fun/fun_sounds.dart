import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sound_backend_io.dart'
    if (dart.library.js_interop) 'sound_backend_web.dart';

/// The celebration sounds, rendered by `tool/make_sounds.py` into `assets/sounds/`.
enum FunSound {
  /// Finger down on a check box.
  tick,

  /// The check's tactile pop.
  pop,

  /// The reward chime; its `step` (1..8) is the combo step, rising in pitch.
  chime,

  /// A task unticked.
  undo,

  /// The day's first completion lights the streak.
  streak,

  /// The rare jackpot.
  jackpot,

  /// A list cleared: the "ta-da!".
  cleared,
}

/// Plays [FunSound]s. Fire and forget: never throws, never waits.
abstract class FunSounds {
  /// Plays [sound] at [volume] (0..1); [step] picks the chime's pitch.
  void play(FunSound sound, {int step = 1, double volume = 1});

  /// Starts loading every sound, so the first plays without delay.
  void preload() {}

  /// Frees players and buffers.
  void dispose() {}
}

/// Plays nothing.
class SilentFunSounds extends FunSounds {
  @override
  void play(FunSound sound, {int step = 1, double volume = 1}) {}
}

/// Plays the sound files: Web Audio in the browser, low-latency `audioplayers` on Android.
class AssetFunSounds extends FunSounds {
  /// How many chime steps exist (`chime_1.wav` to `chime_8.wav`).
  static const int chimeSteps = 8;

  final SoundBackend _backend = SoundBackend();
  bool _preloaded = false;

  /// The asset path of [sound] at [step].
  static String assetFor(FunSound sound, {int step = 1}) =>
      sound == FunSound.chime
      ? 'assets/sounds/chime_${step.clamp(1, chimeSteps)}.wav'
      : 'assets/sounds/${sound.name}.wav';

  /// Every sound file.
  static List<String> get allAssets => [
    for (final sound in FunSound.values)
      if (sound == FunSound.chime)
        for (var step = 1; step <= chimeSteps; step++)
          assetFor(sound, step: step)
      else
        assetFor(sound),
  ];

  @override
  void preload() {
    if (_preloaded) return;
    _preloaded = true;
    for (final asset in allAssets) {
      final short =
          asset.contains('chime') ||
          asset.endsWith('tick.wav') ||
          asset.endsWith('pop.wav');
      _backend.load(asset, voices: short ? 2 : 1).ignore();
    }
  }

  @override
  void play(FunSound sound, {int step = 1, double volume = 1}) {
    if (volume <= 0) return;
    try {
      _backend.play(assetFor(sound, step: step), volume.clamp(0.0, 1.0));
    } catch (_) {
      // Fire and forget.
    }
  }

  @override
  void dispose() => _backend.dispose();
}

/// The sound player. Tests override it with a silent or recording one.
final funSoundsProvider = Provider<FunSounds>((ref) {
  final sounds = AssetFunSounds();
  ref.onDispose(sounds.dispose);
  return sounds;
});
