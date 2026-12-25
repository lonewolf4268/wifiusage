import 'dart:convert';
import 'dart:io';

import '../models/vnstat_models.dart';

class VnstatException implements Exception {
  const VnstatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads statistics from the local vnStat installation.
///
/// The binary path is absolute so the app keeps working when it is launched
/// from a packaged environment (AppImage) without ~/.local/bin on PATH.
class VnstatService {
  const VnstatService({
    this.binary = '/home/lonewolf/.local/bin/vnstat',
    this.interface = 'wlp1s0',
  });

  final String binary;
  final String interface;

  /// All available resolutions in one batch: months, days, hours,
  /// five-minute slots, top days and years.
  Future<VnstatData> load() async {
    const modes = ['m', 'd', 'h', 'f', 't', 'y'];
    final results = await Future.wait<Map<String, dynamic>>(
      modes.map((mode) => _run(['--json', mode, '-i', interface])),
    );
    var data = VnstatParser.parse(results.first);
    for (final json in results.skip(1)) {
      data = VnstatParser.merge(data, VnstatParser.parse(json));
    }
    return data;
  }

  /// Raw cumulative counters, used to derive the live transfer rate.
  Future<({int rx, int tx})> totals() async {
    final data =
        VnstatParser.parse(await _run(['--json', 'm', '-i', interface]));
    return (rx: data.totalRx, tx: data.totalTx);
  }

  Future<ProcessResult?> _tryRun(String executable, List<String> args) async {
    try {
      return await Process.run(executable, args);
    } on ProcessException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _run(List<String> args) async {
    var result = await _tryRun(binary, args);
    // Portable fallback for packaged builds where ~/.local/bin isn't used.
    if (result == null && binary != 'vnstat') {
      result = await _tryRun('vnstat', args);
    }
    if (result == null) {
      throw VnstatException('Could not run vnStat ($binary).');
    }
    if (result.exitCode != 0) {
      final stderr = (result.stderr as String).trim();
      throw VnstatException(
          stderr.isEmpty ? 'vnStat exited ${result.exitCode}' : stderr);
    }
    try {
      return jsonDecode(result.stdout as String) as Map<String, dynamic>;
    } on FormatException {
      throw const VnstatException('Unexpected output from vnStat.');
    }
  }
}
