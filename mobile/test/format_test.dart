import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/utils/format.dart';

void main() {
  group('formatMoney', () {
    test('groups thousands and drops the cents', () {
      expect(formatMoney(0), '\$0');
      expect(formatMoney(999), '\$999');
      expect(formatMoney(1234), '\$1,234');
      expect(formatMoney(1234567.4), '\$1,234,567');
      expect(formatMoney(1000000), '\$1,000,000');
    });

    test('rounds to the nearest dollar', () {
      expect(formatMoney(1234.4), '\$1,234');
      expect(formatMoney(1234.6), '\$1,235');
    });

    test('shows cents when asked', () {
      expect(formatMoney(1234.5, cents: true), '\$1,234.50');
      expect(formatMoney(5, cents: true), '\$5.00');
      expect(formatMoney(0.999, cents: true), '\$1.00');
    });

    test('puts the minus sign before the dollar sign', () {
      expect(formatMoney(-1500), '-\$1,500');
      expect(formatMoney(-0.2), '\$0');
      expect(formatMoney(-0.001, cents: true), '\$0.00');
    });

    test('shows a dash for what is missing', () {
      expect(formatMoney(null), notAvailable);
      expect(formatMoney(double.nan), notAvailable);
      expect(formatMoney(double.infinity), notAvailable);
      expect(notAvailable, '\u2014');
    });
  });

  group('formatCompactMoney', () {
    test('keeps small amounts whole', () {
      expect(formatCompactMoney(0), '\$0');
      expect(formatCompactMoney(999), '\$999');
    });

    test('uses K, M and B', () {
      expect(formatCompactMoney(1000), '\$1K');
      expect(formatCompactMoney(1234), '\$1.2K');
      expect(formatCompactMoney(15600), '\$15.6K');
      expect(formatCompactMoney(1500000), '\$1.5M');
      expect(formatCompactMoney(2000000000), '\$2B');
    });

    test('moves to the next unit instead of showing 1000K', () {
      expect(formatCompactMoney(999960), '\$1M');
    });

    test('keeps the sign and shows a dash for what is missing', () {
      expect(formatCompactMoney(-15600), '-\$15.6K');
      expect(formatCompactMoney(null), notAvailable);
    });
  });

  group('formatNumber', () {
    test('groups thousands', () {
      expect(formatNumber(0), '0');
      expect(formatNumber(1234567), '1,234,567');
      expect(formatNumber(999), '999');
    });

    test('shows at most the decimals asked for, without trailing zeros', () {
      expect(formatNumber(7.5, 2), '7.5');
      expect(formatNumber(20, 1), '20');
      expect(formatNumber(100, 2), '100');
      expect(formatNumber(8.333333, 2), '8.33');
      expect(formatNumber(1234.5, 1), '1,234.5');
      expect(formatNumber(10.04, 1), '10');
    });

    test('rounds to whole numbers by default', () {
      expect(formatNumber(41.4), '41');
      expect(formatNumber(41.6), '42');
    });

    test('handles negatives and the sign of a rounded zero', () {
      expect(formatNumber(-1234.5, 1), '-1,234.5');
      expect(formatNumber(-0.4), '0');
    });

    test('shows a dash for what is missing', () {
      expect(formatNumber(null), notAvailable);
      expect(formatNumber(double.nan, 2), notAvailable);
    });
  });

  group('formatKg, formatPercent and formatScore', () {
    test('formatKg shows up to two decimals', () {
      expect(formatKg(20.4), '20.4 kg');
      expect(formatKg(1200), '1,200 kg');
      expect(formatKg(0.125), '0.13 kg');
      expect(formatKg(null), notAvailable);
    });

    test('formatPercent keeps the decimals it is asked for', () {
      expect(formatPercent(75), '75%');
      expect(formatPercent(99.1, 1), '99.1%');
      expect(formatPercent(50, 1), '50.0%');
      expect(formatPercent(null), notAvailable);
    });

    test('formatScore always has one decimal', () {
      expect(formatScore(61.5), '61.5');
      expect(formatScore(0), '0.0');
      expect(formatScore(100), '100.0');
      expect(formatScore(null), notAvailable);
    });
  });

  group('pluralize', () {
    test('uses the singular for one and the plural for everything else', () {
      expect(pluralize(1, 'piece'), '1 piece');
      expect(pluralize(0, 'piece'), '0 pieces');
      expect(pluralize(3, 'piece'), '3 pieces');
      expect(pluralize(2, 'entry', 'entries'), '2 entries');
      expect(pluralize(1200, 'kilogram'), '1,200 kilograms');
    });
  });

  group('dates', () {
    final noon = DateTime(2026, 11, 17, 12, 0, 0); // local time, so the output does not depend on the zone

    test('formatDate and formatDateTime use a short, fixed layout', () {
      expect(formatDate(DateTime(2026, 11, 3, 9, 5)), 'Nov 3, 2026');
      expect(formatDateTime(DateTime(2026, 11, 3, 9, 5)), 'Nov 3, 2026, 9:05 AM');
      expect(formatDateTime(DateTime(2026, 1, 20, 15, 4)), 'Jan 20, 2026, 3:04 PM');
    });

    test('the 12-hour clock has no hour 0', () {
      expect(formatDateTime(DateTime(2026, 6, 1, 0, 7)), 'Jun 1, 2026, 12:07 AM');
      expect(formatDateTime(DateTime(2026, 6, 1, 12, 0)), 'Jun 1, 2026, 12:00 PM');
    });

    test('read ISO strings and show a dash for what cannot be read', () {
      expect(formatDate('not a date'), notAvailable);
      expect(formatDate(''), notAvailable);
      expect(formatDate(null), notAvailable);
      expect(formatDate(42), notAvailable);
      expect(formatDate(DateTime.utc(2026, 11, 17, 12).toIso8601String()), contains('2026'));
    });

    test('formatRelative counts back from now', () {
      DateTime ago(Duration d) => noon.subtract(d);
      expect(formatRelative(ago(const Duration(seconds: 10)), now: noon), 'just now');
      expect(formatRelative(ago(const Duration(seconds: 44)), now: noon), 'just now');
      expect(formatRelative(ago(const Duration(seconds: 45)), now: noon), '1 min ago');
      expect(formatRelative(ago(const Duration(seconds: 60)), now: noon), '1 min ago');
      expect(formatRelative(ago(const Duration(seconds: 90)), now: noon), '2 min ago');
      expect(formatRelative(ago(const Duration(minutes: 5)), now: noon), '5 min ago');
      expect(formatRelative(ago(const Duration(minutes: 59)), now: noon), '59 min ago');
      expect(formatRelative(ago(const Duration(hours: 3)), now: noon), '3 h ago');
      expect(formatRelative(ago(const Duration(hours: 20)), now: noon), '20 h ago');
      expect(formatRelative(ago(const Duration(hours: 23)), now: noon), '23 h ago');
      expect(formatRelative(ago(const Duration(hours: 24)), now: noon), '1 d ago');
      expect(formatRelative(ago(const Duration(days: 2)), now: noon), '2 d ago');
    });

    test('formatRelative falls back to the date after a week, and for the far future', () {
      expect(formatRelative(noon.subtract(const Duration(days: 9)), now: noon), 'Nov 8, 2026');
      expect(formatRelative(noon.add(const Duration(days: 3)), now: noon), 'Nov 20, 2026, 12:00 PM');
    });

    test('formatRelative accepts ISO strings and shows a dash for the unreadable', () {
      final now = DateTime.utc(2026, 11, 17, 12);
      expect(formatRelative('2026-11-17T11:55:00Z', now: now), '5 min ago');
      expect(formatRelative('garbage', now: now), notAvailable);
      expect(formatRelative(null, now: now), notAvailable);
    });
  });
}
