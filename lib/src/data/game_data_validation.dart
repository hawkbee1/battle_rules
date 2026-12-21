import 'package:battle_rules/src/data/battle_settings.dart';
import 'package:battle_rules/src/data/combat_data.dart';
import 'package:battle_rules/src/data/economy_data.dart';
import 'package:battle_rules/src/data/game_data_exception.dart';
import 'package:battle_rules/src/data/terrain_data.dart';
import 'package:battle_rules/src/data/units_data.dart';
import 'package:battle_rules/src/economy/money.dart';
import 'package:battle_rules/src/progression/evolution.dart';

/// The unit type whose base speed caps every flying unit's (decision 174).
const _flyingSpeedReference = 'jeep';

/// The unit type whose base speed caps every sailing unit's (decision 174).
const _sailingSpeedReference = 'tank';

/// Checks the rules between the values of the game data files (M4 Issue 2).
///
/// Throws a [GameDataException] naming the file, the key and the value of
/// the first problem found.
void validateGameData({
  required UnitsData units,
  required CombatData combat,
  required TerrainData terrain,
  required BattleSettings battle,
  required EconomyData economy,
}) {
  _checkArmorTypes(units, terrain, combat.armorTypes);
  _checkWeaponLoadouts(units, combat);
  _checkDamageTable(combat);
  _checkSizeFactors(combat);
  _checkMovementClasses(units, terrain);
  _checkTerrainColumns(terrain);
  _checkSlopeRows(terrain);
  _checkApMax(units, battle.ap.max);
  _checkRecoveryDelay(battle.ap);
  _checkHeals(units);
  _checkCamouflage(units);
  _checkOnePerTeam(units, combat.zeroHp);
  _checkProjectileSpeeds(combat);
  _checkCraterWeapons(combat);
  _checkSpeedCaps(units);
  _checkCommanderLevels(units.progression.commanderLevels);
  _checkTrees(units);
  _checkUpFrontAp(units, combat, terrain, battle);
  _checkPurchases(units, combat, economy);
  _checkTeams(battle);
  _checkBattleStart(battle.battleStart);
  _checkServerManaged(battle.serverManaged);
  _checkPurchase(battle.purchase);
}

/// Checks one battle's own settings, which an admin chose (decision 172),
/// against the shared definitions: the AP maximum, the AP recovery delay,
/// the up-front AP of the actions, the teams and the battle start.
/// `validateGameData` runs the same checks on the default settings.
///
/// Throws a [GameDataException] naming `battle.yaml`, the key and the value
/// of the first problem found.
void validateSettings({
  required UnitsData units,
  required CombatData combat,
  required TerrainData terrain,
  required BattleSettings battle,
}) {
  _checkApMax(units, battle.ap.max);
  _checkRecoveryDelay(battle.ap);
  _checkUpFrontAp(units, combat, terrain, battle);
  _checkTeams(battle);
  _checkBattleStart(battle.battleStart);
  _checkServerManaged(battle.serverManaged);
  _checkPurchase(battle.purchase);
}

Never _fail(String file, String key, Object? value, String problem) =>
    throw GameDataException(
      file: file,
      key: key,
      value: value,
      problem: problem,
    );

String _list(Iterable<String> names) => '[${names.join(', ')}]';

/// COMBAT-20, MAP-40: every unit's and every object's armor type is one of
/// `combat.yaml` armor_types.
void _checkArmorTypes(
  UnitsData units,
  TerrainData terrain,
  List<String> armorTypes,
) {
  void check(String file, String key, String armorType) {
    if (!armorTypes.contains(armorType)) {
      _fail(
        file,
        key,
        armorType,
        'not in $combatFile armor_types ${_list(armorTypes)}',
      );
    }
  }

  for (final unit in units.unitTypes.values) {
    check(unitsFile, 'units.${unit.id}.armor_type', unit.armorType);
  }
  for (final object in terrain.objects.values) {
    check(terrainFile, 'objects.${object.id}.armor_type', object.armorType);
  }
}

