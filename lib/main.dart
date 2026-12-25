// ignore_for_file: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import 'screens/dashboard_screen.dart';
import 'services/settings_service.dart';
import 'services/tray_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsService = SettingsService();
  var settings = await settingsService.load();

  final windowManager = WindowManager.instance;
  await windowManager.ensureInitialized();

  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> quitApp() async {
    await windowManager.destroy();
  }

  final tray = TrayService(onShow: showWindow, onQuit: quitApp);
  final trayAvailable = await tray.init();

  // Update the tray tooltip at most every 2 seconds.
  var lastTrayUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  void handleRates(double downBps, double upBps) {
    final now = DateTime.now();
    if (now.difference(lastTrayUpdate).inSeconds < 2) return;
    lastTrayUpdate = now;
    tray.updateRates(downBps: downBps, upBps: upBps);
  }

  const options = WindowOptions(
    size: Size(1180, 760),
    minimumSize: Size(920, 640),
    center: true,
    title: 'WiFi Usage',
  );
  await windowManager.waitUntilReadyToShow(options, () {
    if (settings.startInTray && trayAvailable) {
      windowManager.hide();
    } else {
      windowManager.show();
      windowManager.focus();
    }
  });

  windowManager.setPreventClose(true);
  windowManager.addListener(_CloseListener(
    () async {
      if (settings.closeToTray && trayAvailable) {
        await windowManager.hide();
      } else {
        await windowManager.destroy();
      }
    },
  ));

  runApp(
    WifiUsageApp(
      settings: settings,
      settingsService: settingsService,
      onRates: handleRates,
      onSettingsChanged: (updated) => settings = updated,
      trayAvailable: trayAvailable,
    ),
  );
}

class WifiUsageApp extends StatefulWidget {
  const WifiUsageApp({
    super.key,
    required this.settings,
    required this.settingsService,
    required this.onRates,
    required this.onSettingsChanged,
    required this.trayAvailable,
  });

  final AppSettings settings;
  final SettingsService settingsService;
  final void Function(double downBps, double upBps) onRates;
  final ValueChanged<AppSettings> onSettingsChanged;
  final bool trayAvailable;

  @override
  State<WifiUsageApp> createState() => _WifiUsageAppState();
}

class _WifiUsageAppState extends State<WifiUsageApp> {
  late AppSettings _settings = widget.settings;

  void _updateSettings(AppSettings value) {
    setState(() => _settings = value);
    widget.onSettingsChanged(value);
  }

  ThemeMode get _themeMode => switch (_settings.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF00696D);
    return MaterialApp(
      title: 'WiFi Usage',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      home: DashboardScreen(
        initialSettings: _settings,
        settingsService: widget.settingsService,
        onRates: widget.onRates,
        onSettingsChanged: _updateSettings,
        trayAvailable: widget.trayAvailable,
      ),
    );
  }
}

/// Bridges the deprecated-but-convenient [WindowListener] mixin, which has no
/// constructor parameters in window_manager 0.7.x.
class _CloseListener extends WindowListener {
  _CloseListener(this.onClose);

  final Future<void> Function() onClose;

  @override
  void onWindowClose() => onClose();
}
