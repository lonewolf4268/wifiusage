import 'package:material_ui/material_ui.dart';

import '../models/vnstat_models.dart';
import '../utils/app_palette.dart';
import '../utils/formatters.dart';
import 'sparkline.dart';

/// Top Neo-Terminal telemetry HUD card displaying monthly total, live rates,
/// trend sparkline, Rx/Tx ratio bar, and projected month-end pace.
class HeroTelemetryBanner extends StatelessWidget {
  const HeroTelemetryBanner({
    super.key,
    required this.data,
    required this.month,
    required this.previousMonth,
    required this.monthDelta,
    required this.downRate,
    required this.upRate,
    required this.projectedMonthTotal,
  });

  final VnstatData data;
  final TrafficEntry? month;
  final TrafficEntry? previousMonth;
  final double? monthDelta;
  final double downRate;
  final double upRate;
  final int projectedMonthTotal;

  static const _tabular = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final monthlyTotals =
    data.months.map((e) => e.total.toDouble()).toList(growable: false);
    final deltaUp = (monthDelta ?? 0) >= 0;

    final rx = month?.rx ?? 0;
    final tx = month?.tx ?? 0;
    final total = month?.total ?? 0;
    final rxRatio = total > 0 ? (rx / total).clamp(0.0, 1.0) : 0.5;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.heroStart, palette.heroEnd],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.heroBorder),
        boxShadow: [
          BoxShadow(
            color: AppPalette.dark.accent.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Text(
                  'THIS MONTH · ${formatMonthYear(DateTime.now()).toUpperCase()}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppPalette.dark.total.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.circle,
                      size: 7,
                      color: AppPalette.dark.total,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '↓ ${formatRate(downRate)}   ↑ ${formatRate(upRate)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatBytes(total),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: Colors.white,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Month-end pace ~${formatBytes(projectedMonthTotal)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontFamily: 'monospace',
                        fontFeatures: _tabular,
                      ),
                    ),
                  ],
                ),
              ),
              if (monthDelta != null && previousMonth != null) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: (deltaUp
                        ? AppPalette.dark.warning
                        : AppPalette.dark.total)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (deltaUp
                          ? AppPalette.dark.warning
                          : AppPalette.dark.total)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '${deltaUp ? '▲' : '▼'} ${monthDelta!.abs().toStringAsFixed(1)}% vs ${formatShortMonth(previousMonth!.date)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      fontFeatures: _tabular,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          if (monthlyTotals.length >= 2)
            Sparkline(
              values: monthlyTotals,
              color: AppPalette.dark.accent,
              height: 44,
            )
          else
            Text(
              'Collecting monthly samples for trend line…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.65),
                fontFamily: 'monospace',
              ),
            ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  Expanded(
                    flex: (rxRatio * 1000).round().clamp(1, 999),
                    child: Container(color: AppPalette.dark.download),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    flex: ((1 - rxRatio) * 1000).round().clamp(1, 999),
                    child: Container(color: AppPalette.dark.upload),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text(
                '↓ Download: ${formatBytes(rx)} (${(rxRatio * 100).toStringAsFixed(0)}%)',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppPalette.dark.download,
                  fontFamily: 'monospace',
                  fontFeatures: _tabular,
                ),
              ),
              Text(
                '↑ Upload: ${formatBytes(tx)} (${((1 - rxRatio) * 100).toStringAsFixed(0)}%)',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppPalette.dark.upload,
                  fontFamily: 'monospace',
                  fontFeatures: _tabular,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}