import 'package:battle_rules/src/ap/ap_pool.dart';
import 'package:battle_rules/src/ap/movement.dart';
import 'package:battle_rules/src/data/battle_settings.dart';
import 'package:battle_rules/src/movement/movement_cost.dart';

/// The outcome of an HQ move order: [HqMove] or [HqMoveRefused].
sealed class HqMoveResult {
  const new();
}

/// {@template hq_move}
/// The end of an HQ move order: the HQ arrives as [movement] says; the
/// order was [endedByUnit] when a unit stood in its path.
/// {@endtemplate}
final class HqMove extends HqMoveResult {
  /// {@macro hq_move}
  const new({required this.movement, required this.endedByUnit});

  /// Where the HQ's move ends: when, and its AP pool after paying.
  final Movement movement;

  /// Whether a unit in its path ended the order (HQ-12).
  final bool endedByUnit;
}

/// {@template hq_move_refused}
/// The HQ's move is refused, for [reason]: it stays.
/// {@endtemplate}
final class HqMoveRefused extends HqMoveResult {
  /// {@macro hq_move_refused}
  const new(this.reason);

  /// Why.
  final MoveRefusal reason;
}

/// Moves the HQ along [path] from battle time [start], on the manager's
/// order (HQ-10, decision 177): it is not pushed, it pays from its own AP
/// [pool] (HQ-14).
///
/// Each metre costs `hq.ap_per_m` × the ground and slope multipliers of the
/// `push` profile, at `hq.speed_m_per_h`. It never crushes: a unit in its
/// path, friend or enemy, at [unitInPathAtM] metres along it, ends the order
/// there (HQ-12). Refused when the path up to that point is impassable or
/// costs more AP than the HQ has (HQ-14, COMBAT-06, decision 245).
HqMoveResult moveHq({
  required HqSettings hq,
  required MovementCost cost,
  required ApPool pool,
  required Duration start,
  required List<PathSample> path,
  double? unitInPathAtM,
}) {
  final length = path.fold<double>(0, (sum, sample) => sum + sample.lengthM);
  final blocked = unitInPathAtM != null && unitInPathAtM < length;
  final route = blocked ? pathUpTo(path, unitInPathAtM) : path;
  return switch (cost.move(
    mover: Mover.hq(hq),
    pool: pool,
    start: start,
    path: route,
  )) {
    final Movement movement => HqMove(movement: movement, endedByUnit: blocked),
    MovementRefused(:final reason) => HqMoveRefused(reason),
  };
}

/// The first [distanceM] metres of [path].
List<PathSample> pathUpTo(List<PathSample> path, double distanceM) {
  final route = <PathSample>[];
  var left = distanceM;
  for (final sample in path) {
    if (left <= 0) break;
    final length = sample.lengthM < left ? sample.lengthM : left;
    route.add(
      PathSample(
        terrainType: sample.terrainType,
        slopeDegrees: sample.slopeDegrees,
        lengthM: length,
      ),
    );
    left -= length;
  }
  return route;
}
