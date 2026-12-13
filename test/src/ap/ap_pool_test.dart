import 'package:battle_rules/battle_rules.dart';
import 'package:test/test.dart';

import '../../helpers/plan_data.dart';

const _hour = Duration(hours: 1);

/// A synthetic pool: 10 AP at most, 2 AP per hour, [value] AP at time 0.
ApPool _pool(double value) => ApPool(
  max: 10,
  recoveryDelayS: 1800,
  value: value,
  updatedAt: Duration.zero,
);

void main() {
  group(ApPool, () {
    test('rejects a non-positive maximum or a delay under one second', () {
      expect(
        () => ApPool(max: 0, recoveryDelayS: 3600, value: 0, updatedAt: _hour),
        throwsArgumentError,
      );
      expect(
        () => ApPool(max: 5, recoveryDelayS: 0, value: 0, updatedAt: _hour),
        throwsArgumentError,
      );
    });

    test('COMBAT-01 rejects a value outside [0, max]', () {
      expect(() => _pool(-1), throwsArgumentError);
      expect(() => _pool(10.5), throwsArgumentError);
    });

    test('full starts at the maximum', () {
      final pool = ApPool.full(max: 10, recoveryDelayS: 1800, at: _hour);

      expect(pool.value, 10);
      expect(pool.updatedAt, _hour);
      expect(pool.max, 10);
      expect(pool.recoveryDelayS, 1800);
    });

    test('ECO-07 arriving holds the arrival AP, never above the maximum', () {
      final pool = ApPool.arriving(
        max: 10,
        recoveryDelayS: 1800,
        ap: 4,
        at: _hour,
      );

      expect(pool.value, equals(4));
      expect(pool.updatedAt, equals(_hour));
      expect(pool.max, equals(10));
      expect(
        ApPool.arriving(max: 3, recoveryDelayS: 1800, ap: 4, at: _hour).value,
        equals(3),
      );
      expect(
        () => ApPool.arriving(max: 10, recoveryDelayS: 1, ap: -1, at: _hour),
        throwsArgumentError,
      );
    });

    test('COMBAT-02 a bought unit recovers from 10 AP at the battle rate', () {
      final data = parsePlanData();
      final pool = ApPool.arriving(
        max: data.battle.ap.max,
        recoveryDelayS: data.battle.ap.recoveryDelayS,
        ap: data.battle.purchase.arrivalAp,
        at: Duration.zero,
      );

      expect(pool.apAt(Duration.zero), equals(10));
      expect(pool.apAt(_hour * 5), equals(15));
      expect(pool.apAt(_hour * 30), equals(30));
    });

    test('COMBAT-02 recovers at a constant rate, up to the maximum', () {
      final pool = _pool(1);

      expect(pool.apAt(Duration.zero), 1);
      expect(pool.apAt(const Duration(minutes: 30)), 2);
      expect(pool.apAt(_hour), 3);
      expect(pool.apAt(_hour * 10), 10);
    });

    test('COMBAT-02 recovers one AP per recovery_delay_s', () {
      final pool = ApPool(
        max: 10,
        recoveryDelayS: 60,
        value: 0,
        updatedAt: Duration.zero,
      );

      expect(pool.apAt(const Duration(seconds: 59)), closeTo(59 / 60, 1e-12));
      expect(pool.apAt(const Duration(seconds: 60)), 1);
      expect(pool.apAt(const Duration(minutes: 5)), 5);
      expect(pool.recoveredIn(const Duration(minutes: 3)), 3);
      expect(pool.timeToRecover(3), const Duration(minutes: 3));
      expect(pool.timeToRecover(0), Duration.zero);
      expect(pool.timeToRecover(-2), Duration.zero);
    });

    test('COMBAT-02 the default delay of the data is one AP per hour', () {
      final data = parsePlanData();
      final pool = ApPool(
        max: 30,
        recoveryDelayS: data.battle.ap.recoveryDelayS,
        value: 0,
        updatedAt: Duration.zero,
      );

      expect(data.battle.ap.recoveryDelayS, 3600);
      expect(pool.apAt(_hour), 1);
    });

    test('COMBAT-02 the battle setting overrides the file', () {
      final data = parsePlanData();
      final own = data.settingsWith({
        'ap': {'recovery_delay_s': 1},
      });
      final pool = ApPool(
        max: 30,
        recoveryDelayS: own.ap.recoveryDelayS,
        value: 0,
        updatedAt: Duration.zero,
      );

      expect(pool.apAt(const Duration(seconds: 5)), 5);
      expect(data.battle.ap.recoveryDelayS, 3600);
    });

    test('HQ-34 a stored unit recovers at the battle rate, up to its '
        'maximum', () {
      final data = parsePlanData();
      final soldier = data.units.unitTypes['soldier']!;
      final delayS = data.battle.ap.recoveryDelayS;
      final empty = ApPool(
        max: soldier.stats.apMax,
        recoveryDelayS: delayS,
        value: 0,
        updatedAt: Duration.zero,
      );

      expect(empty.apAt(_hour), Duration.secondsPerHour / delayS);
      expect(empty.apAt(_hour * 1000), soldier.stats.apMax);
    });

    test('before a pending payment it spares only what that payment does '
        'not need', () {
      // Paid at 2 h, after waiting: empty then.
      final pending = ApPool(
        max: 10,
        recoveryDelayS: 1800,
        value: 1,
        updatedAt: _hour * 2,
      );

      expect(pending.apAt(_hour * 2), 1);
      expect(pending.apAt(const Duration(minutes: 90)), 0);
      expect(pending.apAt(_hour), 0);
    });

    group('pay', () {
      test('pays at once and keeps the rest', () {
        final paid = _pool(6).pay(4, Duration.zero)!;

        expect(paid.value, 2);
        expect(paid.updatedAt, Duration.zero);
      });

      test('COMBAT-06 refuses a cost the pool does not hold now', () {
        expect(_pool(3.9).pay(4, Duration.zero), isNull);
      });

      test('COMBAT-06 pays once the missing AP have come back', () {
        // 1 AP and one every half hour: 4 AP at 1.5 h.
        expect(_pool(1).pay(4, _hour), isNull);
        final paid = _pool(1).pay(4, _hour * 1.5)!;

        expect(paid.value, 0);
        expect(paid.updatedAt, _hour * 1.5);
      });

      test('COMBAT-06 orders given together share the AP the unit has', () {
        final first = _pool(5).pay(4, Duration.zero)!;

        expect(first.pay(2, Duration.zero), isNull);
        expect(first.pay(1, Duration.zero)!.value, 0);
      });

      test(
        'before a pending payment it pays from what that payment spares',
        () {
          final pending = ApPool(
            max: 10,
            recoveryDelayS: 1800,
            value: 3,
            updatedAt: _hour,
          );
          final paid = pending.pay(1, Duration.zero)!;

          expect(paid.apAt(_hour), 2);
        },
      );
    });

    test('withValue keeps the maximum and the rate', () {
      final pool = _pool(3).withValue(7, _hour);

      expect(pool.value, 7);
      expect(pool.updatedAt, _hour);
      expect(pool.max, 10);
      expect(pool.recoveryDelayS, 1800);
    });
  });
}
