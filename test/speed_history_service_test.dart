import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/services/network_service.dart';
import 'package:wifi_usage/services/speed_history_service.dart';

SpeedTestResult _result(double down, int ping) => SpeedTestResult(
      downloadMbps: down,
      uploadMbps: down / 2,
      latencyMs: ping,
      measuredAt: DateTime(2026, 12, 25, 10, ping),
    );

void main() {
  late Directory tempDir;
  late String path;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('speed_history');
    path = '${tempDir.path}/speed_history.json';
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('append persists results and reloads them', () async {
    final service = SpeedHistoryService(filePath: path);
    await service.append(_result(80, 12));
    await service.append(_result(90, 10));

    final loaded = await service.load();
    expect(loaded, hasLength(2));
    expect(loaded.last.downloadMbps, 90);
    expect(loaded.last.latencyMs, 10);
  });

  test('trims history to the configured maximum', () async {
    final service = SpeedHistoryService(filePath: path, maxEntries: 3);
    for (var i = 0; i < 5; i++) {
      await service.append(_result(50.0 + i, 10 + i));
    }

    final loaded = await service.load();
    expect(loaded, hasLength(3));
    expect(loaded.first.downloadMbps, 52); // oldest two were dropped
    expect(loaded.last.downloadMbps, 54);
  });

  test('clear removes the stored history', () async {
    final service = SpeedHistoryService(filePath: path);
    await service.append(_result(70, 15));
    await service.clear();

    expect(await File(path).exists(), isFalse);
    expect(await service.load(), isEmpty);
  });

  test('baseline averages the recorded samples', () {
    final baseline = SpeedHistoryService.computeBaseline([
      _result(100, 20),
      _result(200, 10),
    ]);
    expect(baseline, isNotNull);
    expect(baseline!.count, 2);
    expect(baseline.avgDownloadMbps, 150);
    expect(baseline.avgUploadMbps, 75);
    expect(baseline.avgLatencyMs, 15);
    expect(SpeedHistoryService.computeBaseline(const []), isNull);
  });
}
