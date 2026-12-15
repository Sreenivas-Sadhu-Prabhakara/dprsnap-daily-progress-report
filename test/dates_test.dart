import 'package:dprsnap/domain/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SiteDate.parse', () {
    test('reads a well-formed date', () {
      expect(SiteDate.parse('2026-03-10'), const SiteDate(2026, 3, 10));
    });

    test(
      'refuses a day that does not exist rather than rolling it forward',
      () {
        // DateTime(2026, 2, 30) is 2 March. A report dated 30 February must not
        // quietly become a report dated 2 March.
        expect(SiteDate.parse('2026-02-30'), isNull);
        expect(SiteDate.parse('2026-04-31'), isNull);
        expect(SiteDate.parse('2025-02-29'), isNull);
        expect(SiteDate.parse('2024-02-29'), const SiteDate(2024, 2, 29));
      },
    );

    test('refuses anything that is not YYYY-MM-DD', () {
      for (final bad in <String?>[
        null,
        '',
        '10/03/2026',
        '2026-3-10',
        '2026-13-01',
        '2026-00-10',
        '2026-03-00',
        'today',
      ]) {
        expect(SiteDate.parse(bad), isNull, reason: 'parsed $bad');
      }
    });
  });

  test('iso and label', () {
    const date = SiteDate(2026, 3, 9);
    expect(date.iso, '2026-03-09');
    expect(date.label, '9 Mar 2026');
  });

  group('daysUntil', () {
    test('counts calendar days forwards and backwards', () {
      expect(
        const SiteDate(2026, 3, 10).daysUntil(const SiteDate(2026, 3, 11)),
        1,
      );
      expect(
        const SiteDate(2026, 3, 10).daysUntil(const SiteDate(2026, 3, 10)),
        0,
      );
      expect(
        const SiteDate(2026, 3, 11).daysUntil(const SiteDate(2026, 3, 10)),
        -1,
      );
    });

    test('crosses a month and a year boundary', () {
      expect(
        const SiteDate(2026, 2, 28).daysUntil(const SiteDate(2026, 3, 1)),
        1,
      );
      expect(
        const SiteDate(2024, 2, 28).daysUntil(const SiteDate(2024, 3, 1)),
        2,
        reason: '2024 is a leap year',
      );
      expect(
        const SiteDate(2025, 12, 31).daysUntil(const SiteDate(2026, 1, 1)),
        1,
      );
    });

    test('a daylight-saving change does not swallow a day', () {
      // Counted through UTC on purpose: a 23-hour local day would otherwise
      // round down to zero and make a late report look contemporaneous.
      expect(
        const SiteDate(2026, 3, 28).daysUntil(const SiteDate(2026, 3, 29)),
        1,
      );
      expect(
        const SiteDate(2026, 10, 24).daysUntil(const SiteDate(2026, 10, 25)),
        1,
      );
    });
  });

  test('ordering', () {
    const a = SiteDate(2026, 3, 10);
    const b = SiteDate(2026, 3, 11);
    const c = SiteDate(2026, 4, 1);
    expect(a.isBefore(b), isTrue);
    expect(c.isAfter(b), isTrue);
    expect(a.isAfter(a), isFalse);
    expect(a.isBefore(a), isFalse);
    expect(<SiteDate>[c, a, b]..sort(), <SiteDate>[a, b, c]);
  });

  test('SiteDate.from takes the calendar day of a clock time', () {
    expect(
      SiteDate.from(DateTime(2026, 3, 10, 23, 59, 59)),
      const SiteDate(2026, 3, 10),
    );
    expect(SiteDate.from(DateTime(2026, 3, 11)), const SiteDate(2026, 3, 11));
  });

  test('clock and stamp labels', () {
    expect(clockLabel(DateTime(2026, 3, 10, 9, 4)), '09:04');
    expect(stampLabel(DateTime(2026, 3, 10, 18, 30)), '10 Mar 2026 18:30');
  });
}
