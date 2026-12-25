import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/models/vnstat_models.dart';
import 'package:wifi_usage/utils/formatters.dart';

Map<String, dynamic> sampleJson() => {
      'interfaces': [
        {
          'name': 'wlp1s0',
          'updated': {
            'date': {'year': 2026, 'month': 12, 'day': 25},
            'time': {'hour': 6, 'minute': 47},
          },
          'traffic': {
            'total': {'rx': 10340332, 'tx': 3368194},
            'fiveminute': [
              {
                'id': 1,
                'date': {'year': 2026, 'month': 12, 'day': 25},
                'time': {'hour': 6, 'minute': 5},
                'rx': 1000,
                'tx': 200,
              },
              {
                'id': 2,
                'date': {'year': 2026, 'month': 12, 'day': 25},
                'time': {'hour': 6, 'minute': 10},
                'rx': 2000,
                'tx': 400,
              }
            ],
            'top': [
              {
                'id': 1,
                'date': {'year': 2026, 'month': 12, 'day': 25},
                'rx': 9899642,
                'tx': 2717334,
              }
            ],
            'year': [
              {
                'id': 1,
                'date': {'year': 2026},
                'rx': 9899642,
                'tx': 2717334,
              }
            ],
            'hour': [
              {
                'id': 1,
                'date': {'year': 2026, 'month': 12, 'day': 25},
                'time': {'hour': 6, 'minute': 0},
                'rx': 105062607,
                'tx': 18276487,
              },
              {
                'id': 2,
                'date': {'year': 2026, 'month': 12, 'day': 25},
                'time': {'hour': 7, 'minute': 0},
                'rx': 837662858,
                'tx': 27448553,
              }
            ],
            'month': [
              {
                'id': 1,
                'date': {'year': 2026, 'month': 12},
                'rx': 9899642,
                'tx': 2717334,
              }
            ],
            'day': [
              {
                'id': 1,
                'date': {'year': 2026, 'month': 12, 'day': 25},
                'rx': 9899642,
                'tx': 2717334,
              }
            ],
          },
        }
      ]
    };

void main() {
  group('formatBytes', () {
    test('formats bytes and units', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(1023), '1023 B');
      expect(formatBytes(1024), '1.0 KiB');
      expect(formatBytes(1536), '1.5 KiB');
      expect(formatBytes(1024 * 1024), '1.0 MiB');
      expect(formatBytes((5.5 * 1024 * 1024).round()), '5.5 MiB');
      expect(formatBytes(-10), '0 B');
    });

    test('formats connection speeds', () {
      expect(formatMbps(0.5), '500 Kbps');
      expect(formatMbps(85.24), '85.2 Mbps');
      expect(formatMbps(1234.5), '1.23 Gbps');
    });
  });

  group('VnstatParser', () {
    test('parses hourly, daily and monthly entries plus totals', () {
      final data = VnstatParser.parse(sampleJson());
      expect(data.interfaceName, 'wlp1s0');
      expect(data.totalRx, 10340332);
      expect(data.totalTx, 3368194);
      expect(data.fiveMinutes, hasLength(2));
      expect(data.fiveMinutes.first.date.minute, 5);
      expect(data.lastFiveMinutes(1).single.rx, 2000);
      expect(data.topDays, hasLength(1));
      expect(data.years, hasLength(1));
      expect(data.years.single.date.year, 2026);
      expect(data.years.single.date.month, 1);
      expect(data.hours, hasLength(2));
      expect(data.hours.first.date.hour, 6);
      expect(data.lastHours(24), hasLength(2));
      expect(data.lastHours(1).single.rx, 837662858);
      expect(data.months, hasLength(1));
      expect(data.days, hasLength(1));
      expect(data.entryForMonth(2026, 12)?.rx, 9899642);
      expect(data.entryForDay(DateTime(2026, 12, 25))?.tx, 2717334);
    });

    test('merge keeps non-empty parts from either side', () {
      final full = VnstatParser.parse(sampleJson());
      final empty =
          VnstatData(interfaceName: '', updated: DateTime(2026, 12, 25));
      final merged = VnstatParser.merge(full, empty);
      expect(merged.interfaceName, 'wlp1s0');
      expect(merged.hours, hasLength(2));
      expect(merged.months, hasLength(1));
      expect(merged.days, hasLength(1));
      expect(merged.totalRx, 10340332);
    });
  });
}
