// Prints the balance sheet of the game data (M7 Issue 31, decisions 266 and
// 267): per unit type, what its AP buy in moves and shots, its sight, its
// default weapon's range and its camouflage. The designer runs it after each
// change of values, and reads the ratios.
//
// Run from the package: dart run tool/balance_sheet.dart [plan folder]
// The plan folder defaults to the one of the hawkbee checkout.
// ignore_for_file: avoid_print

import 'dart:io';

import 'package:battle_rules/battle_rules.dart';

/// The Battle Team plan in the hawkbee checkout, relative to this package.
const defaultPlanPath = '../../apps/battle_team/plan';

/// The AP whose move the sheet prices on flat grass.
const moveAp = 10.0;

void main(List<String> args) {
  print(balanceSheet(readPlan(args.isEmpty ? defaultPlanPath : args.first)));
}

/// Parses the game data of the plan in [planPath].
GameData readPlan(String planPath) {
  String read(String path) => File('$planPath/$path').readAsStringSync();
  return GameData.parse(
    units: read('data/units.yaml'),
    combat: read('data/combat.yaml'),
    terrain: read('data/terrain.yaml'),
    battle: read('data/battle.yaml'),
    economy: read('milestones/economy.yaml'),
    medals: read('data/medals.yaml'),
  );
}

/// The balance sheet of [data] as a Markdown table, one row per unit type
/// of `units.yaml`, in file order:
/// - the metres it covers with [moveAp] AP on flat grass (in the air for a
///   unit that flies), `-` where it cannot go;
/// - the shots `ap.max` AP buy with its default weapon, `-` when unarmed;
/// - its sight, its default weapon's range and its camouflage, in metres;
/// - the AP of a peek: a move of one weapon range in and out on flat grass.
String balanceSheet(GameData data) {
  final ap = data.battle.ap.max;
  final cost = MovementCost(data.terrain);
  const grass = PathSample(terrainType: 'grass', slopeDegrees: 0, lengthM: 1);
  const columns = 'sight m | range m | camouflage m | peek AP';
  final rows = [
    '| unit | m for ${_n(moveAp)} AP | shots for ${_n(ap)} AP | $columns |',
    '|---|---|---|---|---|---|---|',
  ];
  for (final type in data.units.unitTypes.values) {
    final perMetre = cost.ofSample(
      Mover.unit(type, flying: type.canFly),
      grass,
    );
    final weaponId = type.weapons.defaultWeapon;
    final weapon = weaponId == null ? null : data.combat.weaponTypes[weaponId];
    final metres = perMetre == null ? null : moveAp / perMetre;
    final shots = weapon == null ? null : (ap ~/ weapon.apPerShot) * 1.0;
    final peek = weapon == null || perMetre == null
        ? null
        : 2 * weapon.rangeM * perMetre;
    final cells = [
      type.id,
      _orDash(metres),
      _orDash(shots),
      _n(type.stats.visionRange),
      _orDash(weapon?.rangeM),
      _n(type.camouflageM),
      _orDash(peek),
    ];
    rows.add('| ${cells.join(' | ')} |');
  }
  return rows.join('\n');
}

/// [value] as [_n] gives it, or `-` when there is none.
String _orDash(double? value) => value == null ? '-' : _n(value);

/// [value] with at most one decimal, and none when it is whole.
String _n(double value) {
  final rounded = (value * 10).roundToDouble() / 10;
  return rounded == rounded.truncateToDouble()
      ? rounded.toInt().toString()
      : rounded.toStringAsFixed(1);
}
