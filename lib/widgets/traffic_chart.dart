import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/vnstat_models.dart';
import '../utils/app_palette.dart';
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

class TrafficChart extends StatefulWidget {
  const TrafficChart({
    super.key,
    required this.entries,
    required this.metric,
    this.labelBuilder,
    this.tooltipLabelBuilder,
    this.height = 280,
  });

  final List<TrafficEntry> entries;
  final ChartMetric metric;

  /// Axis-label formatter (e.g. hour labels for a 24-hour view).
  final String Function(TrafficEntry entry)? labelBuilder;

  /// Optional fuller formatter used in hover tooltips.
  final String Function(TrafficEntry entry)? tooltipLabelBuilder;

  final double height;

  @override
  State<TrafficChart> createState() => _TrafficChartState();
}

class _TrafficChartState extends State<TrafficChart> {
  static const _tabular = [FontFeature.tabularFigures()];
  int? _touchedIndex;

  @override
  void didUpdateWidget(covariant TrafficChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries.length != widget.entries.length ||
        oldWidget.metric != widget.metric) {
      _touchedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final entries = widget.entries;
    final metric = widget.metric;

    if (entries.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'No data recorded for this view yet',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.mutedText,
              fontFamily: 'monospace',
            ),
          ),
        ),
      );
    }

    final seriesValues = entries.map(metric.value).toList(growable: false);
    final maxValue = seriesValues.fold<double>(0, math.max);
    final totalValue = seriesValues.fold<double>(0, (sum, v) => sum + v);
    final avgValue = totalValue / entries.length;

    final color = switch (metric) {
      ChartMetric.download => palette.download,
      ChartMetric.upload => palette.upload,
      ChartMetric.total => palette.total,
    };

    final step = math.max(1, (entries.length / 6).ceil());
    final rodWidth = entries.length >= 24
        ? 7.0
        : entries.length > 10
        ? 11.0
        : 16.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _StatPill(
                  label: 'PEAK',
                  value: formatBytes(maxValue),
                  color: color,
                ),
                _StatPill(
                  label: 'AVG',
                  value: formatBytes(avgValue),
                  color: palette.mutedText,
                ),
                _StatPill(
                  label: 'SUM',
                  value: formatBytes(totalValue),
                  color: palette.textPrimary,
                ),
              ],
            ),
            if (metric == ChartMetric.total)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _LegendDot(color: palette.download, label: '↓ Rx'),
                  const SizedBox(width: 10),
                  _LegendDot(color: palette.upload, label: '↑ Tx'),
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: widget.height,
          child: BarChart(
            BarChartData(
              maxY: maxValue <= 0 ? 1 : maxValue * 1.15,
              alignment: BarChartAlignment.spaceAround,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxValue > 0 ? maxValue / 4 : null,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: palette.border.withValues(alpha: 0.7),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                ),
              ),
              borderData: FlBorderData(
                show: true,
                border: Border(
                  bottom: BorderSide(color: palette.border),
                ),
              ),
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
                    reservedSize: 66,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        formatBytes(value, decimals: 0),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedText,
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final index = value.round();
                      if ((value - index).abs() > 0.01 ||
                          index < 0 ||
                          index >= entries.length) {
                        return const SizedBox.shrink();
                      }
                      final isLast = index == entries.length - 1;
                      if (index % step != 0 && !isLast) {
                        return const SizedBox.shrink();
                      }
                      if (!isLast &&
                          (entries.length - 1 - index) < (step * 0.5)) {
                        return const SizedBox.shrink();
                      }
                      final label = widget.labelBuilder?.call(entries[index]) ??
                          '${entries[index].date.day}';
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _touchedIndex == index
                                ? palette.textPrimary
                                : palette.mutedText,
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            fontWeight: _touchedIndex == index
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontFeatures: _tabular,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                handleBuiltInTouches: true,
                touchCallback: (event, response) {
                  final next = (!event.isInterestedForInteractions ||
                      response == null ||
                      response.spot == null)
                      ? null
                      : response.spot!.touchedBarGroupIndex;
                  if (next != _touchedIndex) {
                    setState(() => _touchedIndex = next);
                  }
                },
                touchTooltipData: BarTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  tooltipBorderRadius: BorderRadius.circular(10),
                  tooltipBorder: BorderSide(color: palette.borderBright),
                  getTooltipColor: (_) => palette.heroStart,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    if (groupIndex < 0 || groupIndex >= entries.length) {
                      return null;
                    }
                    final entry = entries[groupIndex];
                    final header =
                        widget.tooltipLabelBuilder?.call(entry) ??
                            widget.labelBuilder?.call(entry) ??
                            formatShortDate(entry.date);
                    return BarTooltipItem(
                      '$header\n',
                      const TextStyle(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      children: [
                        TextSpan(
                          text: '↓ ${formatBytes(entry.rx)}\n',
                          style: TextStyle(
                            color: AppPalette.dark.download,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                        TextSpan(
                          text: '↑ ${formatBytes(entry.tx)}\n',
                          style: TextStyle(
                            color: AppPalette.dark.upload,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            fontSize: 11.5,
                          ),
                        ),
                        TextSpan(
                          text: 'Σ ${formatBytes(entry.total)}',
                          style: TextStyle(
                            color: AppPalette.dark.total,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              barGroups: [
                for (var i = 0; i < entries.length; i++)
                  _buildGroup(
                    index: i,
                    entry: entries[i],
                    metric: metric,
                    color: color,
                    palette: palette,
                    width: rodWidth,
                    isHighlighted: _touchedIndex == i,
                  ),
              ],
            ),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          ),
        ),
      ],
    );
  }

  BarChartGroupData _buildGroup({
    required int index,
    required TrafficEntry entry,
    required ChartMetric metric,
    required Color color,
    required AppPalette palette,
    required double width,
    required bool isHighlighted,
  }) {
    final rx = entry.rx.toDouble();
    final tx = entry.tx.toDouble();
    final total = rx + tx;

    if (metric == ChartMetric.total) {
      return BarChartGroupData(
        x: index,
        barRods: [
          BarChartRodData(
            toY: total,
            width: width,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            borderSide: isHighlighted
                ? BorderSide(color: palette.textPrimary, width: 1.2)
                : BorderSide.none,
            rodStackItems: total <= 0
                ? const []
                : [
              BarChartRodStackItem(
                0,
                rx,
                palette.download
                    .withValues(alpha: isHighlighted ? 1.0 : 0.88),
              ),
              BarChartRodStackItem(
                rx,
                total,
                palette.upload
                    .withValues(alpha: isHighlighted ? 1.0 : 0.88),
              ),
            ],
          ),
        ],
      );
    }

    final val = metric.value(entry);
    return BarChartGroupData(
      x: index,
      barRods: [
        BarChartRodData(
          toY: val,
          width: width,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          borderSide: isHighlighted
              ? BorderSide(color: palette.textPrimary, width: 1.2)
              : BorderSide.none,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color,
              color.withValues(alpha: isHighlighted ? 0.62 : 0.35),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(
              text: value,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppPalette.of(context).mutedText,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}