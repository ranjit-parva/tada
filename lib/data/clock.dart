import 'local_date.dart';

/// Tells the time. The app uses [SystemClock]; tests pass a [FakeClock].
abstract class Clock {
  const Clock();

  /// The current local time.
  DateTime now();

  /// Today's local calendar date.
  LocalDate today() => LocalDate.fromDateTime(now());
}

/// The device's clock.
class SystemClock extends Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// A clock that only moves when told to: for tests and previews.
class FakeClock extends Clock {
  FakeClock(this.time);

  /// What [now] returns; assign it to jump in time.
  DateTime time;

  @override
  DateTime now() => time;

  /// Moves the clock forward by [duration].
  void advance(Duration duration) => time = time.add(duration);
}
