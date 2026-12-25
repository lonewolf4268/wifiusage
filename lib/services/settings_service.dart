import 'dart:convert';
import 'dart:io';

/// User preferences for the dashboard, persisted as JSON under the user's
/// XDG config directory (no keychain/plugins required).
class AppSettings {
  const AppSettings({
    this.monthlyCapBytes,
    this.warnPercent = 80,
    this.billingCycleDay = 1,
    this.capAlertsEnabled = true,
    this.lastWarnCycleKey,
    this.lastCapCycleKey,
    this.startInTray = false,
    this.closeToTray = true,
    this.themeMode = 'dark',
    this.interfaceName,
  });

  /// Monthly/cycle allowance in bytes, or null when no cap is configured.
  final int? monthlyCapBytes;

  /// Percentage of the cap at which the warning turns amber/red and fires alert.
  final int warnPercent;

  /// Day of month (1..28) when the data plan resets.
  final int billingCycleDay;

  /// Whether to trigger desktop notifications on cap thresholds.
  final bool capAlertsEnabled;

  /// Cycle keys for which warning/limit desktop alerts have already fired.
  final String? lastWarnCycleKey;
  final String? lastCapCycleKey;

  final bool startInTray;
  final bool closeToTray;

  /// 'system', 'light' or 'dark'.
  final String themeMode;

  /// Optional network interface override (e.g. 'wlp1s0', 'wlan0').
  final String? interfaceName;

  static const defaultWarnPercent = 80;
  static const themeModeOptions = ['system', 'light', 'dark'];

  static String normalizeThemeMode(Object? value) {
    final text = '$value';
    return themeModeOptions.contains(text) ? text : 'dark';
  }

  AppSettings copyWith({
    Object? monthlyCapBytes = _unset,
    int? warnPercent,
    int? billingCycleDay,
    bool? capAlertsEnabled,
    Object? lastWarnCycleKey = _unset,
    Object? lastCapCycleKey = _unset,
    bool? startInTray,
    bool? closeToTray,
    String? themeMode,
    Object? interfaceName = _unset,
  }) {
    return AppSettings(
      monthlyCapBytes: identical(monthlyCapBytes, _unset)
          ? this.monthlyCapBytes
          : monthlyCapBytes as int?,
      warnPercent: warnPercent ?? this.warnPercent,
      billingCycleDay: (billingCycleDay ?? this.billingCycleDay).clamp(1, 28),
      capAlertsEnabled: capAlertsEnabled ?? this.capAlertsEnabled,
      lastWarnCycleKey: identical(lastWarnCycleKey, _unset)
          ? this.lastWarnCycleKey
          : lastWarnCycleKey as String?,
      lastCapCycleKey: identical(lastCapCycleKey, _unset)
          ? this.lastCapCycleKey
          : lastCapCycleKey as String?,
      startInTray: startInTray ?? this.startInTray,
      closeToTray: closeToTray ?? this.closeToTray,
      themeMode: themeMode ?? this.themeMode,
      interfaceName: identical(interfaceName, _unset)
          ? this.interfaceName
          : interfaceName as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'monthlyCapBytes': monthlyCapBytes,
    'warnPercent': warnPercent,
    'billingCycleDay': billingCycleDay,
    'capAlertsEnabled': capAlertsEnabled,
    'lastWarnCycleKey': lastWarnCycleKey,
    'lastCapCycleKey': lastCapCycleKey,
    'startInTray': startInTray,
    'closeToTray': closeToTray,
    'themeMode': themeMode,
    'interfaceName': interfaceName,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    String? cleanStr(Object? raw) =>
        raw is String && raw.trim().isNotEmpty ? raw.trim() : null;

    return AppSettings(
      monthlyCapBytes: _readInt(json['monthlyCapBytes']),
      warnPercent:
      (_readInt(json['warnPercent']) ?? defaultWarnPercent).clamp(50, 100),
      billingCycleDay: (_readInt(json['billingCycleDay']) ?? 1).clamp(1, 28),
      capAlertsEnabled: json['capAlertsEnabled'] != false,
      lastWarnCycleKey: cleanStr(json['lastWarnCycleKey']),
      lastCapCycleKey: cleanStr(json['lastCapCycleKey']),
      startInTray: json['startInTray'] == true,
      closeToTray: json['closeToTray'] != false,
      themeMode: normalizeThemeMode(json['themeMode']),
      interfaceName: cleanStr(json['interfaceName']),
    );
  }

  static int? _readInt(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value');

  static const _unset = Object();
}

class SettingsService {
  SettingsService({this.filePath});

  final String? filePath;

  File get _file {
    if (filePath != null) return File(filePath!);
    final home = Platform.environment['HOME'] ?? '.';
    final configHome =
        Platform.environment['XDG_CONFIG_HOME'] ?? '$home/.config';
    return File('$configHome/wifi_usage/settings.json');
  }

  Future<AppSettings> load() async {
    try {
      final raw = await _file.readAsString();
      return AppSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(settings.toJson())}\n',
    );
  }
}