/// UNIT-03: the default weapon is null (unarmed, nothing allowed) or one of
/// the allowed weapons, and every allowed weapon exists.
void _checkWeaponLoadouts(UnitsData units, CombatData combat) {
  for (final unit in units.unitTypes.values) {
    final WeaponLoadout(:defaultWeapon, :allowed) = unit.weapons;
    final key = 'units.${unit.id}.weapons';
    if (defaultWeapon == null && allowed.isNotEmpty) {
      _fail(
        unitsFile,
        '$key.default',
        null,
        'an unarmed unit allows no weapon, but allowed is ${_list(allowed)}',
      );
    }
    if (defaultWeapon != null && !allowed.contains(defaultWeapon)) {
      _fail(
        unitsFile,
        '$key.default',
        defaultWeapon,
        'not in its allowed list ${_list(allowed)}',
      );
    }
    for (final (index, weapon) in allowed.indexed) {
      if (!combat.weaponTypes.containsKey(weapon)) {
        _fail(
          unitsFile,
          '$key.allowed[$index]',
          weapon,
          'not in $combatFile weapon_types',
        );
      }
    }
  }
}

/// COMBAT-23: every weapon has a `multipliers` row with every armor type.
void _checkDamageTable(CombatData combat) {
  for (final weapon in combat.weaponTypes.keys) {
    final row = combat.multipliers[weapon];
    if (row == null) {
      _fail(combatFile, 'multipliers.$weapon', null, 'missing');
    }
    for (final armor in combat.armorTypes) {
      if (!row.containsKey(armor)) {
        _fail(combatFile, 'multipliers.$weapon.$armor', null, 'missing');
      }
    }
  }
}

/// COMBAT-15: `hit_chance.size_factor` covers every armor type.
void _checkSizeFactors(CombatData combat) {
  for (final armor in combat.armorTypes) {
    if (!combat.hitChance.sizeFactor.containsKey(armor)) {
      _fail(combatFile, 'hit_chance.size_factor.$armor', null, 'missing');
    }
  }
}

/// MAP-15: every unit's ground movement class is one of `terrain.yaml`
/// movement_classes, or the `push` profile of a unit that moves like a
/// pushed relic (the HQ, decision 177), so its `ap_multiplier` column
/// exists.
void _checkMovementClasses(UnitsData units, TerrainData terrain) {
  final allowed = [...terrain.movementClasses, MovementProfile.push.name];
  for (final unit in units.unitTypes.values) {
    final movementClass = unit.movement.movementClass;
    if (movementClass != null && !allowed.contains(movementClass)) {
      _fail(
        unitsFile,
        'units.${unit.id}.movement_class',
        movementClass,
        'not in $terrainFile movement_classes or push '
            '${_list(allowed)}',
      );
    }
  }
}

/// MAP-15: every terrain's `ap_multiplier` covers every movement class and
/// profile.
void _checkTerrainColumns(TerrainData terrain) {
  for (final type in terrain.terrainTypes.values) {
    for (final mode in terrain.movementModes) {
      if (!type.apMultiplier.containsKey(mode)) {
        _fail(
          terrainFile,
          'terrain.${type.id}.ap_multiplier.$mode',
          null,
          'missing: null means impassable',
        );
      }
    }
  }
}

/// MAP-21: every movement class and profile has a `slope` row.
void _checkSlopeRows(TerrainData terrain) {
  for (final mode in terrain.movementModes) {
    if (!terrain.slope.containsKey(mode)) {
      _fail(terrainFile, 'slope.$mode', null, 'missing');
    }
  }
}

/// COMBAT-01, decision 167: every unit's `ap_max` is the one AP maximum,
/// `battle.yaml` `ap.max`. The test unit is the one exception (UNIT-44,
/// decision 239).
void _checkApMax(UnitsData units, double max) {
  for (final unit in units.unitTypes.values) {
    if (unit.id != testUnitId && unit.stats.apMax != max) {
      _fail(
        unitsFile,
        'units.${unit.id}.base.ap_max',
        unit.stats.apMax,
        'differs from $battleFile ap.max $max',
      );
    }
  }
}

/// MAP-51, decision 267: camouflage takes metres off an enemy's sight, so
/// it is never negative.
void _checkCamouflage(UnitsData units) {
  for (final unit in units.unitTypes.values) {
    if (unit.camouflageM < 0) {
      _fail(
        unitsFile,
        'units.${unit.id}.camouflage_m',
        unit.camouflageM,
        'must be 0 or more',
      );
    }
  }
}

