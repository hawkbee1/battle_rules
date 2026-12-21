import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

import '../../helpers/fixtures.dart';

void main() {
  group(UnitsData, () {
    late UnitsData units;

    setUp(() {
      units = UnitsData.parse(readFixture('units.yaml'));
    });

    test('reads the version and every unit type in file order', () {
      expect(units.version, 3);
      expect(units.unitTypes.keys, [
        'commander',
        'engineer',
        'scout',
        'medic',
        'radio',
        'camp',
        'hq',
        'jeep',
        'tank',
        'helicopter',
        'boat',
        'test_unit',
      ]);
    });

    test('reads the stats, hit box and weapons of a unit type', () {
      final jeep = units.unitTypes['jeep']!;

      expect(jeep.id, 'jeep');
      expect(jeep.category, 'vehicle');
      expect(jeep.movement.movementClass, 'wheeled');
      expect(jeep.armorType, 'light_vehicle');
      expect(
        [jeep.hitBox.width, jeep.hitBox.length, jeep.hitBox.height],
        [2, 4, 1.5],
      );
      final stats = jeep.stats;
      expect(stats.weight, 4);
      expect(stats.hp, 150);
      expect(stats.apMax, 20);
      expect(stats.apPerM, 0.25);
      expect(stats.attack, 8);
      expect(stats.defense, 6);
      expect(stats.moveSpeed, 25);
      expect(stats.visionRange, 120);
      expect(jeep.weapons.defaultWeapon, 'rifle');
      expect(jeep.weapons.allowed, ['rifle']);
      expect(jeep.actions, {UnitAction.capture, UnitAction.push});
    });

    test('MAP-51 reads the camouflage of a unit type', () {
      expect(units.unitTypes['commander']!.camouflageM, 10);
    });

    test('reads the defaults of a unit type without role or flags', () {
      final jeep = units.unitTypes['jeep']!;

      expect(jeep.capabilities, isEmpty);
      expect(jeep.canFly, isFalse);
      expect(jeep.canSail, isFalse);
      expect(jeep.flight, isNull);
      expect(jeep.life.permadeath, isTrue);
      expect(jeep.life.purchasableBy, isNull);
      expect(jeep.life.leadsSection, isFalse);
      expect(jeep.life.onePerTeam, isFalse);
      expect(jeep.life.forSale, isTrue);
      expect(jeep.owner, UnitOwnership.ownSection);
      expect(jeep.movement.unitInPath, UnitInPath.stopsBefore);
      expect(jeep.movement.fallCrushes, isFalse);
      expect(jeep.storagePlace, isNull);
      expect(jeep.camouflageM, 0);
      expect(jeep.life.countsInSectionCap, isTrue);
      expect(jeep.life.storable, isTrue);
      expect(jeep.life.healable, isTrue);
      expect(jeep.role.build, isEmpty);
      expect(jeep.role.repair, isFalse);
      expect(jeep.life.transportable, isTrue);
    });

    test('reads a flying unit and its flight times', () {
      final helicopter = units.unitTypes['helicopter']!;

      expect(helicopter.canFly, isTrue);
      expect(helicopter.canSail, isFalse);
      expect(helicopter.flight?.landTimeS, 6);
      expect(helicopter.flight?.takeOffTimeS, 7);
    });

    test('reads a water-only unit with no ground movement class', () {
      final boat = units.unitTypes['boat']!;

      expect(boat.canSail, isTrue);
      expect(boat.movement.movementClass, isNull);
      expect(boat.role.maxTotalWeight, 4);
      expect(boat.role.maxUnitWeight, 2);
    });

    test('UNIT-03 reads an unarmed unit: no default, nothing allowed', () {
      final radio = units.unitTypes['radio']!;

      expect(radio.weapons.defaultWeapon, isNull);
      expect(radio.weapons.allowed, isEmpty);
      expect(radio.actions, isEmpty);
      expect(radio.life.purchasableBy, 'commander');
      expect(radio.role.relayRange, 120);
      expect(radio.role.sharesWith, 'all_sections_of_team');
      expect(radio.life.transportable, isFalse);
    });

    test('UNIT-38 reads the actions and role values of each unit type', () {
      final types = units.unitTypes;
      final engineer = types['engineer']!;
      final observe = types['scout']!.role.observe!;
      final medic = types['medic']!;

      expect(engineer.actions, {UnitAction.build, UnitAction.repair});
      expect(engineer.role.build, ['wall', 'bridge']);
      expect(engineer.role.repair, isTrue);
      expect(types['scout']!.role.reportsToRadio, isTrue);
      expect(observe.visionBonusM, 20);
      expect(observe.durationS, 600);
      expect(observe.ap, 8);
      expect(observe.canMove, isFalse);
      expect(medic.heal?.hp, 15);
      expect(medic.heal?.ap, 6);
      expect(medic.heal?.rangeM, 15);
      expect(medic.heal?.earnsMoney, isTrue);
      expect(types['commander']!.role.auraRadius, 25);
      expect(types['commander']!.life.permadeath, isFalse);
      expect(types['commander']!.life.leadsSection, isTrue);
      expect(types['commander']!.life.forSale, isFalse);
    });

    test('reads the section and storage flags of the guild camp', () {
      final camp = units.unitTypes['camp']!;

      expect(camp.owner, UnitOwnership.guildChief);
      expect(camp.storagePlace, StoragePlaceRule.guild);
      expect(camp.life.countsInSectionCap, isFalse);
      expect(camp.life.storable, isFalse);
      expect(camp.actions, isEmpty);
      expect(camp.heal, isNull);
    });

    test('decision 265 reads the HQ as a unit type and its components', () {
      final hq = units.unitTypes['hq']!;

      expect(hq.owner, UnitOwnership.teamManager);
      expect(hq.life.onePerTeam, isTrue);
      expect(hq.life.forSale, isFalse);
      expect(hq.life.storable, isFalse);
      expect(hq.life.healable, isFalse);
      expect(hq.life.transportable, isFalse);
      expect(hq.storagePlace, StoragePlaceRule.sectionsWithoutGuild);
      expect(hq.movement.movementClass, 'push');
      expect(hq.movement.unitInPath, UnitInPath.endsOrder);
      expect(hq.movement.fallCrushes, isTrue);
      expect(hq.weapons.defaultWeapon, isNull);
      expect(hq.stats.hp, 800);
      expect(hq.stats.visionRange, 25);
      expect(
        [hq.hitBox.width, hq.hitBox.length, hq.hitBox.height],
        [15, 18, 6],
      );
      expect([hq.heal?.hp, hq.heal?.ap, hq.heal?.rangeM], [16, 7, 12]);
    });

    test('refuses an unknown owner, path rule or storage place', () {
      for (final (from, to) in [
        ('owner: team_manager', 'owner: nobody'),
        ('unit_in_path: ends_order', 'unit_in_path: flies_over'),
        ('storage_place: sections_without_guild', 'storage_place: anywhere'),
      ]) {
        final text = readFixture('units.yaml').replaceFirst(from, to);
        expect(
          () => UnitsData.parse(text),
          throwsA(
            isA<GameDataException>().having(
              (error) => error.toString(),
              'message',
              contains('unknown, expected one of'),
            ),
          ),
          reason: from,
        );
      }
    });

    test('UNIT-17 reads the commander levels and the section size rule', () {
      final progression = units.progression;

      expect(progression.commanderLevels.maxLevel, 4);
      expect(progression.commanderLevels.sectionXp, [0, 100, 300, 600]);
      expect(progression.sectionSize.capAtLevel1, 4);
      expect(progression.sectionSize.extraUnitEveryLevels, 3);
      expect(progression.sectionSize.maxUnitsFactor, 2);
      expect(progression.guildSize.sectionsAtLevel1, 2);
      expect(progression.guildSize.extraSectionEveryLevels, 2);
      expect(progression.guildCreationMinLevel, 3);
    });

    test('reads the XP rules', () {
      final progression = units.progression;
      final xp = progression.xpSources;

      expect(
        [
          xp.hit,
          xp.kill,
          xp.roleAction,
          xp.capture,
          xp.hqHit,
          xp.hqDestruction,
        ],
        [1, 10, 3, 40, 4, 12],
      );
      expect(progression.targetScalingCap, 2.5);
      expect(progression.diminishing.windowS, 300);
      expect(progression.diminishing.factorPerRepeat, 0.25);
      expect(progression.diminishing.sameSpotRadiusM, 5);
      expect(progression.friendlyHitsGiveXp, isFalse);
      expect(progression.victoryXp, 4);
      expect(progression.sectionXpShare, 0.1);
    });

    test('UNIT-23 reads the default evolution tree and extra stats', () {
      final trees = units.trees;

      expect(trees.statCapOfBase, 2);
      expect(trees.defaultTree.stats, ['hp', 'attack']);
      expect(trees.defaultTree.stepBonus, 0.25);
      expect(trees.defaultTree.costBase, 50);
      expect(trees.extraStats, {
        'radio': ['relay_range'],
      });
    });

    test('UNIT-23 reads no extra stats when there are no overrides', () {
      final text = readFixture('units.yaml', {
        '  overrides:\n    radio: { extra_stats: [relay_range] }\n': '',
      });

      expect(UnitsData.parse(text).trees.extraStats, isEmpty);
    });

    test('rejects an unknown capability', () {
      final text = readFixture('units.yaml', {
        'capabilities: [flying]': 'capabilities: [digging]',
      });

      expect(
        () => UnitsData.parse(text),
        throwsDataError(
          'units.yaml',
          'units.helicopter.capabilities[0]',
          'digging',
          'unknown, expected one of flying, sail',
        ),
      );
    });
  });
}
