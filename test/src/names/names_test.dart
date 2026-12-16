import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

void main() {
  group('stableHash', () {
    test('is FNV-1a 32-bit over UTF-8', () {
      expect(stableHash(''), equals(0x811c9dc5));
      expect(stableHash('a'), equals(0xe40c292c));
      expect(stableHash('foobar'), equals(0xbf9cf968));
    });
  });

  group('drawn names', () {
    test('UNIT-45: a unit draws a known name from its ID', () {
      expect(
        drawnUnitName('se6fd4425f0075f96d513ff46df0477b-commander'),
        equals('Tavares'),
      );
      expect(
        drawnUnitName('s8ce8c694e6cdda6408a12565d280744-commander'),
        equals('Zubiri'),
      );
      expect(drawnUnitName('unit-1'), equals('Silva'));
      expect(drawnUnitName('été'), equals('Varga'));
    });

    test('UNIT-46: a section draws a known call sign from its ID', () {
      expect(
        drawnSectionName('se6fd4425f0075f96d513ff46df0477b'),
        equals('Bastion'),
      );
      expect(
        drawnSectionName('s8ce8c694e6cdda6408a12565d280744'),
        equals('Glacier'),
      );
    });

    test('the same ID draws the same name', () {
      expect(drawnUnitName('unit-7'), equals(drawnUnitName('unit-7')));
      expect(drawnSectionName('s-7'), equals(drawnSectionName('s-7')));
    });

    test('a drawn name is a valid given name', () {
      for (var i = 0; i < 500; i++) {
        expect(checkedName(drawnUnitName('unit-$i')), isNotNull);
        expect(checkedName(drawnSectionName('s-$i')), isNotNull);
      }
    });
  });

  group('checkedName', () {
    test('Q-UNIT-34: trims a name', () {
      expect(checkedName('  Big Joe '), equals('Big Joe'));
    });

    test('Q-UNIT-34: an empty name gives back the drawn one', () {
      expect(checkedName(''), isNull);
      expect(checkedName('   '), isNull);
    });

    test('Q-UNIT-34: takes 24 characters once trimmed', () {
      expect(checkedName(' ${'x' * maxNameLength} '), equals('x' * 24));
    });

    test('Q-UNIT-34: refuses 25 characters once trimmed', () {
      expect(() => checkedName('x' * 25), throwsFormatException);
    });

    test('Q-UNIT-34: refuses a control character', () {
      expect(() => checkedName('a\nb'), throwsFormatException);
      expect(() => checkedName('a\u0000b'), throwsFormatException);
      expect(() => checkedName('a\u007fb'), throwsFormatException);
      expect(() => checkedName('a\u0085b'), throwsFormatException);
    });

    test(
      'Q-UNIT-34: refuses a bidirectional override or a zero-width mark',
      () {
        for (final hidden in [
          '\u202e',
          '\u200b',
          '\u2066',
          '\ufeff',
          '\u00ad',
        ]) {
          expect(
            () => checkedName('Joe${hidden}x'),
            throwsFormatException,
            reason: hidden.runes.first.toRadixString(16),
          );
        }
      },
    );

    test('takes letters of any language', () {
      expect(checkedName('Éloïse 李'), equals('Éloïse 李'));
    });
  });
}
