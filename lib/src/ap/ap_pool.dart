import 'dart:math' as math;

/// {@template ap_pool}
/// A pool of AP that recovers lazily (COMBAT-01, COMBAT-02, stack
/// decision 1).
///
/// It keeps its [value] at [updatedAt], its last update. AP at a later time
/// is `min(max, value + seconds since / recoveryDelayS)`: nothing runs per
/// tick (decision 238). It recovers whatever its owner does, stored or not
/// (HQ-34). A unit and the HQ each have one.
///
/// All the AP recovery math is here: [recoveredIn] and [timeToRecover] are
/// the two directions of the rate.
///
/// Times are battle times: the time elapsed since the battle started.
/// {@endtemplate}
final class ApPool {
  /// {@macro ap_pool}
  ///
  /// Throws an [ArgumentError] unless `max` is positive, `recoveryDelayS` is
  /// at least 1 and `value` is within `[0, max]`.
  new({
    required this.max,
    required this.recoveryDelayS,
    required this.value,
    required this.updatedAt,
  }) {
    if (max <= 0) throw ArgumentError.value(max, 'max', 'must be positive');
    if (recoveryDelayS < 1) {
      throw ArgumentError.value(
        recoveryDelayS,
        'recoveryDelayS',
        'must be positive: AP always recover (COMBAT-02)',
      );
    }
    if (value < 0 || value > max) {
      throw ArgumentError.value(value, 'value', 'must be within [0, $max]');
    }
  }

  /// A full pool at [at], as every battle starts (decision 83).
  factory full({
    required double max,
    required int recoveryDelayS,
    required Duration at,
  }) => ApPool(
    max: max,
    recoveryDelayS: recoveryDelayS,
    value: max,
    updatedAt: at,
  );

  /// A pool of a unit arriving on the field at [at] with [ap], at most
  /// [max]: a bought unit (`purchase.arrival_ap`, ECO-07, decision 256).
  ///
  /// Throws an [ArgumentError] for a negative [ap].
  factory arriving({
    required double max,
    required int recoveryDelayS,
    required double ap,
    required Duration at,
  }) => ApPool(
    max: max,
    recoveryDelayS: recoveryDelayS,
    value: math.min(ap, max),
    updatedAt: at,
  );

  /// The AP maximum (`ap_max`, decision 167).
  final double max;

  /// Seconds to recover one AP (`battle.yaml` `ap.recovery_delay_s`,
  /// decision 238).
  final int recoveryDelayS;

  /// AP at [updatedAt].
  final double value;

  /// The battle time of the last update.
  final Duration updatedAt;

  /// AP at battle time [time] (COMBAT-02).
  ///
  /// Before [updatedAt] (a pool saved in the future, as moves dated it
  /// before decision 245), it is what the pool can spare then without
  /// taking from that payment: never below 0.
  double apAt(Duration time) {
    if (time < updatedAt) {
      return math.max(0, value - recoveredIn(updatedAt - time));
    }
    return math.min(max, value + recoveredIn(time - updatedAt));
  }

  /// The AP this pool recovers in [elapsed] (COMBAT-02).
  double recoveredIn(Duration elapsed) =>
      elapsed.inMicroseconds /
      (recoveryDelayS * Duration.microsecondsPerSecond);

  /// The time this pool needs to recover [ap], rounded up to the microsecond
  /// so that the AP are there at its end; zero for no AP.
  Duration timeToRecover(double ap) {
    if (ap <= 0) return Duration.zero;
    return Duration(
      microseconds: (ap * recoveryDelayS * Duration.microsecondsPerSecond)
          .ceil(),
    );
  }

  /// The pool after paying [cost] at battle time [at]; null when it holds
  /// less than [cost] then: a unit spends only the AP it has, and no order
  /// waits for AP (COMBAT-06, decision 245).
  ApPool? pay(double cost, Duration at) {
    final available = apAt(at);
    if (available < cost) return null;
    return withValue(available - cost, at);
  }

  /// This pool holding [newValue] at battle time [time].
  ApPool withValue(double newValue, Duration time) => ApPool(
    max: max,
    recoveryDelayS: recoveryDelayS,
    value: newValue,
    updatedAt: time,
  );
}
