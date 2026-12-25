import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/network_info.dart';
import '../models/vnstat_models.dart';
import '../models/wifi_link_info.dart';
import '../services/dependency_service.dart';
import '../services/export_service.dart';
import '../services/network_service.dart';
import '../services/notification_service.dart';
import '../services/settings_service.dart';
import '../services/speed_history_service.dart';
import '../services/vnstat_service.dart';
import '../services/wifi_info_service.dart';
import '../utils/app_palette.dart';
import '../utils/formatters.dart';
import '../widgets/activity_insights_panel.dart';
import '../widgets/dual_oscilloscope.dart';
import '../widgets/hero_telemetry_banner.dart';
import '../widgets/network_card.dart';
import '../widgets/panel.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/stat_card.dart';
import '../widgets/traffic_chart.dart';

enum ChartRange { fiveMinutes, hourly, daily, monthly, yearly, topDays }

extension ChartRangeX on ChartRange {
  String get label => switch (this) {
    ChartRange.fiveMinutes => '5m',
    ChartRange.hourly => '24h',
    ChartRange.daily => 'Daily',
    ChartRange.monthly => 'Monthly',
    ChartRange.yearly => 'Yearly',
    ChartRange.topDays => 'Top',
  };
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.service,
    required this.initialSettings,
    required this.settingsService,
    this.onRates,
    this.onSettingsChanged,
    this.trayAvailable = false,
    this.dependencyService,
    this.networkService,
    this.wifiInfoService,
    this.notificationService,
    this.speedHistoryService,
    this.exportService,
  });

  final VnstatService? service;
  final AppSettings initialSettings;
  final SettingsService settingsService;
  final void Function(double downBps, double upBps)? onRates;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final bool trayAvailable;
  final DependencyService? dependencyService;
  final NetworkService? networkService;
  final WifiInfoService? wifiInfoService;
  final NotificationService? notificationService;
  final SpeedHistoryService? speedHistoryService;
  final ExportService? exportService;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _tabular = [FontFeature.tabularFigures()];
  static const _maxOscilloscopeSamples = 30; // 60 seconds at 2s intervals

  AppSettings _settings = const AppSettings();

  VnstatData? _data;
  String? _error;
  ChartMetric _metric = ChartMetric.total;
  ChartRange _range = ChartRange.daily;

  bool _dependenciesMissing = false;
  bool _installing = false;
  String _installLog = '';
  String? _installError;
  final ScrollController _logScrollController = ScrollController();

  List<({String name, String address})> _localInterfaces = const [];
  PublicNetworkInfo? _publicInfo;
  bool _networkLoading = true;
  WifiLinkInfo? _wifiLink;

  bool _speedRunning = false;
  String _speedStatus = '';
  SpeedTestResult? _speedResult;
  String? _speedError;
  List<SpeedTestResult> _speedHistory = const [];
  void Function()? _cancelSpeedTest;

  bool _exporting = false;

  double _downRate = 0;
  double _upRate = 0;
  double _peakDownRate = 0;
  double _peakUpRate = 0;
  final List<double> _downHistory = [];
  final List<double> _upHistory = [];
  ({int rx, int tx})? _lastTotals;
  DateTime? _lastSampleTime;

  Timer? _refreshTimer;
  Timer? _liveTimer;
  Timer? _wifiTimer;

  VnstatService get _activeService =>
      widget.service ?? VnstatService(interface: _settings.interfaceName);

  DependencyService get _dependencyService =>
      widget.dependencyService ?? const DependencyService();

  NetworkService get _networkService =>
      widget.networkService ?? const NetworkService();

  WifiInfoService get _wifiInfoService =>
      widget.wifiInfoService ?? const WifiInfoService();

  NotificationService get _notificationService =>
      widget.notificationService ?? const NotificationService();

  late final SpeedHistoryService _speedHistoryService =
      widget.speedHistoryService ?? SpeedHistoryService();

  ExportService get _exportService =>
      widget.exportService ?? const ExportService();

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    unawaited(_bootstrap());
    unawaited(_loadNetworkInfo());
    unawaited(_loadSpeedHistory());
    unawaited(_loadWifiLink());

    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
          (_) {
        if (!_dependenciesMissing && !_installing) {
          unawaited(_load());
        }
      },
    );
    _liveTimer = Timer.periodic(
      const Duration(seconds: 2),
          (_) {
        if (!_dependenciesMissing && !_installing) {
          unawaited(_sampleLive());
        }
      },
    );
    _wifiTimer = Timer.periodic(
      const Duration(seconds: 6),
          (_) => unawaited(_loadWifiLink()),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _liveTimer?.cancel();
    _wifiTimer?.cancel();
    _cancelSpeedTest?.call();
    _logScrollController.dispose();
    super.dispose();
  }

  /// Checks for vnStat before touching any data.
  Future<void> _bootstrap() async {
    final status = await _dependencyService.check();
    if (!mounted) return;
    setState(() => _dependenciesMissing = !status.installed);
    if (!status.installed) return;
    await Future.wait([_load(), _sampleLive(), _loadWifiLink()]);
  }

  Future<void> _installDependencies() async {
    setState(() {
      _installing = true;
      _installError = null;
      _installLog = '';
    });
    try {
      await for (final line in _dependencyService.install(
        interface: _settings.interfaceName,
      )) {
        if (!mounted) return;
        setState(() => _installLog += '$line\n');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_logScrollController.hasClients) {
            _logScrollController.jumpTo(
              _logScrollController.position.maxScrollExtent,
            );
          }
        });
      }
      await _bootstrap();
      if (mounted && !_dependenciesMissing) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('vnStat installed successfully.')),
          );
      }
    } catch (e) {
      if (mounted) setState(() => _installError = e.toString());
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _load() async {
    try {
      final data = await _activeService.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
      await _checkCapAlerts(data);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _checkCapAlerts(VnstatData data) async {
    if (!_settings.capAlertsEnabled) return;
    final cap = _settings.monthlyCapBytes;
    if (cap == null || cap <= 0) return;

    final cycle = BillingCycle.forDate(DateTime.now(), _settings.billingCycleDay);
    final used = data.cycleSummary(cycle)?.total ?? 0;
    final percent = used / cap * 100;

    if (percent >= 100 && _settings.lastCapCycleKey != cycle.key) {
      final updated = _settings.copyWith(
        lastCapCycleKey: cycle.key,
        lastWarnCycleKey: cycle.key,
      );
      setState(() => _settings = updated);
      await widget.settingsService.save(updated);
      widget.onSettingsChanged?.call(updated);
      await _notificationService.notify(
        title: 'Wi-Fi Data Cap Reached',
        body:
        '${formatBytes(used)} of ${formatBytes(cap)} used (${percent.toStringAsFixed(0)}%).',
        critical: true,
      );
    } else if (percent >= _settings.warnPercent &&
        _settings.lastWarnCycleKey != cycle.key) {
      final updated = _settings.copyWith(lastWarnCycleKey: cycle.key);
      setState(() => _settings = updated);
      await widget.settingsService.save(updated);
      widget.onSettingsChanged?.call(updated);
      await _notificationService.notify(
        title: 'Wi-Fi Data Cap Warning (${percent.toStringAsFixed(0)}%)',
        body:
        '${formatBytes(used)} of ${formatBytes(cap)} used with ${cycle.daysRemaining}d left in cycle.',
      );
    }
  }

  Future<void> _sampleLive() async {
    try {
      final totals = await _activeService.totals();
      if (!mounted) return;
      final now = DateTime.now();
      final last = _lastTotals;
      final lastTime = _lastSampleTime;
      if (last != null && lastTime != null) {
        final seconds = now.difference(lastTime).inMicroseconds / 1e6;
        if (seconds > 0) {
          final downDelta = totals.rx - last.rx;
          final upDelta = totals.tx - last.tx;
          final down = downDelta <= 0 ? 0.0 : downDelta / seconds;
          final up = upDelta <= 0 ? 0.0 : upDelta / seconds;
          setState(() {
            _downRate = down;
            _upRate = up;
            if (down > _peakDownRate) _peakDownRate = down;
            if (up > _peakUpRate) _peakUpRate = up;
            _downHistory.add(down);
            _upHistory.add(up);
            if (_downHistory.length > _maxOscilloscopeSamples) {
              _downHistory.removeAt(0);
            }
            if (_upHistory.length > _maxOscilloscopeSamples) {
              _upHistory.removeAt(0);
            }
          });
          widget.onRates?.call(_downRate, _upRate);
        }
      }
      _lastTotals = totals;
      _lastSampleTime = now;
    } catch (_) {
      // Transient sysfs/CLI sampling errors should not disrupt the HUD.
    }
  }

  Future<void> _loadWifiLink() async {
    try {
      final iface = _settings.interfaceName ??
          _data?.interfaceName ??
          await VnstatService.detectInterface();
      final link = await _wifiInfoService.read(iface);
      if (!mounted) return;
      setState(() => _wifiLink = link);
    } catch (_) {}
  }

  Future<void> _loadNetworkInfo() async {
    if (mounted && !_networkLoading) {
      setState(() => _networkLoading = true);
    }
    try {
      final interfaces = await _networkService.localIpv4();
      final publicInfo = await _networkService.fetchPublicInfo();
      if (!mounted) return;
      setState(() {
        _localInterfaces = interfaces;
        _publicInfo = publicInfo;
        _networkLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _networkLoading = false);
    }
  }

  Future<void> _loadSpeedHistory() async {
    final items = await _speedHistoryService.load();
    if (!mounted) return;
    setState(() => _speedHistory = items);
  }

  Future<void> _clearSpeedHistory() async {
    await _speedHistoryService.clear();
    if (!mounted) return;
    setState(() {
      _speedHistory = const [];
      _speedResult = null;
    });
  }

  Future<void> _runSpeedTest() async {
    setState(() {
      _speedRunning = true;
      _speedError = null;
      _speedStatus = 'Connecting…';
    });
    try {
      final result = await _networkService.runSpeedTest(
        onStatus: (status) {
          if (mounted) setState(() => _speedStatus = status);
        },
        onRegisterCancel: (cancel) => _cancelSpeedTest = cancel,
      );
      final updatedHistory = await _speedHistoryService.append(result);
      if (!mounted) return;
      setState(() {
        _speedResult = result;
        _speedHistory = updatedHistory;
        _speedStatus = '';
      });
    } on SpeedTestCancelledException {
      if (mounted) {
        setState(() {
          _speedStatus = '';
          _speedError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _speedError = e.toString());
    } finally {
      _cancelSpeedTest = null;
      if (mounted) setState(() => _speedRunning = false);
    }
  }

  Future<void> _exportReport({required bool asJson}) async {
    final data = _data;
    if (data == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final file = asJson
          ? await _exportService.exportJson(data)
          : await _exportService.exportCsv(data);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Exported to ${file.path}'),
            duration: const Duration(seconds: 4),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _toggleTheme(bool isCurrentlyDark) async {
    final nextMode = isCurrentlyDark ? 'light' : 'dark';
    final updated = _settings.copyWith(themeMode: nextMode);
    setState(() => _settings = updated);
    widget.onSettingsChanged?.call(updated);
    await widget.settingsService.save(updated);
  }

  Future<void> _openSettings() async {
    final interfaces = await VnstatService.availableInterfaces();
    if (!mounted) return;

    final updated = await showDialog<AppSettings>(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: _settings,
        availableInterfaces: interfaces,
        trayAvailable: widget.trayAvailable,
      ),
    );
    if (updated == null || !mounted) return;

    final interfaceChanged = updated.interfaceName != _settings.interfaceName;
    setState(() {
      _settings = updated;
      if (interfaceChanged) {
        _lastTotals = null;
        _lastSampleTime = null;
        _downRate = 0;
        _upRate = 0;
        _peakDownRate = 0;
        _peakUpRate = 0;
        _downHistory.clear();
        _upHistory.clear();
        _wifiLink = null;
        _data = null;
        _error = null;
      }
    });
    await widget.settingsService.save(updated);
    widget.onSettingsChanged?.call(updated);
    if (interfaceChanged) {
      unawaited(_bootstrap());
    } else if (_data != null) {
      unawaited(_checkCapAlerts(_data!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final data = _data;
    final now = DateTime.now();
    final today = data?.entryForDay(now);

    return Scaffold(
      backgroundColor: palette.page,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(theme, palette, data),
            Divider(height: 1, color: palette.border),
            Expanded(child: _buildBody(context, data, today, now)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, AppPalette palette, VnstatData? data) {
    final isDark = theme.brightness == Brightness.dark;
    final activeIface = data?.interfaceName.isNotEmpty == true
        ? data!.interfaceName
        : (_settings.interfaceName ?? 'auto');

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [palette.heroStart, palette.heroEnd],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.heroBorder),
            ),
            child: Icon(Icons.wifi_rounded, color: palette.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'WiFi Usage',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.chipTrack,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: _dependenciesMissing
                                  ? palette.warning
                                  : palette.positive,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            activeIface,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (data != null)
                  Text(
                    'vnstat synced ${formatClock(data.updated)} · live 2s sysfs',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.mutedText,
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: isDark ? palette.warning : palette.accent,
            ),
            tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
            onPressed: () => unawaited(_toggleTheme(isDark)),
          ),
          IconButton(
            icon: Icon(Icons.tune_rounded, color: palette.mutedText),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: palette.mutedText),
            tooltip: 'Refresh traffic data',
            onPressed: () => unawaited(
              _dependenciesMissing ? _bootstrap() : _load(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
      BuildContext context,
      VnstatData? data,
      TrafficEntry? today,
      DateTime now,
      ) {
    if (_installing) return _buildInstallProgress(context);
    if (data == null && _dependenciesMissing) return _buildMissingView(context);
    if (data == null && _error != null) return _buildErrorView(context);
    if (data == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    final cycle = BillingCycle.forDate(now, _settings.billingCycleDay);
    final cycleEntry = data.cycleSummary(cycle);
    final prevCycleEntry = data.cycleSummary(cycle.previous);
    final cycleDays = data.daysInCycle(cycle);

    final months = data.months.reversed.toList(growable: false);
    final recentMonths = data.months.length <= 12
        ? data.months
        : data.months.sublist(data.months.length - 12);

    late List<TrafficEntry> chartEntries;
    String Function(TrafficEntry entry)? chartLabelBuilder;
    String Function(TrafficEntry entry)? chartTooltipBuilder;

    switch (_range) {
      case ChartRange.fiveMinutes:
        chartEntries = data.lastFiveMinutes(24);
        chartLabelBuilder = (entry) => formatClock(entry.date);
      case ChartRange.hourly:
        chartEntries = data.lastHours(24);
        chartLabelBuilder =
            (entry) => '${entry.date.hour.toString().padLeft(2, '0')}:00';
      case ChartRange.daily:
        chartEntries = cycleDays;
        chartTooltipBuilder = (entry) => formatShortDate(entry.date);
      case ChartRange.monthly:
        chartEntries = recentMonths;
        chartLabelBuilder = (entry) => formatShortMonth(entry.date);
        chartTooltipBuilder = (entry) => formatMonthYear(entry.date);
      case ChartRange.yearly:
        chartEntries = data.years;
        chartLabelBuilder = (entry) => '${entry.date.year}';
      case ChartRange.topDays:
        chartEntries = data.topDays;
        chartLabelBuilder = (entry) => formatShortDate(entry.date);
        chartTooltipBuilder = (entry) => formatIsoDate(entry.date);
    }

    final cycleTotal = cycleEntry?.total ?? 0;
    final cycleDelta = (prevCycleEntry == null || prevCycleEntry.total <= 0)
        ? null
        : (cycleTotal - prevCycleEntry.total) / prevCycleEntry.total * 100;

    final trackedDaysCount = math.max(1, cycleDays.length);
    final dailyAverage = cycleTotal / trackedDaysCount;
    final projectedTotal = (dailyAverage * cycle.totalDays).round();

    final cap = _settings.monthlyCapBytes;
    final hasCap = cap != null && cap > 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroTelemetryBanner(
            data: data,
            cycle: cycle,
            cycleEntry: cycleEntry,
            previousEntry: prevCycleEntry,
            cycleDelta: cycleDelta,
            downRate: _downRate,
            upRate: _upRate,
            projectedTotal: projectedTotal,
            wifiLink: _wifiLink,
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final todayRx = today?.rx ?? 0;
              final todayTotal = today?.total ?? 0;
              final todayRxRatio =
              todayTotal > 0 ? (todayRx / todayTotal).clamp(0.0, 1.0) : 0.5;

              final cards = <Widget>[
                StatCard(
                  label: 'Today',
                  value: formatBytes(todayTotal),
                  details:
                  '↓ ${formatBytes(todayRx)}  ·  ↑ ${formatBytes(today?.tx ?? 0)}',
                  icon: Icons.today_outlined,
                  accent: palette.download,
                  footer: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 4,
                      child: Row(
                        children: [
                          Expanded(
                            flex: (todayRxRatio * 1000).round().clamp(1, 999),
                            child: Container(color: palette.download),
                          ),
                          Expanded(
                            flex: ((1 - todayRxRatio) * 1000)
                                .round()
                                .clamp(1, 999),
                            child: Container(color: palette.upload),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                StatCard(
                  label: 'Live Throughput',
                  value: formatRate(_downRate),
                  details: '↑ ${formatRate(_upRate)} upload',
                  icon: Icons.bolt_rounded,
                  accent: palette.total,
                  footer: DualOscilloscope(
                    downSamples: _downHistory,
                    upSamples: _upHistory,
                    peakDown: _peakDownRate,
                    peakUp: _peakUpRate,
                    height: 46,
                  ),
                ),
                StatCard(
                  label: 'Daily Average',
                  value: formatBytes(dailyAverage.round()),
                  details:
                  'across $trackedDaysCount tracked day${trackedDaysCount == 1 ? '' : 's'}',
                  icon: Icons.trending_up_rounded,
                  accent: palette.upload,
                ),
              ];

              const gap = SizedBox(width: 14, height: 14);
              if (constraints.maxWidth >= 860) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        Expanded(child: cards[i]),
                        if (i < cards.length - 1) gap,
                      ],
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    cards[i],
                    if (i < cards.length - 1) gap,
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final leftColumn = <Widget>[
                _buildChartPanel(
                  palette,
                  chartEntries,
                  chartLabelBuilder,
                  chartTooltipBuilder,
                ),
                const SizedBox(height: 14),
                ActivityInsightsPanel(
                  data: data,
                  exporting: _exporting,
                  onExportCsv: () => unawaited(_exportReport(asJson: false)),
                  onExportJson: () => unawaited(_exportReport(asJson: true)),
                ),
              ];

              final rightColumn = <Widget>[
                if (hasCap) ...[
                  _buildCapCard(theme, palette, cycle, cycleEntry),
                  const SizedBox(height: 14),
                ],
                NetworkCard(
                  localInterfaces: _localInterfaces,
                  publicInfo: _publicInfo,
                  networkLoading: _networkLoading,
                  speedRunning: _speedRunning,
                  speedStatus: _speedStatus,
                  speedResult: _speedResult,
                  speedError: _speedError,
                  wifiLink: _wifiLink,
                  speedHistory: _speedHistory,
                  onRunSpeedTest: () => unawaited(_runSpeedTest()),
                  onCancelSpeedTest: () => _cancelSpeedTest?.call(),
                  onRefreshNetwork: () => unawaited(
                    Future.wait([_loadNetworkInfo(), _loadWifiLink()]),
                  ),
                  onClearSpeedHistory: () => unawaited(_clearSpeedHistory()),
                ),
                const SizedBox(height: 14),
                _buildHistoryPanel(theme, palette, months),
              ];

              if (constraints.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: leftColumn,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 4,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rightColumn,
                      ),
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...leftColumn,
                  const SizedBox(height: 14),
                  ...rightColumn,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Text(
            'Tracked locally by vnStat since ${formatIsoDate(data.firstTrackedDate)}. '
                'Hover any bar for exact ↓ Rx / ↑ Tx breakdown.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.mutedText,
              fontFamily: 'monospace',
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartPanel(
      AppPalette palette,
      List<TrafficEntry> entries,
      String Function(TrafficEntry entry)? labelBuilder,
      String Function(TrafficEntry entry)? tooltipLabelBuilder,
      ) {
    return Panel(
      title: 'Traffic Telemetry',
      tag: '${entries.length} samples',
      accent: palette.download,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              _PillTabGroup<ChartRange>(
                items: ChartRange.values,
                selected: _range,
                labelOf: (r) => r.label,
                onSelected: (r) => setState(() => _range = r),
              ),
              _PillTabGroup<ChartMetric>(
                items: ChartMetric.values,
                selected: _metric,
                labelOf: (m) => m.label,
                onSelected: (m) => setState(() => _metric = m),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TrafficChart(
            entries: entries,
            metric: _metric,
            labelBuilder: labelBuilder,
            tooltipLabelBuilder: tooltipLabelBuilder,
            height: 290,
          ),
        ],
      ),
    );
  }

  Widget _buildCapCard(
      ThemeData theme,
      AppPalette palette,
      BillingCycle cycle,
      TrafficEntry? cycleEntry,
      ) {
    final cap = _settings.monthlyCapBytes!;
    final used = cycleEntry?.total ?? 0;
    final ratio = (used / cap).clamp(0.0, 1.0);
    final percent = used / cap * 100;
    final remaining = cap - used;
    final safeDailyBytes =
    remaining > 0 ? (remaining / cycle.daysRemaining).round() : 0;

    final Color color;
    final String status;
    if (percent >= 100) {
      color = palette.negative;
      status = 'LIMIT REACHED';
    } else if (percent >= _settings.warnPercent) {
      color = palette.warning;
      status = 'APPROACHING LIMIT';
    } else {
      color = palette.positive;
      status = 'WITHIN LIMIT';
    }

    return Panel(
      title: cycle.isCalendarMonth ? 'Monthly Cap' : 'Cycle Cap',
      subtitle: '$status · ${percent.toStringAsFixed(1)}% · ${cycle.daysRemaining}d left',
      accent: color,
      trailing: Text(
        '${formatBytes(used)}\n/ ${formatBytes(cap)}',
        textAlign: TextAlign.right,
        style: theme.textTheme.labelMedium?.copyWith(
          color: palette.mutedText,
          fontFamily: 'monospace',
          fontFeatures: _tabular,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              color: color,
              backgroundColor: palette.chipTrack,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  used >= cap
                      ? 'Exceeded by ${formatBytes(used - cap)}'
                      : '${formatBytes(remaining)} left',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: color,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    fontFeatures: _tabular,
                  ),
                ),
              ),
              if (remaining > 0)
                Text(
                  '${formatBytes(safeDailyBytes)}/day budget',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.mutedText,
                    fontFamily: 'monospace',
                    fontFeatures: _tabular,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryPanel(
      ThemeData theme,
      AppPalette palette,
      List<TrafficEntry> months,
      ) {
    final maxTotal = months.fold<int>(0, (a, e) => a > e.total ? a : e.total);
    final now = DateTime.now();

    return Panel(
      title: 'Monthly History',
      tag: months.isEmpty ? null : '${months.length} mo',
      accent: palette.upload,
      child: months.isEmpty
          ? Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'No monthly data recorded yet.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.mutedText,
            fontFamily: 'monospace',
          ),
        ),
      )
          : Column(
        children: [
          for (final entry in months)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Tooltip(
                message:
                '↓ ${formatBytes(entry.rx)}   ↑ ${formatBytes(entry.tx)}',
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 74),
                      child: Text(
                        '${formatShortMonth(entry.date)} ${entry.date.year}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: entry.date.year == now.year &&
                              entry.date.month == now.month
                              ? palette.accent
                              : palette.mutedText,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: maxTotal == 0
                              ? 0.0
                              : entry.total / maxTotal,
                          minHeight: 7,
                          color: entry.date.year == now.year &&
                              entry.date.month == now.month
                              ? palette.accent
                              : palette.upload,
                          backgroundColor: palette.chipTrack,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      formatBytes(entry.total),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildErrorView(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 44, color: palette.negative),
              const SizedBox(height: 12),
              Text(
                'Could not read vnStat data',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.mutedText,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openSettings,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Change interface'),
                  ),
                  FilledButton.icon(
                    onPressed: () => unawaited(_load()),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMissingView(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 540),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.border),
          ),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [palette.heroStart, palette.heroEnd],
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(color: palette.heroBorder),
                ),
                child: Icon(
                  Icons.terminal_rounded,
                  size: 44,
                  color: palette.accent,
                ),
              ),
              const SizedBox(height: 20),
              Text('vnStat is required', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 10),
              Text(
                'WiFi Usage reads your local traffic history from vnStat.\n\n'
                    'The one-click setup installs vnStat into ~/.local/bin '
                    '(no root password needed) and enables its user service.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: palette.mutedText),
              ),
              const SizedBox(height: 24),
              _InstallButton(onPressed: _installDependencies),
              if (_installError != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.negative.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: palette.negative.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    _installError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.negative,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => unawaited(_bootstrap()),
                child: const Text('Check again'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstallProgress(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580),
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: palette.border),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                const SizedBox(width: 14),
                Text(
                  'Installing vnStat…',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              height: 230,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.chipTrack,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Scrollbar(
                controller: _logScrollController,
                child: SingleChildScrollView(
                  controller: _logScrollController,
                  child: Text(
                    _installLog.isEmpty ? 'Starting…' : _installLog,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillTabGroup<T> extends StatelessWidget {
  const _PillTabGroup({
    required this.items,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final List<T> items;
  final T selected;
  final String Function(T item) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.chipTrack,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Wrap(
        spacing: 2,
        runSpacing: 2,
        children: [
          for (final item in items)
            _PillTab(
              label: labelOf(item),
              selected: item == selected,
              onTap: () => onSelected(item),
            ),
        ],
      ),
    );
  }
}

class _PillTab extends StatelessWidget {
  const _PillTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Material(
      color: selected ? palette.cardElevated : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: selected
              ? BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: palette.borderBright),
          )
              : null,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontFamily: 'monospace',
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? palette.accent : palette.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

class _InstallButton extends StatelessWidget {
  const _InstallButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [palette.heroStart, palette.heroEnd],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.heroBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.download_rounded, color: palette.accent),
              const SizedBox(width: 10),
              const Text(
                'Install vnStat',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}