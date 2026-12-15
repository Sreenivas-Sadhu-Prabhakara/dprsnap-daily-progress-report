import 'package:dprsnap/domain/quantity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseThousandths', () {
    test('whole numbers and decimals, exactly', () {
      expect(Quantity.parseThousandths('12'), 12000);
      expect(Quantity.parseThousandths('12.5'), 12500);
      expect(Quantity.parseThousandths('12.05'), 12050);
      expect(Quantity.parseThousandths('12.005'), 12005);
      expect(Quantity.parseThousandths('0.1'), 100);
      expect(Quantity.parseThousandths('.5'), 500);
      expect(Quantity.parseThousandths('1,200'), 1200000);
      expect(Quantity.parseThousandths('  7 '), 7000);
    });

    test('refuses more precision than it can hold, rather than rounding', () {
      // 12.0005 MT either is or is not what arrived. Rounding it silently is
      // how a reconciliation against a challan stops adding up.
      expect(Quantity.parseThousandths('12.0005'), isNull);
      expect(Quantity.parseThousandths('12.5555'), isNull);
    });

    test('refuses rubbish', () {
      for (final bad in <String?>[
        null,
        '',
        '  ',
        'ten',
        '-5',
        '1.2.3',
        '5 MT',
        '1e3',
      ]) {
        expect(Quantity.parseThousandths(bad), isNull, reason: 'parsed $bad');
      }
    });
  });

  group('Quantity.parse', () {
    test('splits the number from the unit', () {
      final q = Quantity.parse('12.5 MT');
      expect(q!.thousandths, 12500);
      expect(q.unit, 'MT');
      expect(q.hasUnit, isTrue);
      expect(q.label, '12.5 MT');
    });

    test('a unit written against the number still comes apart', () {
      expect(Quantity.parse('200bag')!.unit, 'bag');
      expect(Quantity.parse('200bag')!.thousandths, 200000);
    });

    test('a number with no unit keeps no unit and says so', () {
      final q = Quantity.parse('12.5');
      expect(q!.hasUnit, isFalse);
      expect(q.unit, '');
      expect(
        q.label,
        '12.5 (NO UNIT)',
        reason: 'the missing unit is shown wherever the quantity is shown',
      );
    });
  });

  group('amountText', () {
    test('trims trailing zeros but never rounds', () {
      expect(const Quantity(thousandths: 12000, unit: 'MT').amountText, '12');
      expect(const Quantity(thousandths: 12500, unit: 'MT').amountText, '12.5');
      expect(
        const Quantity(thousandths: 12050, unit: 'MT').amountText,
        '12.05',
      );
      expect(
        const Quantity(thousandths: 12005, unit: 'MT').amountText,
        '12.005',
      );
      expect(const Quantity(thousandths: 0, unit: 'MT').amountText, '0');
      expect(const Quantity(thousandths: 5, unit: 'MT').amountText, '0.005');
    });
  });

  group('addition', () {
    test('adds the same unit exactly, however many times', () {
      var total = const Quantity(thousandths: 0, unit: 'MT');
      for (var i = 0; i < 1000; i++) {
        total = (total + const Quantity(thousandths: 100, unit: 'MT'))!;
      }
      expect(
        total.thousandths,
        100000,
        reason: 'a thousand 0.1 MT deliveries are exactly 100 MT',
      );
      expect(total.amountText, '100');
    });

    test('ignores the case and spacing of the unit', () {
      final sum =
          const Quantity(thousandths: 1000, unit: 'MT') +
          const Quantity(thousandths: 1000, unit: ' mt ');
      expect(sum!.thousandths, 2000);
    });

    test('refuses to add different units', () {
      final sum =
          const Quantity(thousandths: 3000, unit: 'bag') +
          const Quantity(thousandths: 2000, unit: 'MT');
      expect(sum, isNull, reason: '3 bags plus 2 MT is not a number');
    });
  });

  test('totalsByUnit keeps units apart and collects the unitless', () {
    final totals = totalsByUnit(const <Quantity>[
      Quantity(thousandths: 2000, unit: 'MT'),
      Quantity(thousandths: 500, unit: 'MT'),
      Quantity(thousandths: 200000, unit: 'bag'),
      Quantity(thousandths: 7000, unit: ''),
    ]);
    expect(totals['MT'], 2500);
    expect(totals['bag'], 200000);
    expect(
      totals[''],
      7000,
      reason:
          'unitless quantities are kept separate so they can be '
          'reported, not folded into a neighbour',
    );
  });

  test('round-trips through storage', () {
    const q = Quantity(thousandths: 12500, unit: 'MT');
    expect(Quantity.fromJson(q.toJson()), q);
    expect(
      Quantity.fromJson(<String, dynamic>{'thousandths': -1, 'unit': 'MT'}),
      isNull,
    );
    expect(Quantity.fromJson('12.5'), isNull);
    expect(Quantity.fromJson(<String, dynamic>{'thousandths': 10})!.unit, '');
  });
}
