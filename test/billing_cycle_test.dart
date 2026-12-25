import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/models/vnstat_models.dart';

void main() {
  group('BillingCycle', () {
    test('calendar-month cycles start on the first', () {
      final cycle = BillingCycle.forDate(DateTime(2026, 1, 15), 1);
      expect(cycle.start, DateTime(2026, 1, 1));
      expect(cycle.endExclusive, DateTime(2026, 2, 1));
      expect(cycle.totalDays, 31);
      expect(cycle.daysRemaining, 17);
      expect(cycle.isCalendarMonth, isTrue);
      expect(cycle.key, '2026-01-01');
      expect(cycle.previous.start, DateTime(2025, 12, 1));
    });

    test('custom cycles can span two calendar months', () {
      final cycle = BillingCycle.forDate(DateTime(2026, 1, 15), 20);
      expect(cycle.start, DateTime(2025, 12, 20));
      expect(cycle.endExclusive, DateTime(2026, 1, 20));
      expect(cycle.totalDays, 31);
      expect(cycle.daysRemaining, 5);
      expect(cycle.isCalendarMonth, isFalse);
      expect(cycle.previous.start, DateTime(2025, 11, 20));
    });

    test('a cycle already started this month uses the current month', () {
      final cycle = BillingCycle.forDate(DateTime(2026, 3, 10), 3);
      expect(cycle.start, DateTime(2026, 3, 3));
      expect(cycle.endExclusive, DateTime(2026, 4, 3));
      expect(cycle.daysRemaining, 24);
    });
  });

  group('cycle summaries', () {
    test('sums only the days inside a custom cycle', () {
      final cycle = BillingCycle.forDate(DateTime(2026, 1, 15), 20);
      final data = VnstatData(
        interfaceName: 'wlp1s0',
        updated: DateTime(2026, 1, 15),
        days: [
          TrafficEntry(date: DateTime(2025, 12, 25), rx: 100, tx: 10),
          TrafficEntry(date: DateTime(2026, 1, 5), rx: 200, tx: 20),
          TrafficEntry(date: DateTime(2026, 1, 25), rx: 999, tx: 99),
        ],
      );

      expect(data.daysInCycle(cycle), hasLength(2));
      final summary = data.cycleSummary(cycle)!;
      expect(summary.rx, 300);
      expect(summary.tx, 30);
      expect(summary.total, 330);
    });

    test('calendar cycles reuse the monthly aggregate', () {
      final cycle = BillingCycle.forDate(DateTime(2026, 1, 15), 1);
      final data = VnstatData(
        interfaceName: 'wlp1s0',
        updated: DateTime(2026, 1, 15),
        months: [
          TrafficEntry(date: DateTime(2026, 1), rx: 1000, tx: 250),
        ],
        days: [
          TrafficEntry(date: DateTime(2026, 1, 10), rx: 400, tx: 100),
        ],
      );

      final summary = data.cycleSummary(cycle)!;
      expect(summary.rx, 1000);
      expect(summary.tx, 250);
    });
  });
}
