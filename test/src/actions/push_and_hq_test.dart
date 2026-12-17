import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/plan_data.dart';

/// A pool with [ap] AP at time 0, recovering 1 AP per hour.
ApPool _pool(double ap, {double max = 20}) =>
    ApPool(max: max, recoveryDelayS: 3600, value: ap, updatedAt: Duration.zero);

PathSample _sample(String terrain, double length) =>
    PathSample(terrainType: terrain, slopeDegrees: 0, lengthM: length);

void main() {
  late PushingRules pushing;
  late UnitsData units;

  setUp(() {
    pushing = PushingRules(
      push: CombatData.parse(readFixture('combat.yaml')).push,
      cost: MovementCost(TerrainData.parse(readFixture('terrain.yaml'))),
    );
    units = UnitsData.parse(readFixture('units.yaml'));
  });

  ActionRefusal refusal(ActionResult result) =>
      (result as ActionRefused).reason;

  group('push pot', () {
    test('COMBAT-08 a pusher adds contribution_ap to its team push pot', () {
      final added = pushing.contribute(
        unit: units.unitTypes['commander']!,
        team: 'red',
        pot: const PushPot(owner: 'red', ap: 5),
        pool: _pool(20),
        now: Duration.zero,
      ) as PushContributed;

      expect(added.pot.ap, 8);
      expect(added.pot.owner, 'red');
      expect(added.pool.value, 17);
      expect(added.at, Duration.zero);
    });

    test('UNIT-38 a unit that does not list push cannot push', () {
      expect(
        refusal(
          pushing.contribute(
            unit: units.unitTypes['tank']!,
            team: 'red',
            pot: const PushPot(owner: 'red'),
            pool: _pool(20),
            now: Duration.zero,
          ),
        ),
        ActionRefusal.notInActions,
      );
    });

    test('refuses a contribution that costs more than the pool can hold', () {
      expect(
        refusal(
          pushing.contribute(
            unit: units.unitTypes['commander']!,
            team: 'red',
            pot: const PushPot(owner: 'red'),
            pool: _pool(2, max: 2),
            now: Duration.zero,
          ),
        ),
        ActionRefusal.notEnoughAp,
      );
    });

    test("RELIC-19 a unit of another team cannot fill the relic's pot", () {
      expect(
        refusal(
          pushing.contribute(
            unit: units.unitTypes['commander']!,
            team: 'blue',
            pot: const PushPot(owner: 'red'),
            pool: _pool(20),
            now: Duration.zero,
          ),
        ),
        ActionRefusal.notOwner,
      );
    });

    test("decision 176 another team's capture or a fall empties the pot", () {
      const pot = PushPot(owner: 'red', ap: 12);

      expect(pot.capturedBy('red'), same(pot));
      expect(pot.capturedBy('blue').ap, 0);
      expect(pot.capturedBy('blue').owner, 'blue');
      expect(pot.fallen().ap, 0);
      expect(pot.fallen().owner, 'red');
    });
  });

  group('push', () {
    PushMove push({
      double ap = 80,
      int pushers = 6,
      List<PathSample>? path,
      List<double> units = const [],
    }) => pushing.move(
      pot: PushPot(owner: 'red', ap: ap),
      pushers: pushers,
      path: path ?? [_sample('grass', 5), _sample('mud', 1)],
      start: Duration.zero,
      unitsInPathAtM: units,
    );

    test('RELIC-24 each metre costs pot_ap_per_m times the push profile, at '
        'speed_m_per_h', () {
      final moved = push();

      // 5 m × 8 AP + 1 m × 8 AP × 3; 6 m at 4 m per hour.
      expect(moved.distanceM, 6);
      expect(moved.pot.ap, 16);
      expect(moved.endsAt, const Duration(minutes: 90));
      expect(moved.stop, PushStop.pathEnd);
    });

    test('decision 173 a partly filled pot stays after the push stops', () {
      expect(push().pot.ap, 16);
    });

    test('RELIC-24 an empty pot stops the relic', () {
      final moved = push(ap: 20);

      expect(moved.distanceM, 2.5);
      expect(moved.pot.ap, 0);
      expect(moved.stop, PushStop.potEmpty);
    });

    test('RELIC-24 the relic moves only with min_pushers pushers', () {
      final moved = push(pushers: 5);

      expect(moved.distanceM, 0);
      expect(moved.pot.ap, 80);
      expect(moved.stop, PushStop.tooFewPushers);
    });

    test('a pushed relic stops before impassable ground', () {
      final moved = push(path: [_sample('grass', 1), _sample('mountain', 1)]);

      expect(moved.distanceM, 1);
      expect(moved.stop, PushStop.impassable);
    });

    test('RELIC-25 a relic crushes only the units it reaches', () {
      // 7 pushers crush 2 units here; the pot runs dry at 2.5 m.
      final moved = push(ap: 20, pushers: 7, units: [2, 4]);

      expect(moved.crushed, 1);
      expect(moved.stop, PushStop.potEmpty);
    });

    test('RELIC-25 the crush rule with 10, 11 and 13 pushers', () {
      final push = parsePlanData().combat.push;
      final real = PushingRules(
        push: push,
        cost: MovementCost(parsePlanData().terrain),
      );
      PushMove withPushers(int extra) => real.move(
        pot: const PushPot(owner: 'red', ap: 1000),
        pushers: push.minPushers + extra,
        path: [_sample('grass', 10)],
        start: Duration.zero,
        unitsInPathAtM: const [6, 2, 4],
      );

      final atMinimum = withPushers(0);
      final oneMore = withPushers(1);
      final threeMore = withPushers(3);

      expect(atMinimum.crushed, 0);
      expect(atMinimum.distanceM, 2);
      expect(atMinimum.stop, PushStop.blocked);
      expect(oneMore.crushed, 1);
      expect(oneMore.distanceM, 4);
      expect(oneMore.stop, PushStop.blocked);
      expect(threeMore.crushed, 3);
      expect(threeMore.distanceM, 10);
      expect(threeMore.stop, PushStop.pathEnd);
    });

    test('RELIC-25 decision 185 the units already crushed on the path count '
        'among those it may crush', () {
      PushMove after(int crushed) => pushing.move(
        pot: const PushPot(owner: 'red', ap: 1000),
        pushers: 7,
        path: [_sample('grass', 10)],
        start: Duration.zero,
        unitsInPathAtM: const [2, 4],
        crushed: crushed,
      );

      // 7 pushers crush 2 units here.
      expect(after(1).crushed, 1);
      expect(after(1).distanceM, 4);
      expect(after(2).crushed, 0);
      expect(after(2).distanceM, 2);
      expect(after(3).crushed, 0);
      expect(after(3).stop, PushStop.blocked);
    });
  });

  group('HQ move, the unit move of the hq type', () {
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

    test('pathUpTo keeps the first metres of a path', () {
      final route = pathUpTo([_sample('grass', 5), _sample('road', 5)], 7);

      expect(route.map((sample) => sample.lengthM), [5, 2]);
      expect(route.last.terrainType, 'road');
      expect(pathUpTo([_sample('grass', 5)], 0), isEmpty);
    });
  });

  group('HQ heal, the unit heal of the hq type', () {
    late UnitType hq;
    late RoleActionRules rules;

    setUpAll(() {
      final data = parsePlanData();
      hq = data.units.unitTypes['hq']!;
      rules = RoleActionRules(combat: data.combat, terrain: data.terrain);
    });

    ApPool pool(double ap) => ApPool(
      max: hq.stats.apMax,
      recoveryDelayS: 3600,
      value: ap,
      updatedAt: Duration.zero,
    );

    ActionResult heal(
      ActionTarget target, {
      double ap = 30,
      Health health = const Health(current: 50, max: 100),
    }) => rules.heal(
      unit: hq,
      target: target,
      health: health,
      pool: pool(ap),
      now: Duration.zero,
    );

    test('HQ-50 pays heal_ap from its own pool and restores heal HP', () {
      final healed = heal(const ActionTarget(friendly: true)) as Healed;

      expect(healed.pool.value, hq.stats.apMax - hq.role.heal!.ap);
      expect(healed.health.current, 50 + hq.role.heal!.hp);
      expect(healed.at, Duration.zero);
    });

    test('HQ-50 the HQ reaches 20 m and earns no money', () {
      expect(hq.role.heal!.rangeM, 20);
      expect(hq.role.heal!.earnsMoney, isFalse);
    });

    test('HQ-50 never heals past the maximum', () {
      final healed = heal(
        const ActionTarget(friendly: true),
        health: const Health(current: 95, max: 100),
      ) as Healed;

      expect(healed.health.current, 100);
    });

    test('HQ-50 an enemy is refused', () {
      expect(
        refusal(heal(const ActionTarget(friendly: false))),
        ActionRefusal.targetNotFriendly,
      );
    });

    test('decision 139 the HQ itself is refused', () {
      expect(
        refusal(heal(const ActionTarget(friendly: true, healable: false))),
        ActionRefusal.targetIsHq,
      );
    });

    test('COMBAT-06 a pool short of heal_ap refuses', () {
      expect(
        refusal(
          heal(const ActionTarget(friendly: true), ap: hq.role.heal!.ap - 1),
        ),
        ActionRefusal.notEnoughAp,
      );
    });
  });
}