/// UNIT-35, HQ-50: a heal restores HP, reaches some distance and costs AP
/// the healer's pool can hold, else every heal would be refused.
void _checkHeals(UnitsData units) {
  for (final unit in units.unitTypes.values) {
    final heal = unit.heal;
    if (heal == null) continue;
    final key = 'units.${unit.id}.role';
    if (heal.hp <= 0) _fail(unitsFile, '$key.heal', heal.hp, 'must be above 0');
    if (heal.rangeM <= 0) {
      _fail(unitsFile, '$key.heal_range_m', heal.rangeM, 'must be above 0');
    }
    if (heal.ap <= 0 || heal.ap > unit.stats.apMax) {
      _fail(
        unitsFile,
        '$key.heal_ap',
        heal.ap,
        'must be above 0 and at most ap_max ${unit.stats.apMax}',
      );
    }
  }
}

/// HQ-01, HQ-17, decision 265: one unit type is each team's one unit (the
/// HQ); it has no weapon, its team's manager orders it, and it is never
/// spared (decision 149): a prisoner HQ would keep its team in the battle.
void _checkOnePerTeam(UnitsData units, ZeroHpRules zeroHp) {
  final types = [
    for (final unit in units.unitTypes.values)
      if (unit.life.onePerTeam) unit,
  ];
  if (types.length != 1) {
    _fail(
      unitsFile,
      'units.*.one_per_team',
      types.map((unit) => unit.id).toList(),
      'must be true for exactly one unit type',
    );
  }
  final hq = types.single;
  if (hq.weapons.defaultWeapon != null || hq.weapons.allowed.isNotEmpty) {
    _fail(
      unitsFile,
      'units.${hq.id}.weapons',
      hq.weapons.defaultWeapon,
      'a one-per-team unit has no weapon (HQ-17)',
    );
  }
  if (hq.owner != UnitOwnership.teamManager) {
    _fail(
      unitsFile,
      'units.${hq.id}.owner',
      hq.owner.name,
      'a one-per-team unit is owned by its team (team_manager)',
    );
  }
  if (!zeroHp.neverSpared.contains(hq.category)) {
    _fail(
      combatFile,
      'zero_hp.never_spared',
      zeroHp.neverSpared,
      'must list ${hq.category}, the one-per-team unit (decision 149)',
    );
  }
}

/// COMBAT-02, decision 238: a unit gains one AP in at least one second, so
/// the delay is never zero and a unit at 0 AP is never frozen (COMBAT-06).
void _checkRecoveryDelay(ApSettings ap) {
  if (ap.recoveryDelayS < 1) {
    _fail(
      battleFile,
      'ap.recovery_delay_s',
      ap.recoveryDelayS,
      'must be at least 1 second',
    );
  }
}

/// SOC-20, SOC-03: a battle has two teams or more, and a newcomer is
/// offered at least one guild.
void _checkTeams(BattleSettings battle) {
  if (battle.teamCount < 2) {
    _fail(battleFile, 'teams.count', battle.teamCount, 'must be 2 or more');
  }
  if (battle.guildsOffered < 1) {
    _fail(
      battleFile,
      'newcomers.guilds_offered',
      battle.guildsOffered,
      'must be 1 or more',
    );
  }
}

/// AI-07: a fire chance is a chance, and checks come one after the other.
void _checkServerManaged(ServerManagedSettings settings) {
  if (settings.fireChance < 0 || settings.fireChance > 1) {
    _fail(
      battleFile,
      'server_managed.fire_chance',
      settings.fireChance,
      'must be from 0 to 1',
    );
  }
  if (settings.checkIntervalS <= 0) {
    _fail(
      battleFile,
      'server_managed.check_interval_s',
      settings.checkIntervalS,
      'must be above 0',
    );
  }
}

/// ECO-07, decision 256: a bought unit arrives with no negative AP.
void _checkPurchase(PurchaseSettings settings) {
  if (settings.arrivalAp < 0) {
    _fail(
      battleFile,
      'purchase.arrival_ap',
      settings.arrivalAp,
      'must be 0 or more',
    );
  }
}

