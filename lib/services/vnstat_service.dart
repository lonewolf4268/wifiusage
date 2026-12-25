import 'dart:convert';
import 'dart:io';

import '../models/vnstat_models.dart';

class VnstatException implements Exception {
  const VnstatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads historical statistics from the local vnStat installation and live
/// byte counters directly from Linux sysfs (`/sys/class/net`).
class VnstatService {
  const VnstatService({
    this.binary,
    this.interface,
  });

  final String? binary;
  final String? interface;

  /// Lists available non-loopback network interfaces on Linux, wireless first.
  static Future<List<String>> availableInterfaces() async {
    final dir = Directory('/sys/class/net');
    if (!dir.existsSync()) return const [];
    final wireless = <String>[];
    final wired = <String>[];
    try {
      for (final entity in dir.listSync()) {
        final segments = entity.uri.pathSegments.where((s) => s.isNotEmpty);
        if (segments.isEmpty) continue;
        final name = segments.last;
        if (name == 'lo') continue;
        final isWireless =
            Directory('/sys/class/net/$name/wireless').existsSync() ||
                name.startsWith('wl');
        if (isWireless) {
          wireless.add(name);
        } else {
          wired.add(name);
        }
      }
    } catch (_) {
      return const [];
    }
    wireless.sort();
    wired.sort();
    return [...wireless, ...wired];
  }

  /// Picks the active wireless interface, or falls back to any active interface.
  static Future<String> detectInterface() async {
    final interfaces = await availableInterfaces();
    if (interfaces.isEmpty) return 'wlp1s0';

    bool isUp(String iface) {
      try {
        return File('/sys/class/net/$iface/operstate')
            .readAsStringSync()
            .trim() ==
            'up';
      } catch (_) {
        return false;
      }
    }

    bool isWireless(String iface) =>
        Directory('/sys/class/net/$iface/wireless').existsSync() ||
            iface.startsWith('wl');

    for (final iface in interfaces) {
      if (isWireless(iface) && isUp(iface)) return iface;
    }
    for (final iface in interfaces) {
      if (isWireless(iface)) return iface;
    }
    for (final iface in interfaces) {
      if (isUp(iface)) return iface;
    }
    return interfaces.first;
  }

  /// Resolves the vnStat binary dynamically for packaged and local installs.
  static String resolveBinary([String? preferred]) {
    if (preferred != null && preferred.isNotEmpty) return preferred;
    final home = Platform.environment['HOME'];
    final candidates = [
      if (home != null && home.isNotEmpty) '$home/.local/bin/vnstat',
      '/usr/local/bin/vnstat',
      '/usr/bin/vnstat',
      '/usr/sbin/vnstat',
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) return path;
    }
    return 'vnstat';
  }

  Future<String> _resolveInterface() async {
    final configured = interface;
    if (configured != null && configured.trim().isNotEmpty) {
      return configured.trim();
    }
    return detectInterface();
  }

  /// All available resolutions in one batch: months, days, hours,
  /// five-minute slots, top days, and years.
  Future<VnstatData> load() async {
    final iface = await _resolveInterface();
    const modes = ['m', 'd', 'h', 'f', 't', 'y'];
    final results = await Future.wait<Map<String, dynamic>>(
      modes.map((mode) => _run(['--json', mode, '-i', iface])),
    );
    var data = VnstatParser.parse(results.first);
    for (final json in results.skip(1)) {
      data = VnstatParser.merge(data, VnstatParser.parse(json));
    }
    return data;
  }

  /// Reads instantaneous cumulative counters directly from `/sys/class/net`
  /// when available, falling back to `vnstat --json m`.
  Future<({int rx, int tx})> totals() async {
    final iface = await _resolveInterface();
    final rxFile = File('/sys/class/net/$iface/statistics/rx_bytes');
    final txFile = File('/sys/class/net/$iface/statistics/tx_bytes');
    try {
      if (rxFile.existsSync() && txFile.existsSync()) {
        final rx = int.tryParse((await rxFile.readAsString()).trim());
        final tx = int.tryParse((await txFile.readAsString()).trim());
        if (rx != null && tx != null) {
          return (rx: rx, tx: tx);
        }
      }
    } catch (_) {
      // Fall back to vnStat CLI below.
    }

    final data = VnstatParser.parse(await _run(['--json', 'm', '-i', iface]));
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
    final executable = resolveBinary(binary);
    var result = await _tryRun(executable, args);
    if (result == null && executable != 'vnstat') {
      result = await _tryRun('vnstat', args);
    }
    if (result == null) {
      throw VnstatException('Could not run vnStat ($executable).');
    }
    if (result.exitCode != 0) {
      final stderr = (result.stderr as String).trim();
      throw VnstatException(
        stderr.isEmpty ? 'vnStat exited ${result.exitCode}' : stderr,
      );
    }
    try {
      return jsonDecode(result.stdout as String) as Map<String, dynamic>;
    } on FormatException {
      throw const VnstatException('Unexpected output from vnStat.');
    }
  }
}