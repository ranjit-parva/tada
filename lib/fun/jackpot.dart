import 'dart:math' as math;

/// Decides which completions get the rare, bigger celebration: the jackpot.
///
/// Each eligible completion wins with probability [chance]. Two jackpots are always at
/// least [minGap] ordinary completions apart, and one is guaranteed by the [guaranteeBy]th
/// completion since the last (or since the start). With the defaults (1 in 15, gap 8,
/// guaranteed by 30) about 1 completion in 20 is a jackpot, and the first can come at the
/// 9th. Pass a seeded [math.Random] for repeatable tests.
class JackpotRoller {
  JackpotRoller({
    this.chance = 1 / 15,
    this.minGap = 8,
    this.guaranteeBy = 30,
    math.Random? random,
  }) : _random = random ?? math.Random();

  /// The odds of an eligible completion winning.
  double chance;

  /// Ordinary completions required between two jackpots.
  int minGap;

  /// A jackpot is guaranteed at this many completions since the last one.
  int guaranteeBy;

  final math.Random _random;
  int _since = 0;
  bool _forced = false;

  /// Completions since the last jackpot (or the start).
  int get sinceLast => _since;

  /// Makes the next [roll] a jackpot, whatever the odds (for the playground and demos).
  void forceNext() => _forced = true;

  /// Rolls for one completion; true means jackpot.
  bool roll() {
    _since++;
    // Always draw, so a seed gives the same sequence whatever the gap rules decide.
    final draw = _random.nextDouble();
    final win =
        _forced || _since >= guaranteeBy || (_since > minGap && draw < chance);
    if (win) {
      _since = 0;
      _forced = false;
    }
    return win;
  }
}
