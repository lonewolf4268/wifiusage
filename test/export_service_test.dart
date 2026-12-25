import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/models/vnstat_models.dart';
import 'package:wifi_usage/services/export_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('wifi_export');
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  VnstatData sample() {
    final now = DateTime.now();
    return VnstatData(
      interfaceName: 'wlp1s0',
      updated: now,
      totalRx: 1000,
      totalTx: 200,
      months: [
        TrafficEntry(date: DateTime(now.year, now.month), rx: 1000, tx: 200),
      ],
      days: [
        TrafficEntry(
          date: DateTime(now.year, now.month, now.day),
          rx: 600,
          tx: 120,
        ),
      ],
      hours: [
        TrafficEntry(
          date: DateTime(now.year, now.month, now.day, 6),
          rx: 100,
          tx: 20,
        ),
      ],
    );
  }

  test('exports CSV with headers and every resolution', () async {
    final service = ExportService(exportDirPath: tempDir.path);
    final file = await service.exportCsv(sample());
    expect(await file.exists(), isTrue);

    final lines = await file.readAsLines();
    expect(
      lines.first,
      'scope,timestamp,download_bytes,upload_bytes,total_bytes,'
      'download_human,upload_human,total_human',
    );
    expect(lines.any((l) => l.startsWith('monthly,')), isTrue);
    expect(lines.any((l) => l.startsWith('daily,')), isTrue);
    expect(lines.any((l) => l.startsWith('hourly,')), isTrue);
  });

  test('exports JSON with totals and nested resolutions', () async {
    final service = ExportService(exportDirPath: tempDir.path);
    final file = await service.exportJson(sample());

    final payload =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(payload['interface'], 'wlp1s0');
    expect((payload['allTimeTotals'] as Map)['totalBytes'], 1200);
    expect((payload['months'] as List), hasLength(1));
    expect((payload['hours'] as List), hasLength(1));

    final hour = (payload['hours'] as List).first as Map<String, dynamic>;
    expect(hour['date'], contains('T'));
    expect(hour['downloadBytes'], 100);
  });
}
