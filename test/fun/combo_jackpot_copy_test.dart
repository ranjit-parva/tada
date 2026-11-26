import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tada/fun/combo.dart';
import 'package:tada/fun/copy_deck.dart';
import 'package:tada/fun/jackpot.dart';

void main() {
  group('ComboTracker', () {
    late Duration now;
    late ComboTracker combo;

    setUp(() {
      now = Duration.zero;
      combo = ComboTracker(clock: () => now);
    });

    void wait(int ms) => now += Duration(milliseconds: ms);

    test('quick completions raise the step, a slow one starts over', () {
      expect(combo.hit(), 1);
      wait(1000);
      expect(combo.hit(), 2);
      wait(2999);
      expect(combo.hit(), 3);
      wait(3001);
      expect(combo.hit(), 1);
    });

    test('the step stops at maxStep', () {
      for (var i = 0; i < 12; i++) {
        combo.hit();
        wait(200);
      }
      expect(combo.step, 8);
    });

    test('undo takes a hit back, so a quick re-tick keeps the combo', () {
      combo.hit();
      wait(500);
      expect(combo.hit(), 2);
      combo.undo();
      wait(500);
      expect(combo.hit(), 2);
    });

    test('remaining drains over the window', () {
      expect(combo.remaining, Duration.zero);
      combo.hit();
      wait(1000);
      expect(combo.remaining, const Duration(seconds: 2));
      expect(combo.isLive, isTrue);
      wait(2500);
      expect(combo.remaining, Duration.zero);
      expect(combo.isLive, isFalse);
    });
  });

  group('JackpotRoller', () {
    List<int> jackpotTicks(JackpotRoller roller, int ticks) => [
      for (var i = 1; i <= ticks; i++)
        if (roller.roll()) i,
    ];

    test('about 1 in 20 overall with the default rules, for a seed', () {
      final hits = jackpotTicks(JackpotRoller(random: math.Random(7)), 20000);
      final rate = hits.length / 20000;
      expect(rate, inInclusiveRange(1 / 23, 1 / 17));
    });

    test('never twice within the gap, never more than 30 apart', () {
      final hits = jackpotTicks(JackpotRoller(random: math.Random(42)), 5000);
      var last = 0;
      for (final tick in hits) {
        expect(tick - last, greaterThan(8));
        expect(tick - last, lessThanOrEqualTo(30));
        last = tick;
      }
    });

    test('plain odds are 1 in 15 without the gap and guarantee', () {
      final roller = JackpotRoller(
        minGap: 0,
        guaranteeBy: 1 << 30,
        random: math.Random(3),
      );
      final rate = jackpotTicks(roller, 30000).length / 30000;
      expect(rate, closeTo(1 / 15, 0.006));
    });

    test('the same seed gives the same jackpots', () {
      expect(
        jackpotTicks(JackpotRoller(random: math.Random(9)), 500),
        jackpotTicks(JackpotRoller(random: math.Random(9)), 500),
      );
    });

    test('forceNext makes the next roll a jackpot, once', () {
      final roller = JackpotRoller(random: math.Random(1))..forceNext();
      expect(roller.roll(), isTrue);
      expect(roller.sinceLast, 0);
      expect(roller.roll(), isFalse);
    });
  });

  group('CopyDeck', () {
    test('never repeats a line back to back, even across rounds', () {
      final deck = CopyDeck(['a', 'b', 'c', 'd'], random: math.Random(5));
      String? last;
      for (var i = 0; i < 2000; i++) {
        final line = deck.next();
        expect(line, isNot(last));
        last = line;
      }
    });

    test('every line comes up once per round', () {
      final lines = ['Done!', 'Nice.', 'One less.', 'Handled.', 'Boom.'];
      final deck = CopyDeck(lines, random: math.Random(11));
      for (var round = 0; round < 50; round++) {
        expect({
          for (var i = 0; i < lines.length; i++) deck.next(),
        }, lines.toSet());
      }
    });

    test('a single line simply repeats', () {
      final deck = CopyDeck(['Only']);
      expect([deck.next(), deck.next()], ['Only', 'Only']);
    });
  });
}