/// UNIT-31, decision 83: every battle starts with full AP and HP and the
/// base morale; no other value has a rule.
void _checkBattleStart(BattleStart start) {
  for (final (key, value, expected) in [
    ('restore_ap', start.restoreAp, 'full'),
    ('restore_hp', start.restoreHp, 'full'),
    ('restore_morale', start.restoreMorale, 'base'),
  ]) {
    if (value != expected) {
      _fail(battleFile, 'battle_start.$key', value, 'must be $expected');
    }
  }
}

/// COMBAT-14, decision 183: every weapon that flies a first-person shot has
/// a projectile speed; indirect fire and a weapon that never misses do not.
void _checkProjectileSpeeds(CombatData combat) {
  for (final weapon in combat.weaponTypes.values) {
    if (!weapon.indirectFire &&
        !weapon.neverMisses &&
        weapon.projectileSpeedMps == null) {
      _fail(
        combatFile,
        'weapon_types.${weapon.id}.projectile_speed_mps',
        null,
        'missing: a direct-fire weapon needs it for first-person shots',
      );
    }
  }
}

/// Q-MAP-19: a weapon that deforms terrain digs a crater as wide as its
/// splash, so it needs one.
void _checkCraterWeapons(CombatData combat) {
  for (final weapon in combat.weaponTypes.values) {
    if (weapon.deformsTerrain && weapon.splashRadiusM == null) {
      _fail(
        combatFile,
        'weapon_types.${weapon.id}.splash_radius_m',
        null,
        'missing: a weapon that deforms terrain digs a crater that wide',
      );
    }
  }
}

/// Decisions 174, 178: a flying unit's base speed is at most the jeep's, a
/// sailing unit's at most the tank's.
void _checkSpeedCaps(UnitsData units) {
  final caps = [
    ('flying', (UnitType unit) => unit.canFly, _flyingSpeedReference),
    ('sailing', (UnitType unit) => unit.canSail, _sailingSpeedReference),
  ];
  for (final (kind, applies, reference) in caps) {
    final cap =
        units.unitTypes[reference]?.stats.moveSpeed ??
        _fail(
          unitsFile,
          'units.$reference',
          null,
          'missing: it caps the base speed of other units (decision 174)',
        );
    for (final unit in units.unitTypes.values.where(applies)) {
      if (unit.stats.moveSpeed > cap) {
        _fail(
          unitsFile,
          'units.${unit.id}.base.move_speed',
          unit.stats.moveSpeed,
          'a $kind unit is not faster than the $reference ($cap)',
        );
      }
    }
  }
}

/// UNIT-17: `section_xp` has `max_level` values, in increasing order.
void _checkCommanderLevels(CommanderLevels levels) {
  const key = 'progression.commander_levels.section_xp';
  final CommanderLevels(:maxLevel, :sectionXp) = levels;
  if (sectionXp.length != maxLevel) {
    _fail(
      unitsFile,
      key,
      sectionXp.length,
      'has ${sectionXp.length} values, but max_level is $maxLevel',
    );
  }
  for (var index = 1; index < sectionXp.length; index++) {
    if (sectionXp[index] <= sectionXp[index - 1]) {
      _fail(
        unitsFile,
        '$key[$index]',
        sectionXp[index],
        'not above the previous value ${sectionXp[index - 1]}',
      );
    }
  }
}

