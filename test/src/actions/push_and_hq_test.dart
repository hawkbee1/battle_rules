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
      double distanceM = 0,
      Health health = const Health(current: 50, max: 100),
    }) => rules.heal(
      unit: hq,
      target: target,
      distanceM: distanceM,
      health: health,
      pool: pool(ap),
      now: Duration.zero,
    );

    test('HQ-50 pays heal_ap from its own pool and restores heal HP', () {
      final healed = heal(const ActionTarget(friendly: true)) as Healed;

      expect(healed.pool.value, equals(hq.stats.apMax - hq.heal!.ap));
      expect(healed.health.current, equals(50 + hq.heal!.hp));
      expect(healed.at, equals(Duration.zero));
    });

    group('HQ-50 its reach, heal_range_m 20', () {
      test('heals a friend 20 m away', () {
        expect(
          heal(const ActionTarget(friendly: true), distanceM: 20),
          isA<Healed>(),
        );
      });

      test('refuses a friend farther than 20 m', () {
        expect(
          refusal(heal(const ActionTarget(friendly: true), distanceM: 20.1)),
          equals(ActionRefusal.tooFar),
        );
      });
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
        ActionRefusal.targetNotHealable,
      );
    });

    test('COMBAT-06 a pool short of heal_ap refuses', () {
      expect(
        refusal(heal(const ActionTarget(friendly: true), ap: hq.heal!.ap - 1)),
        ActionRefusal.notEnoughAp,
      );
    });
  });
}
