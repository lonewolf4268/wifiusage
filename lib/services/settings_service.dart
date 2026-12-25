import 'dart:convert';
import 'dart:io';

/// User preferences for the dashboard, persisted as JSON under the user's
/// XDG config directory (no keychain/plugins required).
class AppSettings {
  const AppSettings({
    this.monthlyCapBytes,
    this.warnPercent = 80,
    this.startInTray = false,
    this.closeToTray = true,
    this.themeMode = 'dark',
    this.interfaceName,
  });

  /// Monthly allowance in bytes, or null when no cap is configured.
  final int? monthlyCapBytes;

  /// Percentage of the cap at which the warning turns amber/red.
  final int warnPercent;

  final bool startInTray;
  final bool closeToTray;

  /// 'system', 'light' or 'dark'.
  final String themeMode;

  /// Optional network interface override (e.g. 'wlp1s0', 'wlan0').
  /// When null, the active wireless/default interface is auto-detected.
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
    'startInTray': startInTray,
    'closeToTray': closeToTray,
    'themeMode': themeMode,
    'interfaceName': interfaceName,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawIface = json['interfaceName'];
    final iface = rawIface is String && rawIface.trim().isNotEmpty
        ? rawIface.trim()
        : null;
    return AppSettings(
      monthlyCapBytes: _readInt(json['monthlyCapBytes']),
      warnPercent:
      (_readInt(json['warnPercent']) ?? defaultWarnPercent).clamp(50, 100),
      startInTray: json['startInTray'] == true,
      closeToTray: json['closeToTray'] != false,
      themeMode: normalizeThemeMode(json['themeMode']),
      interfaceName: iface,
    );
  }

  static int? _readInt(Object? value) =>
      value is num ? value.toInt() : int.tryParse('$value');

  static const _unset = Object();
}

class SettingsService {
  SettingsService({this.filePath});

  /// Overrides the storage location (mainly for tests).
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