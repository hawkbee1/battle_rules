import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

import '../../helpers/plan_data.dart';

/// A synthetic pool: 10 AP at most, one AP every [delayS] seconds, [value] AP
/// at time 0. The default delay is 2 AP per hour.
ApPool _pool(double value, {int delayS = 1800}) => ApPool(
  max: 10,
  recoveryDelayS: delayS,
  value: value,
  updatedAt: Duration.zero,
);

Movement _moved(MoveResult result) => result as Movement;

void main() {
  group('moveAlong', () {
    test("COMBAT-06 refuses a move beyond the unit's AP", () {
      final data = parsePlanData();
      final soldier = data.units.unitTypes['soldier']!;
      final UnitStats(:apMax, :apPerM, :moveSpeed) = soldier.stats;
      final pool = ApPool.full(
        max: apMax,
        recoveryDelayS: data.battle.ap.recoveryDelayS,
        at: Duration.zero,
      );
      // The AP of a full pool pay this far on flat grass.
      final reach = apMax / apPerM;

      MoveResult walk(double metres) => moveAlong(
        pool: pool,
        start: Duration.zero,
        lengthM: metres,
        costAp: metres * apPerM,
        speedMps: moveSpeed,
      );

      final within = _moved(walk(reach));
      expect(
        within.arrivesAt,
        Duration(
          microseconds: (reach / moveSpeed * Duration.microsecondsPerSecond)
              .ceil(),
        ),
      );
      expect(within.pool.value, 0);
      expect(
        (walk(reach + 1) as MovementRefused).reason,
        MoveRefusal.notEnoughAp,
      );
    });

    test('MAP-20 a unit with no AP left does not move', () {
      final refused = moveAlong(
        pool: _pool(0),
        start: Duration.zero,
        lengthM: 1,
        costAp: 0.5,
        speedMps: 5,
      );

      expect((refused as MovementRefused).reason, MoveRefusal.notEnoughAp);
    });

    test('MAP-20 COMBAT-02 it moves again once it has recovered the AP', () {
      // 0.5 AP come back in a quarter of an hour at 2 AP per hour.
      final moved = _moved(
        moveAlong(
          pool: _pool(0),
          start: const Duration(minutes: 15),
          lengthM: 1,
          costAp: 0.5,
          speedMps: 5,
        ),
      );

      expect(moved.arrivesAt, const Duration(minutes: 15, milliseconds: 200));
      expect(moved.pool.value, 0);
    });

    test('pays the whole path at the order and goes at full speed', () {
      final move = _moved(
        moveAlong(
          pool: _pool(10, delayS: 1),
          start: const Duration(seconds: 10),
          lengthM: 4,
          costAp: 4,
          speedMps: 2,
        ),
      );

      expect(move.arrivesAt, const Duration(seconds: 12));
      expect(move.pool.value, 6);
      expect(move.pool.updatedAt, const Duration(seconds: 10));
      // COMBAT-02: the pool recovers on the way.
      expect(move.pool.apAt(move.arrivesAt), closeTo(8, 1e-9));
    });

    test('a move of 0 m arrives at once', () {
      final move = _moved(
        moveAlong(
          pool: _pool(4),
          start: Duration.zero,
          lengthM: 0,
          costAp: 0,
          speedMps: 1,
        ),
      );

      expect(move.arrivesAt, Duration.zero);
      expect(move.pool.value, 4);
    });

    test('rejects a negative length or cost, or a speed of 0', () {
      MoveResult move({
        double lengthM = 1,
        double costAp = 1,
        double speed = 1,
      }) => moveAlong(
        pool: _pool(4),
        start: Duration.zero,
        lengthM: lengthM,
        costAp: costAp,
        speedMps: speed,
      );

      expect(() => move(lengthM: -1), throwsArgumentError);
      expect(() => move(costAp: -1), throwsArgumentError);
      expect(() => move(speed: 0), throwsArgumentError);
    });
  });
}
