import 'package:battle_rules/src/ap/ap_pool.dart';
import 'package:battle_rules/src/ap/movement.dart';
import 'package:battle_rules/src/data/units_data.dart';
import 'package:battle_rules/src/movement/movement_cost.dart';

/// The outcome of a unit's move order: [UnitMove] or [UnitMoveRefused].
sealed class UnitMoveResult {
  const new();
}

/// {@template unit_move}
/// The end of a move order: the unit arrives as [movement] says; the order
/// was [endedByUnit] when a unit stood in its path and its type ends the
/// order there (`UnitInPath.endsOrder`, HQ-12).
/// {@endtemplate}
final class UnitMove extends UnitMoveResult {
  /// {@macro unit_move}
  const new({required this.movement, required this.endedByUnit});

  /// Where the move ends: when, and the unit's AP pool after paying.
  final Movement movement;

  /// Whether a unit in its path ended the order (HQ-12).
  final bool endedByUnit;
}

/// {@template unit_move_refused}
/// The move is refused, for [reason]: the unit stays.
/// {@endtemplate}
final class UnitMoveRefused extends UnitMoveResult {
  /// {@macro unit_move_refused}
  const new(this.reason);

  /// Why.
  final MoveRefusal reason;
}

/// Moves a unit of [type] along [path] from battle time [start], paying
/// from its AP [pool] with its own movement (`Mover.unit`: for the HQ, its
/// `push` profile and 5 m per hour, decision 177).
///
/// A unit standing [unitInPathAtM] metres along the path ends the order
/// there when the type says so (`UnitInPath.endsOrder`: the HQ never
/// crushes nor pushes aside, HQ-12); otherwise the caller has already
/// stopped the mover before it (decision 240). Refused when the path up to
/// its end is impassable or costs more AP than the unit has (COMBAT-06,
/// decision 245).
UnitMoveResult moveUnit({
  required UnitType type,
  required MovementCost cost,
  required ApPool pool,
  required Duration start,
  required List<PathSample> path,
  bool flying = false,
  double? unitInPathAtM,
}) {
  final length = path.fold<double>(0, (sum, sample) => sum + sample.lengthM);
  final blocked =
      type.movement.unitInPath == UnitInPath.endsOrder &&
      unitInPathAtM != null &&
      unitInPathAtM < length;
  final route = blocked ? pathUpTo(path, unitInPathAtM) : path;
  return switch (cost.move(
    mover: Mover.unit(type, flying: flying),
    pool: pool,
    start: start,
    path: route,
  )) {
    final Movement movement => UnitMove(
      movement: movement,
      endedByUnit: blocked,
    ),
    MovementRefused(:final reason) => UnitMoveRefused(reason),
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
