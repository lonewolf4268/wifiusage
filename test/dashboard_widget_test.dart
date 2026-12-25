import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wifi_usage/models/network_info.dart';
import 'package:wifi_usage/models/vnstat_models.dart';
import 'package:wifi_usage/models/wifi_link_info.dart';
import 'package:wifi_usage/screens/dashboard_screen.dart';
import 'package:wifi_usage/services/dependency_service.dart';
import 'package:wifi_usage/services/export_service.dart';
import 'package:wifi_usage/services/network_service.dart';
import 'package:wifi_usage/services/notification_service.dart';
import 'package:wifi_usage/services/settings_service.dart';
import 'package:wifi_usage/services/speed_history_service.dart';
import 'package:wifi_usage/services/vnstat_service.dart';
import 'package:wifi_usage/services/wifi_info_service.dart';
import 'package:wifi_usage/utils/formatters.dart';

class _FakeService extends VnstatService {
  _FakeService(this.data);

  final VnstatData data;

  @override
  Future<VnstatData> load() async => data;

  @override
  Future<({int rx, int tx})> totals() async =>
      (rx: data.totalRx, tx: data.totalTx);
}

class _FakeDependencyService extends DependencyService {
  _FakeDependencyService(this.installed, {this.fail = false});

  bool installed;
  final bool fail;
  int installCalls = 0;

  @override
  Future<DependencyStatus> check() async =>
      DependencyStatus(installed: installed);

  @override
  Stream<String> install({String? interface}) async* {
    installCalls++;
    yield 'Detected Linux distribution: fedora';
    yield 'Downloading...';
    if (fail) {
      throw const DependencyException('dnf download failed');
    }
    installed = true;
    yield 'vnStat ready';
  }
}

class _FakeNetworkService extends NetworkService {
  @override
  Future<List<({String name, String address})>> localIpv4() async => const [
        (name: 'wlp1s0', address: '192.168.100.77'),
      ];

  @override
  Future<PublicNetworkInfo?> fetchPublicInfo() async =>
      const PublicNetworkInfo(
        ip: '154.160.2.42',
        city: 'Accra',
        region: 'Greater Accra',
        country: 'GH',
        isp: 'AS30986 Scancom Limited',
      );

  @override
  Future<SpeedTestResult> runSpeedTest({
    void Function(void Function() cancel)? onRegisterCancel,
    void Function(String status)? onStatus,
  }) async {
    onStatus?.call('Testing download…');
    return SpeedTestResult(
      downloadMbps: 85.2,
      uploadMbps: 22.4,
      latencyMs: 12,
      measuredAt: DateTime.now(),
    );
  }
}

class _FakeWifiInfoService extends WifiInfoService {
  @override
  Future<WifiLinkInfo?> read(String interfaceName) async => WifiLinkInfo(
        interfaceName: interfaceName,
        ssid: 'INCREDIBLE',
        signalDbm: -48,
        signalPercent: 88,
        frequencyMhz: 5180,
        linkRateMbps: 866.7,
        connected: true,
      );
}

class _FakeNotificationService extends NotificationService {
  int calls = 0;

  @override
  Future<bool> notify({
    required String title,
    required String body,
    bool critical = false,
  }) async {
    calls++;
    return true;
  }
}

class _FakeSpeedHistoryService extends SpeedHistoryService {
  List<SpeedTestResult> items;

  _FakeSpeedHistoryService([List<SpeedTestResult>? seed])
      : items = seed ?? [];

  @override
  Future<List<SpeedTestResult>> load() async => items;

  @override
  Future<List<SpeedTestResult>> append(SpeedTestResult result) async => [
        ...items,
        result,
      ];

  @override
  Future<void> clear() async {}
}

class _FakeExportService extends ExportService {
  int csvCalls = 0;
  int jsonCalls = 0;

  @override
  Future<File> exportCsv(VnstatData data) async {
    csvCalls++;
    final file =
        File('${Directory.systemTemp.createTempSync('export_csv').path}/out.csv');
    await file.writeAsString('month,rx,tx\n');
    return file;
  }

  @override
  Future<File> exportJson(VnstatData data) async {
    jsonCalls++;
    final file =
        File('${Directory.systemTemp.createTempSync('export_json').path}/out.json');
    await file.writeAsString('{"interfaces":[]}');
    return file;
  }
}

