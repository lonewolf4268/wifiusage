import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/network_info.dart';
import '../models/vnstat_models.dart';
import '../services/dependency_service.dart';
import '../services/network_service.dart';
import '../services/settings_service.dart';
import '../services/vnstat_service.dart';
import '../utils/formatters.dart';
import '../widgets/stat_card.dart';
import '../widgets/traffic_chart.dart';

enum ChartRange { fiveMinutes, hourly, daily, monthly, yearly, topDays }

extension ChartRangeX on ChartRange {
  String get label => switch (this) {
        ChartRange.fiveMinutes => '5 min',
        ChartRange.hourly => 'Last 24h',
        ChartRange.daily => 'Daily',
        ChartRange.monthly => 'Monthly',
        ChartRange.yearly => 'Yearly',
        ChartRange.topDays => 'Top days',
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
  });

  final VnstatService? service;
  final AppSettings initialSettings;
  final SettingsService settingsService;
  final void Function(double downBps, double upBps)? onRates;
  final ValueChanged<AppSettings>? onSettingsChanged;
  final bool trayAvailable;
  final DependencyService? dependencyService;
  final NetworkService? networkService;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final VnstatService _service =
      widget.service ?? const VnstatService();

  AppSettings _settings = const AppSettings();

  VnstatData? _data;
  String? _error;
  bool _loading = true;
  ChartMetric _metric = ChartMetric.download;
  ChartRange _range = ChartRange.daily;

  bool _dependenciesMissing = false;
  bool _installing = false;
  String _installLog = '';
  String? _installError;
  final ScrollController _logScrollController = ScrollController();

  List<({String name, String address})> _localInterfaces = const [];
  PublicNetworkInfo? _publicInfo;
  bool _networkLoading = true;

  bool _speedRunning = false;
  String _speedStatus = '';
  SpeedTestResult? _speedResult;
  String? _speedError;

  double _downRate = 0;
  double _upRate = 0;
  ({int rx, int tx})? _lastTotals;
  DateTime? _lastSampleTime;

  Timer? _refreshTimer;
  Timer? _liveTimer;

  DependencyService get _dependencyService =>
      widget.dependencyService ?? const DependencyService();

  NetworkService get _networkService =>
      widget.networkService ?? const NetworkService();

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    unawaited(_bootstrap());
    unawaited(_loadNetworkInfo());
    _refreshTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => unawaited(_load()));
    _liveTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_sampleLive()),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _liveTimer?.cancel();
    _logScrollController.dispose();
    super.dispose();
  }

  /// Checks for vnStat before touching any data.
  Future<void> _bootstrap() async {
    setState(() => _loading = true);
    final status = await _dependencyService.check();
    if (!mounted) return;
    setState(() => _dependenciesMissing = !status.installed);
    if (!status.installed) {
      setState(() => _loading = false);
      return;
    }
    await _load();
  }

  Future<void> _installDependencies() async {
    setState(() {
      _installing = true;
      _installError = null;
      _installLog = '';
    });
    try {
      await for (final line in _dependencyService.install()) {
        if (!mounted) return;
        setState(() => _installLog += '$line\n');
        if (_logScrollController.hasClients) {
          _logScrollController.jumpTo(
            _logScrollController.position.maxScrollExtent,
          );
        }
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
      final data = await _service.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sampleLive() async {
    try {
      final totals = await _service.totals();
      if (!mounted) return;
      final now = DateTime.now();
      final last = _lastTotals;
      final lastTime = _lastSampleTime;
      if (last != null && lastTime != null) {
        final seconds = now.difference(lastTime).inMicroseconds / 1e6;
        if (seconds > 0) {
          final downDelta = totals.rx - last.rx;
          final upDelta = totals.tx - last.tx;
          setState(() {
            _downRate = downDelta <= 0 ? 0 : downDelta / seconds;
            _upRate = upDelta <= 0 ? 0 : upDelta / seconds;
          });
          widget.onRates?.call(_downRate, _upRate);
        }
      }
      _lastTotals = totals;
      _lastSampleTime = now;
    } catch (_) {
      // A transient sampling error shouldn't break the dashboard.
    }
  }

  Future<void> _loadNetworkInfo() async {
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

  Future<void> _runSpeedTest() async {
    setState(() {
      _speedRunning = true;
      _speedError = null;
      _speedStatus = 'Starting…';
    });
    try {
      final result = await _networkService.runSpeedTest(
        onStatus: (status) {
          if (mounted) setState(() => _speedStatus = status);
        },
      );
      if (!mounted) return;
      setState(() {
        _speedResult = result;
        _speedStatus = '';
      });
    } catch (e) {
      if (mounted) setState(() => _speedError = e.toString());
    } finally {
      if (mounted) setState(() => _speedRunning = false);
    }
  }

  Future<void> _openSettings() async {
    final capController = TextEditingController(
      text: _settings.monthlyCapBytes == null
          ? ''
          : (_settings.monthlyCapBytes! / (1024 * 1024 * 1024))
              .toStringAsFixed(2),
    );
    var startInTray = _settings.startInTray;
    var closeToTray = _settings.closeToTray;
    var warnPercent = _settings.warnPercent;
    var themeMode = _settings.themeMode;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Settings'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme'),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'system', label: Text('System')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                  ],
                  selected: {themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) =>
                      setState(() => themeMode = selection.first),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: capController,
                  decoration: const InputDecoration(
                    labelText: 'Monthly data cap',
                    suffixText: 'GiB',
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 8),
                Text('Warn at $warnPercent% of the cap'),
                Slider(
                  value: warnPercent.toDouble(),
                  min: 50,
                  max: 100,
                  divisions: 10,
                  label: '$warnPercent%',
                  onChanged: (value) =>
                      setState(() => warnPercent = value.round()),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Start minimized to tray'),
                  value: startInTray,
                  onChanged: (value) => setState(() => startInTray = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Close button minimizes to tray'),
                  value: closeToTray,
                  onChanged: (value) => setState(() => closeToTray = value),
                ),
                if (!widget.trayAvailable)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Note: no tray host was found in this session, so the '
                      'tray options have no effect until one is available.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final gib = double.tryParse(capController.text.trim());
      final updated = _settings.copyWith(
        monthlyCapBytes: (gib == null || gib <= 0)
            ? null
            : (gib * 1024 * 1024 * 1024).round(),
        warnPercent: warnPercent,
        startInTray: startInTray,
        closeToTray: closeToTray,
        themeMode: themeMode,
      );
      setState(() => _settings = updated);
      await widget.settingsService.save(updated);
      widget.onSettingsChanged?.call(updated);
    }
    capController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = _data;
    final now = DateTime.now();
    final today = data?.entryForDay(now);
    final month = data?.entryForMonth(now.year, now.month);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('WiFi Usage'),
            if (data != null)
              Text(
                '${data.interfaceName} · updated ${formatClock(data.updated)}',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => unawaited(_bootstrap()),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _buildBody(context, data, today, month),
    );
  }

  Widget _buildBody(
    BuildContext context,
    VnstatData? data,
    TrafficEntry? today,
    TrafficEntry? month,
  ) {
    final theme = Theme.of(context);

    if (_installing) {
      return _buildInstallProgress(context);
    }

    if (data == null && _dependenciesMissing) {
      return _buildMissingView(context);
    }

    if (data == null && _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 44),
              const SizedBox(height: 12),
              Text('Could not read vnStat data',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => unawaited(_load()),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (data == null && _loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final now = DateTime.now();
    final daysOfThisMonth = data!.days
        .where((e) => e.date.year == now.year && e.date.month == now.month)
        .toList(growable: false);
    final months = data.months.reversed.toList(growable: false);
    final recentMonths = data.months.length <= 12
        ? data.months
        : data.months.sublist(data.months.length - 12);

    late List<TrafficEntry> chartEntries;
    String Function(TrafficEntry entry)? chartLabelBuilder;
    switch (_range) {
      case ChartRange.fiveMinutes:
        chartEntries = data.lastFiveMinutes(24);
        chartLabelBuilder = (entry) =>
            '${entry.date.hour.toString().padLeft(2, '0')}:'
            '${entry.date.minute.toString().padLeft(2, '0')}';
      case ChartRange.hourly:
        chartEntries = data.lastHours(24);
        chartLabelBuilder = (entry) =>
            '${entry.date.hour.toString().padLeft(2, '0')}:00';
      case ChartRange.daily:
        chartEntries = daysOfThisMonth;
      case ChartRange.monthly:
        chartEntries = recentMonths;
        chartLabelBuilder = (entry) => formatShortMonth(entry.date);
      case ChartRange.yearly:
        chartEntries = data.years;
        chartLabelBuilder = (entry) => '${entry.date.year}';
      case ChartRange.topDays:
        chartEntries = data.topDays;
        chartLabelBuilder = (entry) => '${entry.date.day}/${entry.date.month}';
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final cards = <Widget>[
                StatCard(
                  label: 'Today',
                  value: formatBytes(today?.total ?? 0),
                  details:
                      '↓ ${formatBytes(today?.rx ?? 0)}  ·  ↑ ${formatBytes(today?.tx ?? 0)}',
                  icon: Icons.today_outlined,
                  accent: theme.colorScheme.primary,
                ),
                StatCard(
                  label: 'This month',
                  value: formatBytes(month?.total ?? 0),
                  details:
                      '↓ ${formatBytes(month?.rx ?? 0)}  ·  ↑ ${formatBytes(month?.tx ?? 0)}',
                  icon: Icons.calendar_month_outlined,
                  accent: theme.colorScheme.secondary,
                ),
                StatCard(
                  label: 'Live now',
                  value: formatRate(_downRate),
                  details: '↑ ${formatRate(_upRate)} upload',
                  icon: Icons.speed_outlined,
                  accent: theme.colorScheme.tertiary,
                ),
              ];

              const gap = SizedBox(width: 12, height: 12);
              if (constraints.maxWidth >= 900) {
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
          const SizedBox(height: 12),
          _buildCapCard(theme, data, month),
          if (_settings.monthlyCapBytes != null &&
              _settings.monthlyCapBytes! > 0)
            const SizedBox(height: 12),
          _buildNetworkCard(theme),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text('Usage', style: theme.textTheme.titleMedium),
                      SegmentedButton<ChartRange>(
                        segments: [
                          for (final range in ChartRange.values)
                            ButtonSegment(value: range, label: Text(range.label)),
                        ],
                        selected: {_range},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) =>
                            setState(() => _range = selection.first),
                      ),
                      SegmentedButton<ChartMetric>(
                        segments: const [
                          ButtonSegment(
                            value: ChartMetric.download,
                            label: Text('Download'),
                          ),
                          ButtonSegment(
                            value: ChartMetric.upload,
                            label: Text('Upload'),
                          ),
                          ButtonSegment(
                            value: ChartMetric.total,
                            label: Text('Total'),
                          ),
                        ],
                        selected: {_metric},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) =>
                            setState(() => _metric = selection.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TrafficChart(
                    entries: chartEntries,
                    metric: _metric,
                    labelBuilder: chartLabelBuilder,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Text('Monthly history',
                        style: theme.textTheme.titleMedium),
                  ),
                  if (months.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No monthly data yet.'),
                    )
                  else
                    for (final entry in months)
                      ListTile(
                        leading:
                            const Icon(Icons.calendar_view_month_outlined),
                        title: Text(formatMonthYear(entry.date)),
                        subtitle: Text(
                          '↓ ${formatBytes(entry.rx)}  ·  ↑ ${formatBytes(entry.tx)}',
                        ),
                        trailing: Text(
                          formatBytes(entry.total),
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tracked locally by vnStat since ${data.updated.year}-${data.updated.month.toString().padLeft(2, '0')}-${data.updated.day.toString().padLeft(2, '0')}. '
            'Usage before that date is not included.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildCapCard(ThemeData theme, VnstatData data, TrafficEntry? month) {
    final cap = _settings.monthlyCapBytes;
    if (cap == null || cap <= 0) return const SizedBox.shrink();

    final used = month?.total ?? 0;
    final ratio = (used / cap).clamp(0.0, 1.0);
    final percent = ratio * 100;

    final Color color;
    final String status;
    if (percent >= 100) {
      color = Colors.red;
      status = 'Limit reached';
    } else if (percent >= _settings.warnPercent) {
      color = Colors.orange;
      status = 'Approaching limit';
    } else {
      color = theme.colorScheme.primary;
      status = 'Within limit';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.data_usage_outlined, size: 20, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Monthly data cap', style: theme.textTheme.titleMedium),
                ),
                Text(
                  '${formatBytes(used)} of ${formatBytes(cap)}',
                  style: theme.textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: ratio,
              color: color,
              backgroundColor: theme.colorScheme.outlineVariant,
              minHeight: 8,
            ),
            const SizedBox(height: 8),
            Text(
              '$status · ${percent.toStringAsFixed(1)}% used',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMissingView(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 540),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_download_outlined,
                  size: 54,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text('vnStat is required', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 10),
              Text(
                'WiFi Usage reads your local traffic history from vnStat.\n\n'
                'It looks like vnStat is not installed. The one-click setup '
                'installs it into your home directory (no administrator '
                'password needed) and starts its background service.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              _InstallButton(onPressed: _installDependencies),
              if (_installError != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _installError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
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
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 14),
                Text('Installing dependencies…',
                    style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              height: 230,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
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

  Widget _buildNetworkCard(ThemeData theme) {
    final localIp =
        _localInterfaces.isEmpty ? '—' : _localInterfaces.first.address;
    final publicIp = _publicInfo?.ip ?? '—';
    final place = _publicInfo?.place ?? '';
    final isp = _publicInfo?.isp ?? '';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lan_outlined,
                    size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                    child: Text('Network', style: theme.textTheme.titleMedium)),
                if (_networkLoading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _MiniStat(label: 'Local IP', value: localIp)),
                const SizedBox(width: 12),
                Expanded(child: _MiniStat(label: 'Public IP', value: publicIp)),
              ],
            ),
            const SizedBox(height: 10),
            if (place.isNotEmpty || isp.isNotEmpty)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.location_on_outlined,
                      size: 16, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        if (place.isNotEmpty) place,
                        if (isp.isNotEmpty) isp,
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              )
            else if (!_networkLoading)
              Text(
                'Location unavailable',
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant),
              ),
            const Divider(height: 26),
            _buildSpeedSection(theme),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _speedRunning ? null : _runSpeedTest,
                icon: const Icon(Icons.speed_rounded),
                label: Text(_speedResult == null
                    ? 'Run speed test'
                    : 'Test again'),
              ),
            ),
            if (_speedError != null) ...[
              const SizedBox(height: 10),
              Text(
                _speedError!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSpeedSection(ThemeData theme) {
    if (_speedRunning) {
      return Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _speedStatus.isEmpty ? 'Preparing…' : _speedStatus,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      );
    }

    final result = _speedResult;
    if (result == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _MiniStat(
                label: 'Download',
                value: formatMbps(result.downloadMbps),
                accent: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MiniStat(
                label: 'Upload',
                value: formatMbps(result.uploadMbps),
                accent: theme.colorScheme.tertiary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MiniStat(
                label: 'Latency',
                value: '${result.latencyMs} ms',
                accent: theme.colorScheme.secondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Measured ${formatClock(result.measuredAt)}',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.accent});

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ?? theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallButton extends StatelessWidget {
  const _InstallButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [scheme.primary, scheme.tertiary]),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.download_rounded, color: scheme.onPrimary),
              const SizedBox(width: 10),
              Text(
                'Install dependencies',
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 16,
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
