import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/vnstat_models.dart';
import '../utils/formatters.dart';

enum ChartMetric { download, upload, total }

extension ChartMetricX on ChartMetric {
  String get label => switch (this) {
        ChartMetric.download => 'Download',
        ChartMetric.upload => 'Upload',
        ChartMetric.total => 'Total',
      };

  double value(TrafficEntry entry) => switch (this) {
        ChartMetric.download => entry.rx.toDouble(),
        ChartMetric.upload => entry.tx.toDouble(),
        ChartMetric.total => entry.total.toDouble(),
      };
}

class TrafficChart extends StatelessWidget {
  const TrafficChart({
    super.key,
    required this.entries,
    required this.metric,
    this.labelBuilder,
  });

  final List<TrafficEntry> entries;
  final ChartMetric metric;

  /// Optional axis-label formatter (e.g. hour labels for a 24-hour view).
  final String Function(TrafficEntry entry)? labelBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (metric) {
      ChartMetric.download => theme.colorScheme.primary,
      ChartMetric.upload => theme.colorScheme.tertiary,
      ChartMetric.total => theme.colorScheme.secondary,
    };

    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text('No data yet', style: theme.textTheme.bodyMedium),
        ),
      );
    }

    final maxValue = entries.map(metric.value).fold<double>(0, math.max);
    final labelInterval =
        math.max(1, (entries.length / 6).ceil()).toDouble();

    return SizedBox(
      height: 220,
      child: BarChart(
        BarChartData(
          maxY: maxValue <= 0 ? 1 : maxValue * 1.18,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxValue > 0 ? maxValue / 4 : null,
            getDrawingHorizontalLine: (value) => FlLine(
              color: theme.colorScheme.outlineVariant,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 48,
                getTitlesWidget: (value, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    formatBytes(value, decimals: 0),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                interval: labelInterval,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= entries.length) {
                    return const SizedBox.shrink();
                  }
                  final label = labelBuilder?.call(entries[index]) ??
                      '${entries[index].date.day}';
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(label, style: theme.textTheme.labelSmall),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < entries.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: metric.value(entries[i]),
                    width: 10,
                    borderRadius: BorderRadius.circular(3),
                    color: color,
                  ),
                ],
              ),
          ],
          barTouchData: BarTouchData(enabled: true),
        ),
      ),
    );
  }
}
