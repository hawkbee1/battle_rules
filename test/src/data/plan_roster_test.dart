import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

import '../../helpers/plan_data.dart';

/// The mortar and the motorbike scout, as `plan/data` of the hawkbee checkout
/// has them (M7.16): the real files, not a fixture.
void main() {
  late GameData data;
  late Map<String, UnitType> units;

  setUpAll(() {
    data = parsePlanData();
    units = data.units.unitTypes;
  });

  group('the plan roster', () {
    test('decision 242 the mortar is on foot and carries no anti_tank', () {
      final mortar = units['mortar']!;

      expect(mortar.category, 'artillery');
      expect(mortar.movement.movementClass, 'foot');
      expect(mortar.armorType, 'infantry');
      expect(mortar.weapons.defaultWeapon, 'mortar');
      expect(mortar.weapons.allowed, ['mortar']);
      expect(mortar.weapons.allowed, isNot(contains('anti_tank')));
      expect(mortar.actions, {UnitAction.capture, UnitAction.push});
      expect(units.containsKey('artillery'), isFalse);
    });

    test('decision 242 the mortar weapon bombards with splash and deforms '
        'the ground', () {
      final mortar = data.combat.weaponTypes['mortar']!;

      expect(mortar.indirectFire, isTrue);
      expect(mortar.splashRadiusM, 6);
      expect(mortar.deformsTerrain, isTrue);
      expect(mortar.magazineCapacity, 1);
      expect(mortar.moveWhileLoaded, isFalse);
      expect(mortar.projectileSpeedMps, isNull);
      expect(data.combat.weaponTypes.containsKey('artillery'), isFalse);
      expect(data.combat.multipliers['mortar']!['relic'], 0);
    });

    test('decision 242 no unit still lists the weapon artillery', () {
      for (final unit in units.values) {
        expect(
          unit.weapons.allowed,
          isNot(contains('artillery')),
          reason: unit.id,
        );
        expect(unit.weapons.defaultWeapon, isNot('artillery'), reason: unit.id);
      }
    });

    test('decision 243 the scout moves with the wheeled profile', () {
      final scout = units['scout']!;
      final cost = MovementCost(data.terrain);

      expect(scout.movement.movementClass, 'wheeled');
      expect(scout.armorType, 'infantry');
      // A wheeled mover pays the wheeled multiplier of the ground: mud is 4
      // for a wheeled unit and 2 for a foot unit, on the scout's 0.2 AP/m.
      expect(
        cost(scout.stats.apPerM, scout.movement.movementClass!, 'mud', 0),
        closeTo(0.2 * 4, 1e-9),
      );
      expect(
        cost(
          scout.stats.apPerM,
          scout.movement.movementClass!,
          'forest_floor',
          0,
        ),
        closeTo(0.2 * 3, 1e-9),
      );
      // A mover that is wheeled meets the wheeled slope limit.
      expect(
        cost(scout.stats.apPerM, scout.movement.movementClass!, 'grass', 26),
        isNull,
      );
    });

    test('UNIT-34 the scout keeps capture, push and observe, and observing '
        'still stops it', () {
      final scout = units['scout']!;

      expect(scout.actions, {
        UnitAction.capture,
        UnitAction.push,
        UnitAction.observe,
      });
      expect(scout.role.observe!.canMove, isFalse);
      expect(scout.role.reportsToRadio, isTrue);
    });

    test('UNIT-37 a truck and a boat carry the mortar and the scout', () {
      for (final carrier in ['truck', 'boat']) {
        final role = units[carrier]!.role;
        for (final carried in ['mortar', 'scout']) {
          expect(
            units[carried]!.stats.weight,
            lessThanOrEqualTo(role.maxUnitWeight!),
            reason: '$carrier carries the $carried',
          );
        }
      }
    });

    test('UNIT-38 neither new unit lists an action dearer than its AP', () {
      for (final id in ['mortar', 'scout']) {
        final unit = units[id]!;
        expect(unit.stats.apMax, data.battle.ap.max, reason: id);
        expect(
          data.combat.weaponTypes[unit.weapons.defaultWeapon]!.apPerShot,
          lessThanOrEqualTo(unit.stats.apMax),
          reason: id,
        );
      }
      expect(
        units['scout']!.role.observe!.ap,
        lessThanOrEqualTo(units['scout']!.stats.apMax),
      );
    });
  });
}
