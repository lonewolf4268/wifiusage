import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../models/network_info.dart';
import '../models/wifi_link_info.dart';
import '../services/network_service.dart';
import '../services/speed_history_service.dart';
import '../utils/app_palette.dart';
import '../utils/formatters.dart';
import 'panel.dart';
import 'sparkline.dart';

class NetworkCard extends StatelessWidget {
  const NetworkCard({
    super.key,
    required this.localInterfaces,
    required this.publicInfo,
    required this.networkLoading,
    required this.speedRunning,
    required this.speedStatus,
    required this.speedResult,
    required this.speedError,
    required this.onRunSpeedTest,
    required this.onCancelSpeedTest,
    required this.onRefreshNetwork,
    this.wifiLink,
    this.speedHistory = const [],
    this.onClearSpeedHistory,
  });

  final List<({String name, String address})> localInterfaces;
  final PublicNetworkInfo? publicInfo;
  final bool networkLoading;
  final bool speedRunning;
  final String speedStatus;
  final SpeedTestResult? speedResult;
  final String? speedError;
  final VoidCallback onRunSpeedTest;
  final VoidCallback onCancelSpeedTest;
  final VoidCallback onRefreshNetwork;
  final WifiLinkInfo? wifiLink;
  final List<SpeedTestResult> speedHistory;
  final VoidCallback? onClearSpeedHistory;

  void _copyIp(BuildContext context, String label, String value) {
    if (value == '—' || value.isEmpty) return;
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Copied $label ($value)'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    final primaryLocal = localInterfaces.isEmpty ? null : localInterfaces.first;
    final localIp = primaryLocal?.address ?? '—';
    final localLabel =
    primaryLocal == null ? 'Local IP' : 'Local (${primaryLocal.name})';
    final publicIp =
    (publicInfo == null || publicInfo!.ip.isEmpty) ? '—' : publicInfo!.ip;
    final place = publicInfo?.place ?? '';
    final isp = publicInfo?.isp ?? '';
    final subtitle = [
      if (place.isNotEmpty) place,
      if (isp.isNotEmpty) isp,
    ].join(' · ');

    return Panel(
      title: 'Network & Speed',
      subtitle: networkLoading
          ? 'Probing network info…'
          : (subtitle.isEmpty ? 'Public location unavailable' : subtitle),
      accent: palette.total,
      trailing: networkLoading
          ? const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      )
          : IconButton(
        icon: Icon(Icons.sync_rounded, size: 18, color: palette.mutedText),
        tooltip: 'Refresh IP & location',
        onPressed: onRefreshNetwork,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wifiLink != null && wifiLink!.connected) ...[
            _WifiSignalStrip(link: wifiLink!),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: localLabel,
                  value: localIp,
                  accent: palette.textPrimary,
                  onTap: primaryLocal == null
                      ? null
                      : () => _copyIp(context, localLabel, localIp),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  label: 'Public IP',
                  value: publicIp,
                  accent: palette.accent,
                  onTap: publicIp == '—'
                      ? null
                      : () => _copyIp(context, 'Public IP', publicIp),
                ),
              ),
            ],
          ),
          if (speedRunning || speedResult != null || speedHistory.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildSpeedSection(theme, palette),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: speedRunning ? null : onRunSpeedTest,
                  icon: const Icon(Icons.speed_rounded, size: 18),
                  label: Text(
                    speedResult == null && speedHistory.isEmpty
                        ? 'Run speed test'
                        : 'Test again',
                  ),
                ),
              ),
              if (speedRunning) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: onCancelSpeedTest,
                  child: const Text('Cancel'),
                ),
              ],
            ],
          ),
          if (speedError != null) ...[
            const SizedBox(height: 10),
            Text(
              speedError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.negative,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpeedSection(ThemeData theme, AppPalette palette) {
    if (speedRunning) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.chipTrack,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    speedStatus.isEmpty ? 'Preparing…' : speedStatus,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(minHeight: 4),
            ),
          ],
        ),
      );
    }

    final latest =
        speedResult ?? (speedHistory.isEmpty ? null : speedHistory.last);
    if (latest == null) return const SizedBox.shrink();

    final baseline = SpeedHistoryService.computeBaseline(speedHistory);
    final deltaPct = baseline?.downloadDeltaPercent(latest.downloadMbps);
    final downSeries =
    speedHistory.map((e) => e.downloadMbps).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _MiniStat(
                label: 'Download',
                value: formatMbps(latest.downloadMbps),
                accent: palette.download,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MiniStat(
                label: 'Upload',
                value: formatMbps(latest.uploadMbps),
                accent: palette.upload,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MiniStat(
                label: 'Ping',
                value: '${latest.latencyMs} ms',
                accent: palette.total,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Tested ${formatIsoDate(latest.measuredAt)} ${formatClock(latest.measuredAt)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.mutedText,
                  fontFamily: 'monospace',
                  fontSize: 11,
                ),
              ),
            ),
            if (deltaPct != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: (deltaPct >= 0 ? palette.positive : palette.warning)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${deltaPct >= 0 ? '+' : ''}${deltaPct.toStringAsFixed(0)}% vs avg',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: deltaPct >= 0 ? palette.positive : palette.warning,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                ),
              ),
          ],
        ),
        if (downSeries.length >= 2 && baseline != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: palette.chipTrack,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'HISTORY (${baseline.count}) · AVG ${formatMbps(baseline.avgDownloadMbps)}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedText,
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (onClearSpeedHistory != null)
                      InkWell(
                        onTap: onClearSpeedHistory,
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            'Clear',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: palette.mutedText,
                              fontFamily: 'monospace',
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Sparkline(
                  values: downSeries,
                  color: palette.download,
                  height: 28,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _WifiSignalStrip extends StatelessWidget {
  const _WifiSignalStrip({required this.link});

  final WifiLinkInfo link;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final pct = link.effectivePercent;
    final ratio = pct == null ? 0.6 : (pct / 100).clamp(0.0, 1.0);
    final signalColor = pct == null
        ? palette.accent
        : pct >= 60
        ? palette.positive
        : pct >= 35
        ? palette.warning
        : palette.negative;

    final meta = [
      if (link.signalDbm != null) '${link.signalDbm} dBm',
      if (pct != null) '$pct%',
      if (link.bandLabel != null) link.bandLabel!,
      if (link.linkRateMbps != null) '${link.linkRateMbps!.round()} Mbps',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: palette.chipTrack,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.wifi_rounded, size: 15, color: signalColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  link.ssid ?? link.interfaceName,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                link.qualityLabel.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: signalColor,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              meta,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.mutedText,
                fontFamily: 'monospace',
                fontSize: 11,
              ),
            ),
          ],
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 4,
              color: signalColor,
              backgroundColor: palette.border,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.accent,
    this.onTap,
  });

  final String label;
  final String value;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: palette.chipTrack,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.mutedText,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onTap != null)
                Icon(Icons.copy_rounded, size: 12, color: palette.mutedText),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: content,
      ),
    );
  }
}