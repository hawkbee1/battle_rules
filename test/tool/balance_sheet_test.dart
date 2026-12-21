import 'dart:async';

import 'package:test/test.dart';

import '../../tool/balance_sheet.dart' as balance_sheet;
import '../helpers/plan_data.dart';

void main() {
  group('balance sheet', () {
    /// The lines the tool prints when run with [args].
    List<String> run(List<String> args) {
      final printed = <String>[];
      runZoned(
        () => balance_sheet.main(args),
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => printed.add(line),
        ),
      );
      return printed.single.split('\n');
    }

    /// The row of [unit] in [sheet], as its cells.
    List<String> row(List<String> sheet, String unit) => sheet
        .firstWhere((line) => line.startsWith('| $unit |'))
        .split('|')
        .map((cell) => cell.trim())
        .where((cell) => cell.isNotEmpty)
        .toList();

    test('M7 Issue 31 prints one row per unit type of the plan data', () {
      final sheet = run(const []);
      final types = parsePlanData().units.unitTypes.keys;

      expect(sheet, hasLength(types.length + 2));
      for (final type in types) {
        expect(sheet.where((line) => line.startsWith('| $type |')), [
          isNotEmpty,
        ], reason: type);
      }
    });

    test("decisions 266 and 267 a soldier's 10 AP move, 30 AP shots, sight, "
        'range, camouflage and peek', () {
      expect(row(run(const []), 'soldier'), [
        'soldier',
        '10',
        '6',
        '30',
        '30',
        '10',
        '60',
      ]);
    });

    test('prints a dash for what an unarmed unit or a boat on grass lacks', () {
      final sheet = run(const []);

      expect(row(sheet, 'radio'), ['radio', '50', '-', '80', '-', '0', '-']);
      expect(row(sheet, 'boat')[1], '-');
      expect(row(sheet, 'boat').last, '-');
    });

    test('reads the plan folder given as its argument', () {
      expect(run(const [planPath]), run(const []));
    });
  });
}
