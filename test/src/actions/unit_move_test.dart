import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

import '../../helpers/plan_data.dart';

PathSample _sample(String terrain, double length) =>
    PathSample(terrainType: terrain, slopeDegrees: 0, lengthM: length);

void main() {
  group(moveUnit, () {
    late GameData data;
    late MovementCost cost;
    late UnitType hq;

    setUpAll(() {
      data = parsePlanData();
      cost = MovementCost(data.terrain);
      hq = data.units.unitTypes['hq']!;
    });

    ApPool hqPool({double? ap}) => ApPool(
      max: hq.stats.apMax,
      recoveryDelayS: data.battle.ap.recoveryDelayS,
      value: ap ?? hq.stats.apMax,
      updatedAt: Duration.zero,
    );

    UnitMoveResult tryMove(
      List<PathSample> path, {
      UnitType? type,
      ApPool? pool,
      double? unitAt,
    }) => moveUnit(
      type: type ?? hq,
      cost: cost,
      pool: pool ?? hqPool(),
      start: Duration.zero,
      path: path,
      unitInPathAtM: unitAt,
    );

    UnitMove move(List<PathSample> path, {ApPool? pool, double? unitAt}) =>
        tryMove(path, pool: pool, unitAt: unitAt) as UnitMove;

    test('HQ-14 decision 265 a 20 m move on flat grass costs 4 AP and takes '
        '4 hours', () {
      final moved = move([_sample('grass', 20)]);

      expect(
        moved.movement.arrivesAt.inMicroseconds,
        closeTo(const Duration(hours: 4).inMicroseconds, 1000),
      );
      expect(hqPool().value - moved.movement.pool.value, closeTo(4, 1e-9));
    });

    test('HQ-14 the HQ drains its own AP faster in mud than on grass', () {
      final mudFactor = data.terrain.terrainTypes['mud']!.apMultiplier['push']!;
      final hours = 10 / hq.stats.moveSpeed / Duration.secondsPerHour;
      final mud = move([_sample('mud', 10)]);
      final grass = move([_sample('grass', 10)]);

      expect(mud.movement.arrivesAt, grass.movement.arrivesAt);
      expect(
        mud.movement.pool.apAt(mud.movement.arrivesAt),
        closeTo(
          hq.stats.apMax -
              10 * hq.stats.apPerM * mudFactor +
              hours * Duration.secondsPerHour / data.battle.ap.recoveryDelayS,
          1e-6,
        ),
      );
      expect(mud.movement.pool.value, lessThan(grass.movement.pool.value));
      expect(mud.endedByUnit, isFalse);
    });

    test('HQ-14 refuses an HQ move beyond its AP', () {
      final mudFactor = data.terrain.terrainTypes['mud']!.apMultiplier['push']!;
      final price = 10 * hq.stats.apPerM * mudFactor;

      expect(
        (tryMove([
          _sample('mud', 10),
        ], pool: hqPool(ap: price * 0.99)) as UnitMoveRefused).reason,
        MoveRefusal.notEnoughAp,
      );
      expect(
        move([_sample('mud', 10)], pool: hqPool(ap: price)).movement.pool.value,
        closeTo(0, 1e-9),
      );
    });

    test('HQ-12 a unit in its path ends the order there', () {
      final moved = move([_sample('grass', 5), _sample('road', 5)], unitAt: 7);

      expect(moved.endedByUnit, isTrue);
      expect(
        moved.movement.arrivesAt.inMicroseconds,
        closeTo(7 / hq.stats.moveSpeed * Duration.microsecondsPerSecond, 1),
      );
    });

    test('HQ-12 a unit beyond the end of the path does not end the order', () {
      final moved = move([_sample('grass', 5)], unitAt: 9);

      expect(moved.endedByUnit, isFalse);
    });

    test('decision 240 a unit whose type stops before units is not ended by '
        'one in its path: the caller stopped it before', () {
      final soldier = data.units.unitTypes['soldier']!;
      final moved = tryMove(
        [_sample('grass', 5)],
        type: soldier,
        pool: ApPool(
          max: 30,
          recoveryDelayS: 3600,
          value: 30,
          updatedAt: Duration.zero,
        ),
        unitAt: 2,
      ) as UnitMove;

      expect(moved.endedByUnit, isFalse);
    });

    test('HQ-10 the HQ moves on its own with the push profile, so a forest '
        'stops it', () {
      expect(
        (tryMove([_sample('forest_floor', 3)]) as UnitMoveRefused).reason,
        MoveRefusal.impassable,
      );
    });
  });

  group(pathUpTo, () {
    test('keeps the first metres of a path', () {
      final route = pathUpTo([_sample('grass', 5), _sample('road', 5)], 7);

      expect(route.map((sample) => sample.lengthM), [5, 2]);
      expect(route.last.terrainType, 'road');
      expect(pathUpTo([_sample('grass', 5)], 0), isEmpty);
    });
  });
}
