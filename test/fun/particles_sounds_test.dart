import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tada/fun/fun_sounds.dart';
import 'package:tada/fun/particles.dart';
import 'package:tada/fun/wav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ParticleSystem', () {
    test('a burst lives out its life and is gone', () {
      final system = ParticleSystem(random: math.Random(1));
      expect(system.emit(const BurstSpec(), origin: Offset.zero), 38);
      for (var i = 0; i < 60; i++) {
        system.update(1 / 60);
      }
      expect(system.particles, isNotEmpty);
      for (var i = 0; i < 60; i++) {
        system.update(1 / 60);
      }
      expect(system.isEmpty, isTrue);
    });

    test('stays under the cap by retiring the oldest', () {
      final system = ParticleSystem(maxParticles: 50, random: math.Random(2));
      system.emit(const BurstSpec(count: 40), origin: Offset.zero);
      final firstOfSecondBurst = system.particles.length;
      system.emit(const BurstSpec(count: 40), origin: const Offset(100, 0));
      expect(system.particles.length, 50);
      expect(firstOfSecondBurst, 40);
      // The 30 oldest went; the newest 40 are all from the second burst.
      expect(system.particles.where((p) => p.x > 50).length, 40);
    });

    test('gravity pulls particles down, drag slows them', () {
      final system = ParticleSystem(random: math.Random(3));
      system.emit(
        const BurstSpec(
          count: 1,
          shapes: {ParticleShape.dot: 1},
          speed: (0.0, 0.0),
          emitRadius: 0,
        ),
        origin: Offset.zero,
      );
      for (var i = 0; i < 30; i++) {
        system.update(1 / 60);
      }
      final p = system.particles.single;
      expect(p.y, greaterThan(20));
      expect(p.vy, lessThan(900 * 0.5)); // slower than free fall
    });

    test('paints every shape, emoji included', () {
      final system = ParticleSystem(random: math.Random(4));
      final emoji = EmojiCache();
      addTearDown(emoji.dispose);
      system.emit(
        BurstSpec(
          count: 60,
          shapes: {for (final shape in ParticleShape.values) shape: 1},
          emoji: const ['✨'],
        ),
        origin: const Offset(100, 100),
        emoji: emoji,
        devicePixelRatio: 2,
      );
      system.update(0.1);
      final recorder = ui.PictureRecorder();
      system.paint(Canvas(recorder));
      recorder.endRecording().dispose();
      expect(
        system.particles.map((p) => p.shape).toSet(),
        containsAll([ParticleShape.confetti, ParticleShape.spark]),
      );
    });

    test('a staggered burst waits, then appears', () {
      final system = ParticleSystem(random: math.Random(6));
      system.emit(
        const BurstSpec(
          count: 1,
          shapes: {ParticleShape.blob: 1},
          delay: (0.3, 0.3),
        ),
        origin: const Offset(50, 50),
      );
      final blob = system.particles.single;
      final x = blob.x;
      system.update(0.2);
      expect(blob.isWaiting, isTrue);
      expect(blob.x, x);
      system.update(0.2);
      expect(blob.isWaiting, isFalse);
    });

    test('twinkles grow and shrink in place', () {
      final system = ParticleSystem(random: math.Random(5));
      system.emit(
        const BurstSpec(
          count: 1,
          shapes: {ParticleShape.star: 1},
          twinkle: true,
          life: (1.0, 1.0),
        ),
        origin: Offset.zero,
      );
      final star = system.particles.single;
      expect(star.scale, closeTo(0, 0.01));
      system.update(0.5);
      expect(star.scale, closeTo(1, 0.01));
    });
  });

  group('sounds', () {
    test('every sound file exists and decodes', () {
      for (final asset in AssetFunSounds.allAssets) {
        final bytes = File(asset).readAsBytesSync();
        final wav = decodeWav(ByteData.sublistView(bytes));
        expect(wav.sampleRate, 44100, reason: asset);
        expect(
          wav.duration,
          lessThan(const Duration(seconds: 2)),
          reason: asset,
        );
        final peak = wav.samples.fold<double>(
          0,
          (m, s) => math.max(m, s.abs()),
        );
        // Never loud: peaks at -12 dBFS or below.
        expect(peak, lessThanOrEqualTo(0.26), reason: asset);
        expect(peak, greaterThan(0.01), reason: asset);
      }
    });

    test('pop steps map to their files and clamp', () {
      expect(
        AssetFunSounds.assetFor(FunSound.pop, step: 3),
        'assets/sounds/pop_3.wav',
      );
      expect(
        AssetFunSounds.assetFor(FunSound.pop, step: 12),
        'assets/sounds/pop_8.wav',
      );
      expect(
        AssetFunSounds.assetFor(FunSound.squish),
        'assets/sounds/squish.wav',
      );
    });

    test('decodeWav reads 16-bit PCM and rejects the rest', () {
      final data = ByteData(48);
      void tag(int at, String s) {
        for (var i = 0; i < 4; i++) {
          data.setUint8(at + i, s.codeUnitAt(i));
        }
      }

      tag(0, 'RIFF');
      data.setUint32(4, 40, Endian.little);
      tag(8, 'WAVE');
      tag(12, 'fmt ');
      data.setUint32(16, 16, Endian.little);
      data.setUint16(20, 1, Endian.little); // PCM
      data.setUint16(22, 1, Endian.little); // mono
      data.setUint32(24, 8000, Endian.little);
      data.setUint32(28, 16000, Endian.little);
      data.setUint16(32, 2, Endian.little);
      data.setUint16(34, 16, Endian.little);
      tag(36, 'data');
      data.setUint32(40, 4, Endian.little);
      data.setInt16(44, 16384, Endian.little);
      data.setInt16(46, -32768, Endian.little);
      final wav = decodeWav(data);
      expect(wav.sampleRate, 8000);
      expect(wav.samples, [0.5, -1.0]);
      expect(() => decodeWav(ByteData(8)), throwsFormatException);
    });
  });
}