/// Pumps fixed slices instead of pumpAndSettle: the live telemetry strip and
/// oscilloscope animate continuously, so "settle" never settles.
Future<void> settle(WidgetTester tester, [int rounds = 14]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

VnstatData _sampleData() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return VnstatData(
    interfaceName: 'wlp1s0',
    updated: today.add(Duration(hours: now.hour)),
    totalRx: 1000,
    totalTx: 200,
    hours: [
      TrafficEntry(
        date: now.subtract(const Duration(hours: 2)),
        rx: 10,
        tx: 2,
      ),
      TrafficEntry(
        date: now.subtract(const Duration(hours: 1)),
        rx: 20,
        tx: 4,
      ),
    ],
    months: [
      TrafficEntry(date: DateTime(now.year, now.month), rx: 1000, tx: 200),
    ],
    days: [
      TrafficEntry(date: today, rx: 600, tx: 120),
    ],
  );
}

void main() {
  late String settingsPath;

  setUp(() {
    settingsPath =
        '${Directory.systemTemp.createTempSync('wifi_dash').path}/settings.json';
  });

  Future<void> pumpDashboard(
    WidgetTester tester, {
    DependencyService? dependencyService,
    NetworkService? networkService,
    WifiInfoService? wifiInfoService,
    NotificationService? notificationService,
    SpeedHistoryService? speedHistoryService,
    ExportService? exportService,
    AppSettings? initialSettings,
  }) async {
    tester.view.physicalSize = const Size(1500, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          initialSettings:
              initialSettings ?? const AppSettings(monthlyCapBytes: 1073741824),
          settingsService: SettingsService(filePath: settingsPath),
          service: _FakeService(_sampleData()),
          dependencyService:
              dependencyService ?? _FakeDependencyService(true),
          networkService: networkService ?? _FakeNetworkService(),
          wifiInfoService: wifiInfoService ?? _FakeWifiInfoService(),
          notificationService:
              notificationService ?? _FakeNotificationService(),
          speedHistoryService:
              speedHistoryService ?? _FakeSpeedHistoryService(),
          exportService: exportService ?? _FakeExportService(),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('renders the redesigned overview and opens settings',
      (tester) async {
    await pumpDashboard(tester);

    expect(find.text('WiFi Usage'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('LIVE THROUGHPUT'), findsOneWidget);
    expect(find.text('DAILY AVERAGE'), findsOneWidget);
    expect(find.text('Traffic Telemetry'), findsOneWidget);
    expect(find.text('Monthly Cap'), findsOneWidget);
    expect(find.text('Network & Speed'), findsOneWidget);
    expect(find.text('Monthly History'), findsOneWidget);
    expect(find.text('Activity & Export'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await settle(tester);

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Desktop alerts for data cap'), findsOneWidget);
    expect(find.text('Start minimized to tray'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await settle(tester);
  });

  testWidgets('shows IP/location and runs a speed test', (tester) async {
    await pumpDashboard(tester);

    expect(find.textContaining('Accra'), findsOneWidget);
    expect(find.text('PUBLIC IP'), findsOneWidget);
    expect(find.text('Run speed test'), findsOneWidget);

    await tester.tap(find.text('Run speed test'));
    await settle(tester);

    expect(find.text('85.2 Mbps'), findsOneWidget);
    expect(find.text('22.4 Mbps'), findsOneWidget);
    expect(find.text('12 ms'), findsOneWidget);
    expect(find.text('Test again'), findsOneWidget);
  });

  testWidgets('switches between telemetry ranges', (tester) async {
    await pumpDashboard(tester);

    for (final label in ['5m', '24h', 'Daily', 'Monthly', 'Yearly', 'Top']) {
      expect(find.text(label), findsOneWidget);
    }

    final now = DateTime.now();

    await tester.tap(find.text('24h'));
    await settle(tester);

    final first = (now.hour - 2) % 24;
    expect(find.text('${first.toString().padLeft(2, '0')}:00'), findsWidgets);

    await tester.tap(find.text('Monthly'));
    await settle(tester);
    expect(
      find.text(formatShortMonth(DateTime(now.year, now.month))),
      findsWidgets,
    );
  });

  testWidgets('offers one-click install when vnStat is missing',
      (tester) async {
    final deps = _FakeDependencyService(false);
    await pumpDashboard(tester, dependencyService: deps);

    expect(find.text('vnStat is required'), findsOneWidget);
    expect(find.text('Install vnStat'), findsOneWidget);

    await tester.tap(find.text('Install vnStat'));
    await settle(tester);

    expect(deps.installCalls, 1);
    expect(deps.installed, isTrue);
    expect(find.text('TODAY'), findsOneWidget);
  });

  testWidgets('shows an error when the dependency install fails',
      (tester) async {
    final deps = _FakeDependencyService(false, fail: true);
    await pumpDashboard(tester, dependencyService: deps);

    await tester.tap(find.text('Install vnStat'));
    await settle(tester);

    expect(find.textContaining('dnf download failed'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
  });
}
