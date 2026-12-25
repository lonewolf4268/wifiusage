import 'dart:io';

import '../models/wifi_link_info.dart';

/// Reads Wi-Fi link metadata (SSID, signal dBm/%, band, link rate) from Linux
/// procfs (`/proc/net/wireless`), `iw`, and `nmcli`.
class WifiInfoService {
  const WifiInfoService();

  Future<WifiLinkInfo?> read(String interfaceName) async {
    if (interfaceName.trim().isEmpty) return null;

    var connected = false;
    String? ssid;
    int? signalDbm;
    int? signalPercent;
    int? frequencyMhz;
    double? linkRateMbps;

    // 1) Fast zero-subprocess signal read from /proc/net/wireless.
    final proc = await _readProcWireless(interfaceName);
    if (proc != null) {
      signalPercent = proc.percent;
      signalDbm = proc.dbm;
    }

    // 2) `iw dev <iface> link` gives SSID, frequency, dBm, and TX bitrate.
    final iw = await _readIwLink(interfaceName);
    if (iw != null) {
      connected = iw.connected;
      ssid = iw.ssid ?? ssid;
      signalDbm = iw.dbm ?? signalDbm;
      frequencyMhz = iw.freqMhz ?? frequencyMhz;
      linkRateMbps = iw.rateMbps ?? linkRateMbps;
    }

    // 3) Fallback to `nmcli` if `iw` isn't available or missed SSID/rate.
    if (!connected || ssid == null || frequencyMhz == null) {
      final nm = await _readNmcli();
      if (nm != null) {
        connected = true;
        ssid ??= nm.ssid;
        signalPercent ??= nm.percent;
        frequencyMhz ??= nm.freqMhz;
        linkRateMbps ??= nm.rateMbps;
      }
    }

    if (!connected && ssid == null && signalDbm == null) {
      return null;
    }

    return WifiLinkInfo(
      interfaceName: interfaceName,
      ssid: ssid,
      signalDbm: signalDbm,
      signalPercent: signalPercent,
      frequencyMhz: frequencyMhz,
      linkRateMbps: linkRateMbps,
      connected: connected || ssid != null || signalDbm != null,
    );
  }

  Future<({int? percent, int? dbm})?> _readProcWireless(String iface) async {
    try {
      final file = File('/proc/net/wireless');
      if (!file.existsSync()) return null;
      final lines = await file.readAsLines();
      for (final line in lines.skip(2)) {
        final colon = line.indexOf(':');
        if (colon <= 0) continue;
        final name = line.substring(0, colon).trim();
        if (name != iface) continue;
        final cols = line.substring(colon + 1).trim().split(RegExp(r'\s+'));
        if (cols.length < 3) continue;
        final linkRaw = double.tryParse(cols[1].replaceAll('.', ''));
        final levelRaw = double.tryParse(cols[2].replaceAll('.', ''));
        final percent = linkRaw == null
            ? null
            : (linkRaw <= 70 ? (linkRaw / 70 * 100) : linkRaw)
            .round()
            .clamp(0, 100);
        final dbm = (levelRaw != null && levelRaw < 0) ? levelRaw.round() : null;
        return (percent: percent, dbm: dbm);
      }
    } catch (_) {}
    return null;
  }

  Future<
      ({
      bool connected,
      String? ssid,
      int? dbm,
      int? freqMhz,
      double? rateMbps,
      })?> _readIwLink(String iface) async {
    try {
      final result = await Process.run('iw', ['dev', iface, 'link']);
      if (result.exitCode != 0) return null;
      final out = result.stdout as String;
      if (out.contains('Not connected')) {
        return (
        connected: false,
        ssid: null,
        dbm: null,
        freqMhz: null,
        rateMbps: null,
        );
      }

      String? ssid;
      int? dbm;
      int? freqMhz;
      double? rateMbps;

      for (final rawLine in out.split('\n')) {
        final line = rawLine.trim();
        if (line.startsWith('SSID:')) {
          ssid = line.substring(5).trim();
        } else if (line.startsWith('freq:')) {
          freqMhz = double.tryParse(line.substring(5).trim())?.round();
        } else if (line.startsWith('signal:')) {
          final match = RegExp(r'(-?\d+)').firstMatch(line);
          if (match != null) dbm = int.tryParse(match.group(1)!);
        } else if (line.startsWith('tx bitrate:')) {
          final match = RegExp(r'(\d+(?:\.\d+)?)\s*MBit/s').firstMatch(line);
          if (match != null) rateMbps = double.tryParse(match.group(1)!);
        }
      }

      return (
      connected: true,
      ssid: (ssid != null && ssid.isNotEmpty) ? ssid : null,
      dbm: dbm,
      freqMhz: freqMhz,
      rateMbps: rateMbps,
      );
    } catch (_) {
      return null;
    }
  }

  Future<({String? ssid, int? percent, int? freqMhz, double? rateMbps})?>
  _readNmcli() async {
    try {
      final result = await Process.run(
        'nmcli',
        ['-t', '-f', 'active,ssid,signal,freq,rate', 'dev', 'wifi'],
      );
      if (result.exitCode != 0) return null;
      final lines = (result.stdout as String).split('\n');
      for (final line in lines) {
        if (!line.startsWith('yes:')) continue;
        final parts = line.split(RegExp(r'(?<!\\):'));
        if (parts.length < 5) continue;
        final ssid = parts[1].replaceAll(r'\:', ':').trim();
        final percent = int.tryParse(parts[2].trim());
        final freqMatch = RegExp(r'(\d+)').firstMatch(parts[3]);
        final freqMhz =
        freqMatch == null ? null : int.tryParse(freqMatch.group(1)!);
        final rateMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(parts[4]);
        final rateMbps =
        rateMatch == null ? null : double.tryParse(rateMatch.group(1)!);
        return (
        ssid: ssid.isEmpty ? null : ssid,
        percent: percent,
        freqMhz: freqMhz,
        rateMbps: rateMbps,
        );
      }
    } catch (_) {}
    return null;
  }
}