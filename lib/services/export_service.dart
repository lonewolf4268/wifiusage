import 'dart:convert';
import 'dart:io';

import '../models/vnstat_models.dart';
import '../utils/formatters.dart';

/// Exports vnStat traffic history to CSV or JSON in the user's Downloads folder.
class ExportService {
  const ExportService({this.exportDirPath});

  final String? exportDirPath;

  Directory _resolveDirectory() {
    if (exportDirPath != null) return Directory(exportDirPath!);
    final xdgDownload = Platform.environment['XDG_DOWNLOAD_DIR'];
    if (xdgDownload != null &&
        xdgDownload.isNotEmpty &&
        Directory(xdgDownload).existsSync()) {
      return Directory(xdgDownload);
    }
    final home = Platform.environment['HOME'] ?? '.';
    for (final folder in ['$home/Downloads', '$home/Documents', home]) {
      final dir = Directory(folder);
      if (dir.existsSync()) return dir;
    }
    return Directory('.');
  }

  String _baseFileName(VnstatData data) {
    final now = DateTime.now();
    final iface =
    (data.interfaceName.isEmpty ? 'wifi' : data.interfaceName).replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
    final stamp =
        '${formatIsoDate(now)}_${now.hour.toString().padLeft(2, '0')}-${now.minute.toString().padLeft(2, '0')}';
    return 'wifi_usage_${iface}_$stamp';
  }

  Future<File> exportCsv(VnstatData data) async {
    final dir = _resolveDirectory();
    await dir.create(recursive: true);
    final file = File('${dir.path}/${_baseFileName(data)}.csv');

    final buffer = StringBuffer()
      ..writeln(
        'scope,timestamp,download_bytes,upload_bytes,total_bytes,'
            'download_human,upload_human,total_human',
      );

    void writeRows(
        String scope,
        List<TrafficEntry> entries,
        String Function(DateTime) formatDate,
        ) {
      for (final e in entries) {
        buffer.writeln([
          _csv(scope),
          _csv(formatDate(e.date)),
          e.rx,
          e.tx,
          e.total,
          _csv(formatBytes(e.rx)),
          _csv(formatBytes(e.tx)),
          _csv(formatBytes(e.total)),
        ].join(','));
      }
    }

    writeRows(
      'monthly',
      data.months,
          (d) => '${d.year}-${d.month.toString().padLeft(2, '0')}',
    );
    writeRows('daily', data.days, formatIsoDate);
    writeRows(
      'hourly',
      data.hours,
          (d) => '${formatIsoDate(d)} ${formatClock(d)}',
    );

    await file.writeAsString(buffer.toString());
    return file;
  }

  Future<File> exportJson(VnstatData data) async {
    final dir = _resolveDirectory();
    await dir.create(recursive: true);
    final file = File('${dir.path}/${_baseFileName(data)}.json');

    List<Map<String, dynamic>> encodeEntries(
        List<TrafficEntry> entries, {
          bool includeTime = false,
        }) {
      return entries
          .map(
            (e) => {
          'date': includeTime
              ? '${formatIsoDate(e.date)}T${formatClock(e.date)}:00'
              : formatIsoDate(e.date),
          'downloadBytes': e.rx,
          'uploadBytes': e.tx,
          'totalBytes': e.total,
        },
      )
          .toList(growable: false);
    }

    final payload = {
      'interface': data.interfaceName,
      'exportedAt': DateTime.now().toIso8601String(),
      'firstTracked': formatIsoDate(data.firstTrackedDate),
      'lastUpdated': data.updated.toIso8601String(),
      'allTimeTotals': {
        'downloadBytes': data.totalRx,
        'uploadBytes': data.totalTx,
        'totalBytes': data.totalBytes,
      },
      'months': encodeEntries(data.months),
      'days': encodeEntries(data.days),
      'hours': encodeEntries(data.hours, includeTime: true),
      'years': encodeEntries(data.years),
      'topDays': encodeEntries(data.topDays),
    };

    await file.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
    );
    return file;
  }

  static String _csv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}