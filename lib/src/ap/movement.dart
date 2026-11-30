import 'package:battle_rules/src/ap/ap_pool.dart';

/// The outcome of a move order: [Movement] or [MovementRefused].
sealed class MoveResult {
  const new();
}

/// {@template movement}
/// A move under way: the unit arrives at [arrivesAt]; [pool] is its AP pool
/// once the whole path is paid, at the order.
/// {@endtemplate}
final class Movement extends MoveResult {
  /// {@macro movement}
  const new({required this.arrivesAt, required this.pool});

  /// The battle time at which the unit arrives.
  final Duration arrivesAt;

  /// The AP pool after paying the whole path.
  final ApPool pool;
}

/// Why a move is refused.
enum MoveRefusal {
  /// A stretch of the path is impassable (MAP-15, MAP-16).
  impassable,

  /// The path costs more AP than the mover has (COMBAT-06, MAP-20).
  notEnoughAp,
}

/// {@template movement_refused}
/// The move is refused, for [reason]: the mover stays.
/// {@endtemplate}
final class MovementRefused extends MoveResult {
  /// {@macro movement_refused}
  const new(this.reason);

  /// Why.
  final MoveRefusal reason;
}

/// Moves a unit [lengthM] metres from battle time [start], at [speedMps]
/// metres per second, for [costAp] AP, the price of its whole path
/// (COMBAT-03, COMBAT-04).
///
/// A unit spends only the AP it has (COMBAT-06, MAP-20, decision 245): a
/// move that costs more than its [pool] holds at [start] is refused, and it
/// moves again once it has recovered AP (COMBAT-02). An accepted move pays
/// at [start] and goes at its speed on any ground and slope (decision 180).
MoveResult moveAlong({
  required ApPool pool,
  required Duration start,
  required double lengthM,
  required double costAp,
  required double speedMps,
}) {
  if (lengthM < 0 || costAp < 0 || speedMps <= 0) {
    throw ArgumentError(
      'lengthM and costAp must not be negative, speedMps must be positive',
    );
  }
  final paid = pool.pay(costAp, start);
  if (paid == null) return const MovementRefused(MoveRefusal.notEnoughAp);
  return Movement(
    arrivesAt:
        start +
        Duration(
          microseconds: (lengthM / speedMps * Duration.microsecondsPerSecond)
              .ceil(),
        ),
    pool: paid,
  );
}
