import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/plan_data.dart';

/// The keys of the map at [key] in the plan file [text], read without
/// `battle_rules`.
List<String> _rawKeys(String text, String key) => [
  for (final name in ((loadYaml(text) as Map)[key] as Map).keys) '$name',
];

Object? _rawVersion(String text) => (loadYaml(text) as Map)['version'];

void main() {
  group('the current plan data', () {
    late GameData data;

    setUpAll(() {
      data = parsePlanData();
    });

    test('loads without error', () {
      expect(data.units.unitTypes, isNotEmpty);
      expect(data.combat.weaponTypes, isNotEmpty);
      expect(data.terrain.terrainTypes, isNotEmpty);
    });

    test("keeps each file's version", () {
      expect(data.units.version, _rawVersion(readPlanData('units.yaml')));
      expect(data.combat.version, _rawVersion(readPlanData('combat.yaml')));
      expect(data.terrain.version, _rawVersion(readPlanData('terrain.yaml')));
      expect(data.battle.version, _rawVersion(readPlanData('battle.yaml')));
      expect(data.economy.version, _rawVersion(readPlanEconomy()));
      expect(data.medals.version, _rawVersion(readPlanData('medals.yaml')));
    });

    test('reads every unit type, weapon type, terrain type and object', () {
      final units = readPlanData('units.yaml');
      final combat = readPlanData('combat.yaml');
      final terrain = readPlanData('terrain.yaml');

      expect(data.units.unitTypes.keys, _rawKeys(units, 'units'));
      expect(data.combat.weaponTypes.keys, _rawKeys(combat, 'weapon_types'));
      expect(data.terrain.terrainTypes.keys, _rawKeys(terrain, 'terrain'));
      expect(data.terrain.objects.keys, _rawKeys(terrain, 'objects'));
    });

    test('decision 239 the plan test unit holds 10,000 AP and every '
        'action, for nothing', () {
      final testUnit = data.units.unitTypes[testUnitId]!;

      expect(testUnit.stats.apMax, 10000);
      expect(data.battle.ap.max, 30);
      expect(testUnit.actions, UnitAction.values.toSet());
      expect(testUnit.movement.movementClass, 'foot');
      expect(data.economy.priceOf(testUnitId), 0);
      expect(
        testUnit.stats.visionRange,
        data.units.unitTypes.values
            .map((unit) => unit.stats.visionRange)
            .reduce((a, b) => a > b ? a : b),
      );
    });

    group('decisions 266 and 267 (Q-CBT-45, Q-UNIT-35)', () {
      UnitType unit(String id) => data.units.unitTypes[id]!;
      WeaponType weapon(String id) => data.combat.weaponTypes[id]!;

      test('a rifle shot costs 5 AP and reaches 30 m', () {
        expect(weapon('rifle').apPerShot, 5);
        expect(weapon('rifle').rangeM, 30);
      });

      test('a soldier with 30 AP fires 6 times, or moves 10 m and fires 4 '
          'times', () {
        final soldier = unit('soldier');
        final shot = weapon(soldier.weapons.defaultWeapon!).apPerShot;

        expect(soldier.stats.apMax, 30);
        expect(soldier.stats.apMax ~/ shot, 6);
        expect((soldier.stats.apMax - 10 * soldier.stats.apPerM) ~/ shot, 4);
      });

      test('the units on foot see 30 m and the scout 150 m', () {
        for (final id in ['commander', 'soldier', 'engineer', 'medic']) {
          expect(unit(id).stats.visionRange, 30, reason: id);
        }
        expect(unit('mortar').stats.visionRange, 30);
        expect(unit('scout').stats.visionRange, 150);
      });

      test('the units on foot have 10 m of camouflage, the others none', () {
        final onFoot = {
          'commander',
          'soldier',
          'engineer',
          'medic',
          'mortar',
          testUnitId,
        };
        for (final type in data.units.unitTypes.values) {
          expect(
            type.camouflageM,
            onFoot.contains(type.id) ? 10 : 0,
            reason: type.id,
          );
        }
      });
    });

    test('ECO-07 a bought unit arrives with 10 AP (decision 256)', () {
      expect(data.battle.purchase.arrivalAp, equals(10));
    });

    test('decision 238 the plan default delay is one AP per hour, and '
        'test units are off', () {
      expect(data.battle.ap.recoveryDelayS, 3600);
      expect(data.battle.testUnits, isFalse);
    });

    test('COMBAT-22 has the armor types of the spec', () {
      expect(
        data.combat.armorTypes,
        unorderedEquals([
          'infantry',
          'light_vehicle',
          'heavy_vehicle',
          'structure',
          'relic',
          'hq',
        ]),
      );
    });
  });

  group('GameData.checkSettings', () {
    final data = parseFixtures();
    BattleSettings settings([Map<String, String> replace = const {}]) =>
        BattleSettings.parse(readFixture('battle.yaml', replace));

    test("keeps one battle's own settings apart from the shared "
        'definitions (decision 172)', () {
      final own = settings({'recovery_delay_s: 1800': 'recovery_delay_s: 600'});

      expect(data.checkSettings(own), same(own));
      expect(own.ap.recoveryDelayS, equals(600));
      expect(data.battle.ap.recoveryDelayS, equals(1800));
    });

    test("COMBAT-02 settingsWith lays a battle's overrides over the file "
        'and checks them', () {
      final own = data.settingsWith({
        'ap': {'recovery_delay_s': 1},
        'test_units': true,
      });

      expect(own.ap.recoveryDelayS, 1);
      expect(own.testUnits, isTrue);
      expect(data.battle.ap.recoveryDelayS, 1800);
      expect(
        () => data.settingsWith({
          'ap': {'recovery_delay_s': 0},
        }),
        throwsDataError('battle.yaml', 'ap.recovery_delay_s', 0, 'at least 1'),
      );
      expect(
        () => data.settingsWith({
          'teams': {'count': 1},
        }),
        throwsA(isA<GameDataException>()),
      );
    });

    test('UNIT-38 refuses an AP maximum below an action paid up front', () {
      expect(
        () => data.checkSettings(
          settings({'max: 20\n  recovery': 'max: 3\n  recovery'}),
        ),
        throwsA(isA<GameDataException>()),
      );
    });

    test("ECO-07 refuses a battle's negative arrival AP", () {
      expect(
        () => data.settingsWith({
          'purchase': {'arrival_ap': -2},
        }),
        throwsDataError('battle.yaml', 'purchase.arrival_ap', -2, '0 or more'),
      );
    });

    test('SOC-20 refuses fewer than two teams', () {
      expect(
        () => data.checkSettings(settings({'count: 3': 'count: 1'})),
        throwsDataError('battle.yaml', 'teams.count', 1, 'must be 2 or more'),
      );
    });

    test('UNIT-31 refuses a battle that does not start with full AP', () {
      expect(
        () => data.checkSettings(
          settings({'restore_ap: full': 'restore_ap: half'}),
        ),
        throwsDataError(
          'battle.yaml',
          'battle_start.restore_ap',
          'half',
          'must be full',
        ),
      );
    });
  });

  group('GameData.parse', () {
    test('loads the fixtures without error', () {
      final data = parseFixtures();

      expect(data.units.unitTypes, hasLength(12));
      expect(data.combat.weaponTypes, hasLength(3));
      expect(data.terrain.terrainTypes, hasLength(6));
      expect(data.battle.ap.max, 20);
      expect(data.economy.currency, 'w€');
      expect(data.medals.tiers, hasLength(3));
    });

    group('armor and weapons', () {
      test('COMBAT-20 rejects a unit armor type not in armor_types', () {
        expect(
          () => parseFixtures(
            units: {'armor_type: heavy_vehicle': 'armor_type: titanium'},
          ),
          throwsDataError(
            'units.yaml',
            'units.tank.armor_type',
            'titanium',
            'not in combat.yaml armor_types '
                '[infantry, light_vehicle, heavy_vehicle, structure]',
          ),
        );
      });

      test('UNIT-03 rejects an unarmed unit that allows a weapon', () {
        expect(
          () => parseFixtures(
            units: {
              'weapons: { default: null, allowed: [] }\n    actions: []':
                  'weapons: { default: null, allowed: [rifle] }\n'
                  '    actions: []',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.radio.weapons.default',
            null,
            'an unarmed unit allows no weapon, but allowed is [rifle]',
          ),
        );
      });

      test('UNIT-03 rejects a default weapon not in the allowed list', () {
        expect(
          () => parseFixtures(
            units: {
              'default: cannon, allowed: [cannon]':
                  'default: rifle, allowed: [cannon]',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.tank.weapons.default',
            'rifle',
            'not in its allowed list [cannon]',
          ),
        );
      });

      test('UNIT-03 rejects an allowed weapon not in weapon_types', () {
        expect(
          () => parseFixtures(
            units: {'allowed: [rifle, charge]': 'allowed: [rifle, laser]'},
          ),
          throwsDataError(
            'units.yaml',
            'units.engineer.weapons.allowed[1]',
            'laser',
            'not in combat.yaml weapon_types',
          ),
        );
      });

      test('COMBAT-23 rejects a weapon without a multipliers row', () {
        expect(
          () => parseFixtures(
            combat: {
              '  charge: { infantry: 2, light_vehicle: 1.5, heavy_vehicle: 1, '
                      'structure: 2.5 }\n':
                  '',
            },
          ),
          throwsDataError('combat.yaml', 'multipliers.charge', null, 'missing'),
        );
      });

      test('COMBAT-23 rejects a multipliers row missing an armor type', () {
        expect(
          () => parseFixtures(
            combat: {
              'heavy_vehicle: 0.75, structure: 1.5 }': 'heavy_vehicle: 0.75 }',
            },
          ),
          throwsDataError(
            'combat.yaml',
            'multipliers.cannon.structure',
            null,
            'missing',
          ),
        );
      });

      test('COMBAT-15 rejects a size factor table missing an armor type', () {
        expect(
          () => parseFixtures(
            combat: {
              'heavy_vehicle: 1.25, structure: 1.5 }': 'heavy_vehicle: 1.25 }',
            },
          ),
          throwsDataError(
            'combat.yaml',
            'hit_chance.size_factor.structure',
            null,
            'missing',
          ),
        );
      });
    });

    group('terrain and movement', () {
      test('MAP-15 rejects a terrain missing a movement column', () {
        expect(
          () => parseFixtures(
            terrain: {
              'sail: null, push: 1 }\n    access': 'sail: null }\n    access',
            },
          ),
          throwsDataError(
            'terrain.yaml',
            'terrain.island.ap_multiplier.push',
            null,
            'missing: null means impassable',
          ),
        );
      });

      test('MAP-15 rejects a unit movement class not in movement_classes', () {
        expect(
          () => parseFixtures(
            units: {
              'movement_class: wheeled\n    armor_type: light_vehicle\n'
                      '    hit_box_m: { width: 2,':
                  'movement_class: wheel\n    armor_type: light_vehicle\n'
                  '    hit_box_m: { width: 2,',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.jeep.movement_class',
            'wheel',
            'not in terrain.yaml movement_classes or push '
                '[foot, wheeled, tracked, push]',
          ),
        );
      });

      test('MAP-21 rejects a movement profile without a slope row', () {
        expect(
          () => parseFixtures(
            terrain: {
              '  push:    { factor: 0.06, max_degrees: 30, '
                      'min_multiplier: 0.6 }\n':
                  '',
            },
          ),
          throwsDataError('terrain.yaml', 'slope.push', null, 'missing'),
        );
      });

      test('COMBAT-03 rejects a unit without ap_per_m', () {
        expect(
          () => parseFixtures(units: {'ap_per_m: 0.5, attack: 9': 'attack: 9'}),
          throwsDataError(
            'units.yaml',
            'units.tank.base.ap_per_m',
            null,
            'missing',
          ),
        );
      });

      test('decisions 174, 178 reject a flyer faster than the jeep', () {
        expect(
          () => parseFixtures(
            units: {
              'move_speed: 25, vision_range: 250':
                  'move_speed: 26, vision_range: 250',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.helicopter.base.move_speed',
            26.0,
            'a flying unit is not faster than the jeep (25.0)',
          ),
        );
      });

      test('decisions 174, 178 reject a sailing unit faster than the tank', () {
        expect(
          () => parseFixtures(
            units: {
              'move_speed: 12, vision_range: 130':
                  'move_speed: 13, vision_range: 130',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.boat.base.move_speed',
            13.0,
            'a sailing unit is not faster than the tank (12.0)',
          ),
        );
      });

      test('decision 174 needs the jeep as the flying speed cap', () {
        expect(
          () => parseFixtures(units: {'  jeep:\n': '  car:\n'}),
          throwsDataError(
            'units.yaml',
            'units.jeep',
            null,
            'it caps the base speed of other units',
          ),
        );
      });

      test('decision 174 needs the tank as the sailing speed cap', () {
        expect(
          () => parseFixtures(units: {'  tank:\n': '  heavy:\n'}),
          throwsDataError(
            'units.yaml',
            'units.tank',
            null,
            'it caps the base speed of other units',
          ),
        );
      });
    });

    group('AP maximum and hit volumes', () {
      test("COMBAT-01 rejects a unit's ap_max other than ap.max", () {
        expect(
          () => parseFixtures(
            units: {
              'ap_max: 20, ap_per_m: 0.5, attack: 9':
                  'ap_max: 21, ap_per_m: 0.5, attack: 9',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.tank.base.ap_max',
            21.0,
            'differs from battle.yaml ap.max 20.0',
          ),
        );
      });

      test('decision 239 test_unit ap_max 10000 passes validation', () {
        final data = parseFixtures(
          units: {'ap_max: 500, ap_per_m: 1': 'ap_max: 10000, ap_per_m: 1'},
        );

        expect(data.units.unitTypes[testUnitId]!.stats.apMax, 10000);
        expect(data.battle.ap.max, 20);
      });

      test('decision 167 another unit with ap_max != ap.max fails '
          'validation', () {
        expect(
          () => parseFixtures(
            units: {
              'ap_max: 20, ap_per_m: 0.5, attack: 9':
                  'ap_max: 10000, ap_per_m: 0.5, attack: 9',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.tank.base.ap_max',
            10000.0,
            'differs from battle.yaml ap.max 20.0',
          ),
        );
      });

      test('decision 239 the test unit costs nothing', () {
        final data = parseFixtures();

        expect(data.economy.priceOf(testUnitId), 0);
      });

      test('MAP-51 refuses a negative camouflage', () {
        expect(
          () => parseFixtures(units: {'camouflage_m: 10': 'camouflage_m: -1'}),
          throwsDataError(
            'units.yaml',
            'units.commander.camouflage_m',
            -1.0,
            '0 or more',
          ),
        );
      });

      group('UNIT-35 HQ-50 checks every heal', () {
        test('a heal restores HP', () {
          expect(
            () => parseFixtures(units: {'heal: 16, ': 'heal: 0, '}),
            throwsDataError('units.yaml', 'units.hq.role.heal', 0.0, 'above 0'),
          );
        });

        test('a heal reaches some distance', () {
          expect(
            () => parseFixtures(
              units: {'heal_range_m: 12, ': 'heal_range_m: 0, '},
            ),
            throwsDataError(
              'units.yaml',
              'units.hq.role.heal_range_m',
              0.0,
              'above 0',
            ),
          );
        });

        test('a heal costs AP, and no more than its pool holds', () {
          expect(
            () => parseFixtures(units: {'heal_ap: 7, ': 'heal_ap: 0, '}),
            throwsDataError(
              'units.yaml',
              'units.hq.role.heal_ap',
              0.0,
              'above 0',
            ),
          );
          expect(
            () => parseFixtures(units: {'heal_ap: 7, ': 'heal_ap: 21, '}),
            throwsDataError(
              'units.yaml',
              'units.hq.role.heal_ap',
              21.0,
              'at most ap_max',
            ),
          );
        });
      });

      group('HQ-01 HQ-17 decision 265 the one-per-team unit', () {
        test('is exactly one unit type', () {
          expect(
            () => parseFixtures(units: {'    one_per_team: true\n': ''}),
            throwsDataError(
              'units.yaml',
              'units.*.one_per_team',
              <String>[],
              'exactly one',
            ),
          );
          expect(
            () => parseFixtures(
              units: {
                '    leads_section: true\n':
                    '    leads_section: true\n    one_per_team: true\n',
              },
            ),
            throwsDataError('units.yaml', 'units.*.one_per_team', [
              'commander',
              'hq',
            ], 'exactly one'),
          );
        });

        test('has no weapon', () {
          expect(
            () => parseFixtures(
              units: {
                'vision_range: 25 }\n    weapons: { default: null, '
                        'allowed: [] }':
                    'vision_range: 25 }\n    weapons: { default: rifle, '
                    'allowed: [rifle] }',
              },
            ),
            throwsDataError(
              'units.yaml',
              'units.hq.weapons',
              'rifle',
              'no weapon',
            ),
          );
        });

        test('is owned by its team', () {
          expect(
            () => parseFixtures(units: {'    owner: team_manager\n': ''}),
            throwsDataError(
              'units.yaml',
              'units.hq.owner',
              'ownSection',
              'team_manager',
            ),
          );
        });

        test('decision 149 is never spared', () {
          expect(
            () => parseFixtures(
              combat: {
                'never_spared: [commander, camp, hq]':
                    'never_spared: [commander, camp]',
              },
            ),
            throwsDataError('combat.yaml', 'zero_hp.never_spared', [
              'commander',
              'camp',
            ], 'must list hq'),
          );
        });
      });

      test('COMBAT-01 checks every unit against battle.yaml ap.max', () {
        expect(
          () => parseFixtures(battle: {'ap:\n  max: 20': 'ap:\n  max: 25'}),
          throwsDataError(
            'units.yaml',
            'units.commander.base.ap_max',
            20.0,
            'differs from battle.yaml ap.max 25.0',
          ),
        );
      });

      test('COMBAT-14 rejects a unit without a hit box', () {
        expect(
          () => parseFixtures(
            units: {
              '    hit_box_m: { width: 3, length: 7, height: 2.5 }\n': '',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.tank.hit_box_m',
            null,
            'missing',
          ),
        );
      });

      test('MAP-07 rejects a weapon that deforms terrain without a splash', () {
        expect(
          () => parseFixtures(combat: {'splash_radius_m: 6, ': ''}),
          throwsDataError(
            'combat.yaml',
            'weapon_types.cannon.splash_radius_m',
            null,
            'missing: a weapon that deforms terrain digs a crater that wide',
          ),
        );
      });

      test('COMBAT-14 rejects a direct-fire weapon without a projectile '
          'speed', () {
        expect(
          () => parseFixtures(combat: {'projectile_speed_mps: 800, ': ''}),
          throwsDataError(
            'combat.yaml',
            'weapon_types.rifle.projectile_speed_mps',
            null,
            'missing: a direct-fire weapon needs it for first-person shots',
          ),
        );
      });
    });

    group('commander levels', () {
      test('UNIT-17 rejects a level table without max_level values', () {
        expect(
          () => parseFixtures(units: {'max_level: 4': 'max_level: 5'}),
          throwsDataError(
            'units.yaml',
            'progression.commander_levels.section_xp',
            4,
            'has 4 values, but max_level is 5',
          ),
        );
      });

      test('UNIT-17 rejects a level table that is not increasing', () {
        expect(
          () => parseFixtures(
            units: {
              'section_xp: [0, 100, 300, 600]':
                  'section_xp: [0, 100, 100, 600]',
            },
          ),
          throwsDataError(
            'units.yaml',
            'progression.commander_levels.section_xp[2]',
            100,
            'not above the previous value 100',
          ),
        );
      });
    });

    group('trees', () {
      const defaultStats = 'stats: [hp, attack]';
      const radioOverride = 'radio: { extra_stats: [relay_range] }';

      test('UNIT-22 rejects AP maximum in a tree', () {
        expect(
          () => parseFixtures(units: {defaultStats: 'stats: [hp, ap_max]'}),
          throwsDataError(
            'units.yaml',
            'trees.default.stats[1]',
            'ap_max',
            'not evolvable',
          ),
        );
      });

      test('UNIT-23 rejects a role value in the default tree', () {
        expect(
          () => parseFixtures(units: {defaultStats: 'stats: [hp, heal]'}),
          throwsDataError(
            'units.yaml',
            'trees.default.stats[1]',
            'heal',
            'a role value: list it in overrides',
          ),
        );
      });

      test('UNIT-23 rejects an extra stat its type has no role value for', () {
        expect(
          () => parseFixtures(
            units: {radioOverride: 'radio: { extra_stats: [heal] }'},
          ),
          throwsDataError(
            'units.yaml',
            'trees.overrides.radio.extra_stats[0]',
            'heal',
            'not a role value of radio',
          ),
        );
        expect(
          () => parseFixtures(
            units: {radioOverride: 'radio: { extra_stats: [defense] }'},
          ),
          throwsDataError(
            'units.yaml',
            'trees.overrides.radio.extra_stats[0]',
            'defense',
            'not a role value of radio',
          ),
        );
      });

      test('UNIT-23 rejects an override for an unknown unit type', () {
        expect(
          () => parseFixtures(
            units: {radioOverride: 'wizard: { extra_stats: [relay_range] }'},
          ),
          throwsDataError(
            'units.yaml',
            'trees.overrides',
            'wizard',
            'not a unit type',
          ),
        );
      });

      test('UNIT-22 rejects a cap below the base value', () {
        expect(
          () => parseFixtures(
            units: {'stat_cap_of_base: 2.0': 'stat_cap_of_base: 0.5'},
          ),
          throwsDataError(
            'units.yaml',
            'trees.stat_cap_of_base',
            0.5,
            'below 1',
          ),
        );
      });

      test('UNIT-23 rejects a step that raises nothing', () {
        expect(
          () => parseFixtures(units: {'step_bonus: 0.25': 'step_bonus: 0'}),
          throwsDataError(
            'units.yaml',
            'trees.default.step_bonus',
            0,
            'not above 0',
          ),
        );
      });
    });

    group('purchases', () {
      test('ECO-04 rejects an unknown buyer', () {
        expect(
          () => parseFixtures(
            units: {'purchasable_by: commander': 'purchasable_by: anyone'},
          ),
          throwsDataError(
            'units.yaml',
            'units.radio.purchasable_by',
            'anyone',
            'expected one of [commander, guild_commander]',
          ),
        );
      });

      test('ECO-17 rejects a price for something that is not sold', () {
        expect(
          () => parseFixtures(economy: {'camp: 450': 'castle: 450'}),
          throwsDataError(
            'economy.yaml',
            'prices.castle',
            'castle',
            'not a unit or weapon type',
          ),
        );
      });
    });

    group('objects', () {
      test('MAP-40 rejects an object armor type not in armor_types', () {
        expect(
          () => parseFixtures(
            terrain: {
              'armor_type: structure, blocks_los: true':
                  'armor_type: stone, blocks_los: true',
            },
          ),
          throwsDataError(
            'terrain.yaml',
            'objects.wall.armor_type',
            'stone',
            'not in combat.yaml armor_types',
          ),
        );
      });
    });

    group('actions', () {
      test('UNIT-38 rejects an unknown action', () {
        expect(
          () =>
              parseFixtures(units: {'actions: [heal]': 'actions: [heal, fly]'}),
          throwsDataError(
            'units.yaml',
            'units.medic.actions[1]',
            'fly',
            'unknown, expected one of capture, push, build, repair, heal, '
                'observe',
          ),
        );
      });

      test('UNIT-38 accepts an action that costs exactly ap_max', () {
        expect(
          () => parseFixtures(
            battle: {'contribution_ap: 4': 'contribution_ap: 20'},
          ),
          returnsNormally,
        );
      });

      test('UNIT-38 rejects a capture contribution above ap_max', () {
        expect(
          () => parseFixtures(
            battle: {'contribution_ap: 4': 'contribution_ap: 21'},
          ),
          throwsDataError(
            'units.yaml',
            'units.commander.actions',
            'capture',
            'costs 21.0 AP up front, more than its ap_max 20.0',
          ),
        );
      });

      test('UNIT-38 rejects a push contribution above ap_max', () {
        expect(
          () => parseFixtures(
            combat: {'contribution_ap: 3': 'contribution_ap: 21'},
          ),
          throwsDataError(
            'units.yaml',
            'units.commander.actions',
            'push',
            'costs 21.0 AP up front, more than its ap_max 20.0',
          ),
        );
      });

      test('UNIT-38 rejects a repair above ap_max', () {
        expect(
          () => parseFixtures(
            combat: {'repair:  { ap: 9,': 'repair:  { ap: 25,'},
          ),
          throwsDataError(
            'units.yaml',
            'units.engineer.actions',
            'repair',
            'costs 25.0 AP up front, more than its ap_max 20.0',
          ),
        );
      });

      test('UNIT-38 rejects a heal above ap_max', () {
        expect(
          () => parseFixtures(units: {'heal_ap: 6': 'heal_ap: 30'}),
          throwsDataError(
            'units.yaml',
            'units.medic.role.heal_ap',
            30.0,
            'at most ap_max 20.0',
          ),
        );
      });

      test('UNIT-38 rejects an observe above ap_max', () {
        expect(
          () => parseFixtures(units: {'ap: 8, can_move': 'ap: 28, can_move'}),
          throwsDataError(
            'units.yaml',
            'units.scout.actions',
            'observe',
            'costs 28.0 AP up front, more than its ap_max 20.0',
          ),
        );
      });

      test('UNIT-38 rejects a construction above ap_max', () {
        expect(
          () => parseFixtures(
            terrain: {'ap: 9, build_time_s: 250': 'ap: 22, build_time_s: 250'},
          ),
          throwsDataError(
            'units.yaml',
            'units.engineer.actions',
            'build',
            'costs 22.0 AP up front, more than its ap_max 20.0',
          ),
        );
      });

      test('UNIT-38 rejects a healer without a heal', () {
        expect(
          () => parseFixtures(
            units: {'heal: 15, heal_ap: 6, heal_range_m: 15, ': ''},
          ),
          throwsDataError(
            'units.yaml',
            'units.medic.role.heal_ap',
            null,
            'missing: it lists heal',
          ),
        );
      });

      test('UNIT-35 rejects a heal without heal_ap', () {
        expect(
          () => parseFixtures(units: {'heal: 15, heal_ap: 6, ': 'heal: 15, '}),
          throwsDataError(
            'units.yaml',
            'units.medic.role.heal_ap',
            null,
            'missing',
          ),
        );
      });

      test('UNIT-38 rejects a scout without an observe role', () {
        expect(
          () => parseFixtures(
            units: {
              'reports_to_radio: true, observe: { vision_bonus_m: 20, '
                      'duration_s: 600, ap: 8, can_move: false } }':
                  'reports_to_radio: true }',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.scout.role.observe',
            null,
            'missing: it lists observe',
          ),
        );
      });

      test('UNIT-38 rejects a builder without constructions', () {
        expect(
          () => parseFixtures(
            units: {
              'role: { build: [wall, bridge], repair: true }':
                  'role: { repair: true }',
            },
          ),
          throwsDataError(
            'units.yaml',
            'units.engineer.role.build',
            null,
            'missing: it lists build',
          ),
        );
      });

      test('UNIT-38 rejects a build that is not a construction', () {
        expect(
          () => parseFixtures(
            units: {'build: [wall, bridge]': 'build: [wall, tree]'},
          ),
          throwsDataError(
            'units.yaml',
            'units.engineer.role.build[1]',
            'tree',
            'not a construction of terrain.yaml objects',
          ),
        );
      });

      test('UNIT-38 rejects a build of an unknown object', () {
        expect(
          () => parseFixtures(
            units: {'build: [wall, bridge]': 'build: [tower, bridge]'},
          ),
          throwsDataError(
            'units.yaml',
            'units.engineer.role.build[0]',
            'tower',
            'not a construction of terrain.yaml objects',
          ),
        );
      });
    });

    group('teams', () {
      test('SOC-20 a battle has two teams or more', () {
        expect(
          () => parseFixtures(battle: {'  count: 3': '  count: 1'}),
          throwsDataError('battle.yaml', 'teams.count', 1, 'must be 2 or more'),
        );
      });

      test('UNIT-31 every battle starts with full AP and HP and base '
          'morale', () {
        expect(
          () => parseFixtures(battle: {'restore_hp: full': 'restore_hp: half'}),
          throwsDataError(
            'battle.yaml',
            'battle_start.restore_hp',
            'half',
            'must be full',
          ),
        );
      });

      test('AI-07 a fire chance is from 0 to 1 and checks come at an '
          'interval above 0', () {
        expect(
          () =>
              parseFixtures(battle: {'fire_chance: 0.25': 'fire_chance: 1.5'}),
          throwsDataError(
            'battle.yaml',
            'server_managed.fire_chance',
            1.5,
            'must be from 0 to 1',
          ),
        );
        expect(
          () =>
              parseFixtures(battle: {'fire_chance: 0.25': 'fire_chance: -0.1'}),
          throwsDataError(
            'battle.yaml',
            'server_managed.fire_chance',
            -0.1,
            'must be from 0 to 1',
          ),
        );
        expect(
          () => parseFixtures(
            battle: {'check_interval_s: 600': 'check_interval_s: 0'},
          ),
          throwsDataError(
            'battle.yaml',
            'server_managed.check_interval_s',
            0,
            'must be above 0',
          ),
        );
      });

      test('ECO-07 a bought unit arrives with no negative AP', () {
        expect(
          () => parseFixtures(battle: {'arrival_ap: 4': 'arrival_ap: -1'}),
          throwsDataError(
            'battle.yaml',
            'purchase.arrival_ap',
            -1,
            'must be 0 or more',
          ),
        );
        expect(
          parseFixtures(battle: {'arrival_ap: 4': 'arrival_ap: 0'})
              .battle
              .purchase
              .arrivalAp,
          equals(0),
        );
      });

      test('SOC-03 a newcomer is offered at least one guild', () {
        expect(
          () =>
              parseFixtures(battle: {'guilds_offered: 3': 'guilds_offered: 0'}),
          throwsDataError(
            'battle.yaml',
            'newcomers.guilds_offered',
            0,
            'must be 1 or more',
          ),
        );
      });
    });
  });
}
