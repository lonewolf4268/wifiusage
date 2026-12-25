import 'dart:io';

/// Sends native Linux desktop notifications without requiring external plugins.
class NotificationService {
  const NotificationService();

  Future<bool> notify({
    required String title,
    required String body,
    bool critical = false,
  }) async {
    try {
      final result = await Process.run(
        'notify-send',
        [
          '--app-name=WiFi Usage',
          '--icon=network-wireless-symbolic',
          if (critical) '--urgency=critical',
          title,
          body,
        ],
      );
      if (result.exitCode == 0) return true;
    } on ProcessException {
      // Fall through to gdbus fallback.
    }

    try {
      final result = await Process.run(
        'gdbus',
        [
          'call',
          '--session',
          '--dest=org.freedesktop.Notifications',
          '--object-path=/org/freedesktop/Notifications',
          '--method=org.freedesktop.Notifications.Notify',
          'WiFi Usage',
          '0',
          'network-wireless-symbolic',
          title,
          body,
          '[]',
          '{}',
          critical ? '10000' : '5000',
        ],
      );
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}