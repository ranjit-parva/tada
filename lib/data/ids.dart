import 'dart:math';

/// Makes record ids without a package: the time in base 36, then four random base-36
/// characters, for example `0mhx3k2v1c0a9fq`.
///
/// Ids from one generator sort in the order they were made (the time part never repeats
/// or goes backwards), and the random part keeps ids from different devices apart, which
/// matters once lists are imported or synced.
class IdGenerator {
  IdGenerator({Random? random}) : _random = random ?? Random();

  final Random _random;
  int _lastMicros = 0;

  /// A new id stamped with [now].
  String next(DateTime now) {
    var micros = now.microsecondsSinceEpoch;
    if (micros <= _lastMicros) micros = _lastMicros + 1;
    _lastMicros = micros;
    final buffer = StringBuffer(micros.toRadixString(36).padLeft(11, '0'));
    for (var i = 0; i < 4; i++) {
      buffer.write(_random.nextInt(36).toRadixString(36));
    }
    return buffer.toString();
  }
}
