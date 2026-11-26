import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';

import 'wav.dart';

/// Plays the sound files through the Web Audio API: each file is decoded once into an
/// AudioBuffer and every play is a fresh buffer source, so sounds start at once and
/// overlap freely. Stays quiet until the page has had a user gesture, as browsers require.
class SoundBackend {
  _AudioContext? _context;
  final Map<String, Future<void>> _loads = {};
  final Map<String, WavData> _wavs = {};
  final Map<String, _AudioBuffer> _buffers = {};
  final Stopwatch _clock = Stopwatch()..start();

  /// Loads and decodes [asset] (a path such as `assets/sounds/pop.wav`).
  Future<void> load(String asset, {int voices = 2}) =>
      _loads[asset] ??= _load(asset);

  Future<void> _load(String asset) async {
    _wavs[asset] = decodeWav(await rootBundle.load(asset));
  }

  /// Plays [asset] at [volume] (0..1). A sound still loading plays if it arrives quickly.
  void play(String asset, double volume) {
    if (_wavs.containsKey(asset)) {
      _start(asset, volume);
      return;
    }
    final asked = _clock.elapsedMilliseconds;
    load(asset).then((_) {
      if (_clock.elapsedMilliseconds - asked < 250) _start(asset, volume);
    }, onError: (Object _) {});
  }

  void _start(String asset, double volume) {
    try {
      // Before any user gesture the browser refuses to play and only logs warnings.
      final activation = _navigator.userActivation;
      if (activation != null && !activation.hasBeenActive) return;
      final context = _context ??= _AudioContext();
      if (context.state == 'suspended') context.resume().toDart.ignore();
      final buffer = _buffers[asset] ??= _toBuffer(context, _wavs[asset]!);
      final source = context.createBufferSource()..buffer = buffer;
      final gain = context.createGain();
      gain.gain.value = volume;
      source.connect(gain);
      gain.connect(context.destination);
      source.start();
    } catch (_) {
      // Fire and forget.
    }
  }

  static _AudioBuffer _toBuffer(_AudioContext context, WavData wav) {
    final buffer = context.createBuffer(1, wav.samples.length, wav.sampleRate);
    buffer.copyToChannel(wav.samples.toJS, 0);
    return buffer;
  }

  /// Closes the audio context.
  void dispose() {
    _context?.close().toDart.ignore();
    _context = null;
    _buffers.clear();
  }
}

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external _AudioContext();
  external String get state;
  external JSPromise<JSAny?> resume();
  external JSPromise<JSAny?> close();
  external _AudioNode get destination;
  external _AudioBuffer createBuffer(
    int numberOfChannels,
    int length,
    num sampleRate,
  );
  external _AudioBufferSourceNode createBufferSource();
  external _GainNode createGain();
}

extension type _AudioBuffer._(JSObject _) implements JSObject {
  external void copyToChannel(JSFloat32Array source, int channelNumber);
}

extension type _AudioNode._(JSObject _) implements JSObject {
  external JSAny? connect(_AudioNode destination);
}

extension type _AudioBufferSourceNode._(JSObject _) implements _AudioNode {
  external set buffer(_AudioBuffer? value);
  external void start();
}

extension type _GainNode._(JSObject _) implements _AudioNode {
  external _AudioParam get gain;
}

extension type _AudioParam._(JSObject _) implements JSObject {
  external set value(num value);
}

@JS('navigator')
external _Navigator get _navigator;

extension type _Navigator._(JSObject _) implements JSObject {
  external _UserActivation? get userActivation;
}

extension type _UserActivation._(JSObject _) implements JSObject {
  external bool get hasBeenActive;
}
