import 'package:dart_xdg_status_notifier_item/dart_xdg_status_notifier_item.dart';

import '../utils/formatters.dart';

/// Owns the Linux system-tray item (StatusNotifierItem over D-Bus).
///
/// Shows the live transfer rate as a tooltip. If no tray host is available
/// (for example a bare X server without a notification area) [init] returns
/// false and the rest of the app keeps working without a tray icon.
class TrayService {
  TrayService({required this.onShow, required this.onQuit});

  final Future<void> Function() onShow;
  final Future<void> Function() onQuit;

  StatusNotifierItemClient? _client;

  bool get isInitialized => _client != null;

  Future<bool> init() async {
    try {
      final client = StatusNotifierItemClient(
        id: 'com.lonewolf.wifi_usage',
        category: StatusNotifierItemCategory.hardware,
        title: 'WiFi Usage',
        status: StatusNotifierItemStatus.active,
        iconName: 'network-wireless-symbolic',
        menu: _buildMenu(),
        onActivate: (_, _) => onShow(),
        onSecondaryActivate: (_, _) => onShow(),
      );
      await client.connect(requireWatcher: false);
      _client = client;
      return true;
    } catch (_) {
      _client = null;
      return false;
    }
  }

  DBusMenuItem _buildMenu() {
    return DBusMenuItem(
      children: [
        DBusMenuItem(
          label: 'Show WiFi Usage',
          onClicked: () async => onShow(),
        ),
        DBusMenuItem.separator(),
        DBusMenuItem(
          label: 'Quit',
          onClicked: () async => onQuit(),
        ),
      ],
    );
  }

  /// Updates the tooltip with the latest measured rates.
  Future<void> updateRates({required double downBps, required double upBps}) async {
    final client = _client;
    if (client == null) return;
    client.toolTip = StatusNotifierToolTip(
      iconName: 'network-wireless-symbolic',
      iconPixmap: const [],
      title: 'WiFi Usage',
      body: '↓ ${formatRate(downBps)}   ↑ ${formatRate(upBps)}',
    );
  }

  Future<void> dispose() async {
    await _client?.close();
    _client = null;
  }
}
