import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/vnstat_models.dart';
import '../utils/app_palette.dart';
import '../utils/formatters.dart';
import 'panel.dart';

/// Displays 24-hour activity patterns, day-part distribution, all-time totals,
/// and CSV/JSON export actions.
class ActivityInsightsPanel extends StatelessWidget {
  const ActivityInsightsPanel({
    super.key,
    required this.data,
    required this.exporting,
    required this.onExportCsv,
    required this.onExportJson,
  });

  final VnstatData data;
  final bool exporting;
  final VoidCallback onExportCsv;
  final VoidCallback onExportJson;

  static const _tabular = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    final sums = List<double>.filled(24, 0);
    final counts = List<int>.filled(24, 0);
    for (final entry in data.hours) {
      final h = entry.date.hour;
      if (h >= 0 && h < 24) {
        sums[h] += entry.total.toDouble();
        counts[h]++;
      }
    }

    final hourlyAvg = List<double>.generate(
      24,
          (h) => counts[h] == 0 ? 0 : sums[h] / counts[h],
      growable: false,
    );
    final maxHourAvg = hourlyAvg.fold<double>(0, math.max);

    var peakHour = 0;
    for (var h = 1; h < 24; h++) {
      if (hourlyAvg[h] > hourlyAvg[peakHour]) peakHour = h;
    }

    final night = _rangeSum(hourlyAvg, 0, 6);
    final morning = _rangeSum(hourlyAvg, 6, 12);
    final afternoon = _rangeSum(hourlyAvg, 12, 18);
    final evening = _rangeSum(hourlyAvg, 18, 24);
    final daySum = night + morning + afternoon + evening;

    String pct(double part) =>
        daySum <= 0 ? '0%' : '${(part / daySum * 100).round()}%';

    final peakWindow =
        '${peakHour.toString().padLeft(2, '0')}:00–${((peakHour + 1) % 24).toString().padLeft(2, '0')}:00';

    return Panel(
      title: 'Activity & Export',
      tag: data.hours.isEmpty ? 'no hourly' : 'peak $peakWindow',
      accent: palette.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data.hours.isEmpty)
            Text(
              'Not enough hourly samples yet to profile your busiest hours.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.mutedText,
                fontFamily: 'monospace',
              ),
            )
          else ...[
            SizedBox(
              height: 46,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var h = 0; h < 24; h++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Tooltip(
                          message:
                          '${h.toString().padLeft(2, '0')}:00 · ${formatBytes(hourlyAvg[h])} avg',
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: maxHourAvg <= 0
                                  ? 0.08
                                  : (hourlyAvg[h] / maxHourAvg).clamp(0.08, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: h == peakHour
                                      ? palette.accent
                                      : hourlyAvg[h] >= maxHourAvg * 0.65
                                      ? palette.download
                                      .withValues(alpha: 0.78)
                                      : palette.upload
                                      .withValues(alpha: 0.45),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final label in const ['00h', '06h', '12h', '18h', '23h'])
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.mutedText,
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _BlockChip(label: 'Night', value: pct(night)),
                _BlockChip(label: 'Morning', value: pct(morning)),
                _BlockChip(label: 'Afternoon', value: pct(afternoon)),
                _BlockChip(label: 'Evening', value: pct(evening)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: palette.chipTrack,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ALL-TIME TRACKED',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedText,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '↓ ${formatBytes(data.totalRx)}  ·  ↑ ${formatBytes(data.totalTx)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.mutedText,
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatBytes(data.totalBytes),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: palette.accent,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    fontFeatures: _tabular,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: exporting ? null : onExportCsv,
                  icon: const Icon(Icons.table_chart_outlined, size: 16),
                  label: const Text('Export CSV'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: exporting ? null : onExportJson,
                  icon: const Icon(Icons.data_object_rounded, size: 16),
                  label: const Text('Export JSON'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static double _rangeSum(List<double> values, int start, int end) {
    var total = 0.0;
    for (var i = start; i < end; i++) {
      total += values[i];
    }
    return total;
  }
}

class _BlockChip extends StatelessWidget {
  const _BlockChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: palette.chipTrack,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label ',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: palette.mutedText,
                fontFamily: 'monospace',
                fontSize: 10.5,
              ),
            ),
            TextSpan(
              text: value,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: palette.textPrimary,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}