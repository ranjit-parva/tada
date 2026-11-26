import 'dart:math' as math;

/// Hands out lines of micro-copy at random: every line once per round (a shuffle bag), and
/// never the same line twice in a row, not even across rounds.
class CopyDeck {
  /// [lines] must not be empty; a single line simply repeats.
  CopyDeck(List<String> lines, {math.Random? random})
    : assert(lines.isNotEmpty, 'CopyDeck needs at least one line'),
      _lines = List.unmodifiable(lines),
      _random = random ?? math.Random();

  final List<String> _lines;
  final math.Random _random;
  final List<String> _bag = [];
  String? _last;

  /// The lines this deck draws from.
  List<String> get lines => _lines;

  /// The next line.
  String next() {
    if (_lines.length == 1) return _last = _lines.first;
    if (_bag.isEmpty) {
      _bag
        ..addAll(_lines)
        ..shuffle(_random);
      // The bag is drawn from the end: keep the last line of the previous round away from it.
      if (_bag.last == _last) {
        final swap = _random.nextInt(_bag.length - 1);
        _bag[_bag.length - 1] = _bag[swap];
        _bag[swap] = _last!;
      }
    }
    return _last = _bag.removeLast();
  }
}