/// UNIT-22, UNIT-23: the trees raise evolvable stats only, the default
/// tree raises stats every unit has, an extra stat is a role value of its
/// type, and a step raises a stat by a positive share up to a cap of at
/// least its base.
void _checkTrees(UnitsData units) {
  final EvolutionTrees(:statCapOfBase, :defaultTree, :extraStats) = units.trees;
  if (statCapOfBase < 1) {
    _fail(unitsFile, 'trees.stat_cap_of_base', statCapOfBase, 'below 1');
  }
  if (defaultTree.stepBonus <= 0) {
    _fail(
      unitsFile,
      'trees.default.step_bonus',
      defaultTree.stepBonus,
      'not above 0',
    );
  }
  EvolvableStat evolvable(String key, String name) =>
      EvolvableStat.byKey(name) ??
      _fail(
        unitsFile,
        key,
        name,
        'not evolvable, expected one of '
        '${_list(EvolvableStat.values.map((stat) => stat.key))}',
      );
  for (final (index, name) in defaultTree.stats.indexed) {
    final key = 'trees.default.stats[$index]';
    if (evolvable(key, name).role) {
      _fail(unitsFile, key, name, 'a role value: list it in overrides');
    }
  }
  for (final MapEntry(key: typeId, value: names) in extraStats.entries) {
    final type =
        units.unitTypes[typeId] ??
        _fail(unitsFile, 'trees.overrides', typeId, 'not a unit type');
    for (final (index, name) in names.indexed) {
      final key = 'trees.overrides.$typeId.extra_stats[$index]';
      final stat = evolvable(key, name);
      final base = switch (stat) {
        EvolvableStat.relayRange => type.role.relayRange,
        EvolvableStat.auraRadius => type.role.auraRadius,
        EvolvableStat.maxTotalWeight => type.role.maxTotalWeight,
        EvolvableStat.heal => type.heal?.hp,
        _ => null,
      };
      if (base == null) {
        _fail(unitsFile, key, name, 'not a role value of $typeId');
      }
    }
  }
}

/// ECO-04 to ECO-06, ECO-17: a unit is bought by the commander or the guild
/// chief, and every listed price is a unit type's or a weapon type's.
void _checkPurchases(UnitsData units, CombatData combat, EconomyData economy) {
  const buyers = [commanderBuyer, guildChiefBuyer];
  for (final unit in units.unitTypes.values) {
    final buyer = unit.life.purchasableBy;
    if (buyer != null && !buyers.contains(buyer)) {
      _fail(
        unitsFile,
        'units.${unit.id}.purchasable_by',
        buyer,
        'expected one of ${_list(buyers)}',
      );
    }
  }
  for (final item in economy.prices.keys) {
    if (!units.unitTypes.containsKey(item) &&
        !combat.weaponTypes.containsKey(item)) {
      _fail(economyFile, 'prices.$item', item, 'not a unit or weapon type');
    }
  }
}

/// UNIT-38, decision 132: no action a unit lists costs more AP up front
/// than its `ap_max`.
void _checkUpFrontAp(
  UnitsData units,
  CombatData combat,
  TerrainData terrain,
  BattleSettings battle,
) {
  for (final unit in units.unitTypes.values) {
    for (final action in unit.actions) {
      final ap = _upFrontAp(unit, action, combat, terrain, battle);
      if (ap > unit.stats.apMax) {
        _fail(
          unitsFile,
          'units.${unit.id}.actions',
          action.name,
          'costs $ap AP up front, more than its ap_max ${unit.stats.apMax}',
        );
      }
    }
  }
}

/// The AP [unit] pays up front for [action] (COMBAT-07, COMBAT-08): a
/// contribution to a capture or push pot, the repair AP, the healer's and
/// the scout's role AP, and the dearest construction it builds.
double _upFrontAp(
  UnitType unit,
  UnitAction action,
  CombatData combat,
  TerrainData terrain,
  BattleSettings battle,
) {
  final key = 'units.${unit.id}.role';
  return switch (action) {
    UnitAction.capture => battle.capture.contributionAp,
    UnitAction.push => combat.push.contributionAp,
    UnitAction.repair => combat.actions.repair.ap,
    UnitAction.heal =>
      unit.heal?.ap ??
          _fail(unitsFile, '$key.heal_ap', null, 'missing: it lists heal'),
    UnitAction.observe =>
      unit.role.observe?.ap ??
          _fail(unitsFile, '$key.observe', null, 'missing: it lists observe'),
    UnitAction.build => _dearestConstruction(terrain, unit, key),
  };
}

double _dearestConstruction(TerrainData terrain, UnitType unit, String key) {
  final builds = unit.role.build;
  if (builds.isEmpty) {
    _fail(unitsFile, '$key.build', null, 'missing: it lists build');
  }
  var dearest = 0.0;
  for (final (index, id) in builds.indexed) {
    final construction = terrain.objects[id]?.construction;
    if (construction == null) {
      _fail(
        unitsFile,
        '$key.build[$index]',
        id,
        'not a construction of $terrainFile objects',
      );
    }
    if (construction.ap > dearest) dearest = construction.ap;
  }
  return dearest;
}
