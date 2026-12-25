import 'package:material_ui/material_ui.dart';

import '../models/vnstat_models.dart';
import '../models/wifi_link_info.dart';
import '../utils/app_palette.dart';
import '../utils/formatters.dart';
import 'sparkline.dart';

/// Top Neo-Terminal telemetry HUD card displaying active billing-cycle total,
/// live rates, Wi-Fi link badge, trend sparkline, Rx/Tx ratio bar, and pace.
class HeroTelemetryBanner extends StatelessWidget {
  const HeroTelemetryBanner({
    super.key,
    required this.data,
    required this.cycle,
    required this.cycleEntry,
    required this.previousEntry,
    required this.cycleDelta,
    required this.downRate,
    required this.upRate,
    required this.projectedTotal,
    this.wifiLink,
  });

  final VnstatData data;
  final BillingCycle cycle;
  final TrafficEntry? cycleEntry;
  final TrafficEntry? previousEntry;
  final double? cycleDelta;
  final double downRate;
  final double upRate;
  final int projectedTotal;
  final WifiLinkInfo? wifiLink;

  static const _tabular = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final monthlyTotals =
    data.months.map((e) => e.total.toDouble()).toList(growable: false);
    final deltaUp = (cycleDelta ?? 0) >= 0;

    final rx = cycleEntry?.rx ?? 0;
    final tx = cycleEntry?.tx ?? 0;
    final total = cycleEntry?.total ?? 0;
    final rxRatio = total > 0 ? (rx / total).clamp(0.0, 1.0) : 0.5;

    final cycleLabel = cycle.isCalendarMonth
        ? 'THIS MONTH · ${formatMonthYear(cycle.start).toUpperCase()}'
        : 'CYCLE · ${formatShortDate(cycle.start)} – ${formatShortDate(cycle.endInclusive)}';

    final link = wifiLink;
    final signalPct = link?.effectivePercent;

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
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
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
                      cycleLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Text(
                      '${cycle.daysRemaining}d left',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppPalette.dark.accent,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (link != null && link.connected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.wifi_rounded,
                            size: 13,
                            color: AppPalette.dark.accent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            [
                              link.ssid ?? link.interfaceName,
                              if (signalPct != null) '$signalPct%',
                              if (link.bandLabel != null) link.bandLabel!,
                            ].join(' · '),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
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
                      '${cycle.isCalendarMonth ? 'Month-end' : 'Cycle-end'} pace ~${formatBytes(projectedTotal)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontFamily: 'monospace',
                        fontFeatures: _tabular,
                      ),
                    ),
                  ],
                ),
              ),
              if (cycleDelta != null && previousEntry != null) ...[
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
                    '${deltaUp ? '▲' : '▼'} ${cycleDelta!.abs().toStringAsFixed(1)}% vs prev',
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
              height: 42,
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