// ignore_for_file: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import 'screens/dashboard_screen.dart';
import 'services/settings_service.dart';
import 'services/tray_service.dart';
import 'utils/app_palette.dart';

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

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.card,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.page,
      dividerColor: palette.border,
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: palette.heroStart,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'monospace',
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.heroStart,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: palette.borderBright),
        ),
        textStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'monospace',
          fontSize: 11.5,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WiFi Usage',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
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

class _CloseListener extends WindowListener {
  _CloseListener(this.onClose);

  final Future<void> Function() onClose;

  @override
  void onWindowClose() => onClose();
}