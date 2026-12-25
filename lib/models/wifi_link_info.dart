/// Live wireless link telemetry for the active Wi-Fi interface.
class WifiLinkInfo {
  const WifiLinkInfo({
    required this.interfaceName,
    this.ssid,
    this.signalDbm,
    this.signalPercent,
    this.frequencyMhz,
    this.linkRateMbps,
    this.connected = false,
  });

  final String interfaceName;
  final String? ssid;
  final int? signalDbm;
  final int? signalPercent;
  final int? frequencyMhz;
  final double? linkRateMbps;
  final bool connected;

  String? get bandLabel {
    final freq = frequencyMhz;
    if (freq == null || freq <= 0) return null;
    if (freq >= 5925) return '6 GHz';
    if (freq >= 4900) return '5 GHz';
    if (freq >= 2400) return '2.4 GHz';
    return null;
  }

  int? get effectivePercent {
    if (signalPercent != null) return signalPercent!.clamp(0, 100);
    if (signalDbm != null) return dbmToPercent(signalDbm!);
    return null;
  }

  String get qualityLabel {
    final pct = effectivePercent;
    if (pct == null) return 'Unknown';
    if (pct >= 75) return 'Excellent';
    if (pct >= 50) return 'Good';
    if (pct >= 25) return 'Fair';
    return 'Weak';
  }

  static int dbmToPercent(int dbm) => (2 * (dbm + 100)).clamp(0, 100);
}