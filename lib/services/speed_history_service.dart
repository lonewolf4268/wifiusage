import 'dart:convert';
import 'dart:io';

import 'network_service.dart';

class SpeedBaseline {
  const SpeedBaseline({
    required this.avgDownloadMbps,
    required this.avgUploadMbps,
    required this.avgLatencyMs,
    required this.count,
  });

  final double avgDownloadMbps;
  final double avgUploadMbps;
  final int avgLatencyMs;
  final int count;

  double? downloadDeltaPercent(double currentMbps) {
    if (avgDownloadMbps <= 0 || count < 2) return null;
    return (currentMbps - avgDownloadMbps) / avgDownloadMbps * 100;
  }
}

/// Persists recent speed test results to `$XDG_DATA_HOME/wifi_usage/speed_history.json`.
class SpeedHistoryService {
  SpeedHistoryService({this.filePath, this.maxEntries = 20});

  final String? filePath;
  final int maxEntries;

  File get _file {
    if (filePath != null) return File(filePath!);
    final home = Platform.environment['HOME'] ?? '.';
    final dataHome =
        Platform.environment['XDG_DATA_HOME'] ?? '$home/.local/share';
    return File('$dataHome/wifi_usage/speed_history.json');
  }

  Future<List<SpeedTestResult>> load() async {
    try {
      if (!_file.existsSync()) return const [];
      final raw = await _file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final results = <SpeedTestResult>[];
      for (final item in decoded.whereType<Map>()) {
        final map = item.cast<String, dynamic>();
        final down = (map['downloadMbps'] as num?)?.toDouble();
        final up = (map['uploadMbps'] as num?)?.toDouble();
        final ping = (map['latencyMs'] as num?)?.toInt();
        final ts = DateTime.tryParse('${map['measuredAt'] ?? ''}');
        if (down != null && up != null && ping != null && ts != null) {
          results.add(
            SpeedTestResult(
              downloadMbps: down,
              uploadMbps: up,
              latencyMs: ping,
              measuredAt: ts,
            ),
          );
        }
      }
      return results;
    } catch (_) {
      return const [];
    }
  }

  Future<List<SpeedTestResult>> append(SpeedTestResult result) async {
    final existing = await load();
    final updated = [...existing, result];
    final trimmed = updated.length <= maxEntries
        ? updated
        : updated.sublist(updated.length - maxEntries);
    await _save(trimmed);
    return trimmed;
  }

  Future<void> clear() async {
    try {
      if (_file.existsSync()) {
        await _file.delete();
      }
    } catch (_) {}
  }

  Future<void> _save(List<SpeedTestResult> items) async {
    await _file.parent.create(recursive: true);
    final payload = items
        .map(
          (e) => {
        'downloadMbps': e.downloadMbps,
        'uploadMbps': e.uploadMbps,
        'latencyMs': e.latencyMs,
        'measuredAt': e.measuredAt.toIso8601String(),
      },
    )
        .toList(growable: false);
    await _file.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
    );
  }

  static SpeedBaseline? computeBaseline(List<SpeedTestResult> history) {
    if (history.isEmpty) return null;
    var sumDown = 0.0;
    var sumUp = 0.0;
    var sumPing = 0;
    for (final item in history) {
      sumDown += item.downloadMbps;
      sumUp += item.uploadMbps;
      sumPing += item.latencyMs;
    }
    return SpeedBaseline(
      avgDownloadMbps: sumDown / history.length,
      avgUploadMbps: sumUp / history.length,
      avgLatencyMs: (sumPing / history.length).round(),
      count: history.length,
    );
  }
}