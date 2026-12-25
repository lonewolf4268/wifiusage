import 'package:material_ui/material_ui.dart';

import '../services/settings_service.dart';
import '../utils/app_palette.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    required this.initialSettings,
    required this.availableInterfaces,
    required this.trayAvailable,
  });

  final AppSettings initialSettings;
  final List<String> availableInterfaces;
  final bool trayAvailable;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _capController;
  late bool _startInTray;
  late bool _closeToTray;
  late bool _capAlertsEnabled;
  late int _warnPercent;
  late int _billingCycleDay;
  late String _themeMode;
  late String? _interfaceName;
  String? _capError;

  @override
  void initState() {
    super.initState();
    final cap = widget.initialSettings.monthlyCapBytes;
    _capController = TextEditingController(
      text: cap == null ? '' : (cap / (1024 * 1024 * 1024)).toStringAsFixed(2),
    );
    _startInTray = widget.initialSettings.startInTray;
    _closeToTray = widget.initialSettings.closeToTray;
    _capAlertsEnabled = widget.initialSettings.capAlertsEnabled;
    _warnPercent = widget.initialSettings.warnPercent;
    _billingCycleDay = widget.initialSettings.billingCycleDay;
    _themeMode = widget.initialSettings.themeMode;
    _interfaceName = widget.initialSettings.interfaceName;
  }

  @override
  void dispose() {
    _capController.dispose();
    super.dispose();
  }

  String _ordinalDay(int day) {
    if (day == 1) return '1st (Calendar month)';
    if (day == 2 || day == 22) return '${day}nd of month';
    if (day == 3 || day == 23) return '${day}rd of month';
    if (day == 21) return '21st of month';
    return '${day}th of month';
  }

  void _save() {
    final raw = _capController.text.trim();
    int? monthlyCapBytes;
    if (raw.isNotEmpty) {
      final gib = double.tryParse(raw);
      if (gib == null || gib <= 0) {
        setState(() {
          _capError =
          'Enter a positive number in GiB, or leave blank for none.';
        });
        return;
      }
      monthlyCapBytes = (gib * 1024 * 1024 * 1024).round();
    }

    final resetAlerts = monthlyCapBytes != widget.initialSettings.monthlyCapBytes ||
        _billingCycleDay != widget.initialSettings.billingCycleDay ||
        _warnPercent != widget.initialSettings.warnPercent;

    Navigator.pop(
      context,
      widget.initialSettings.copyWith(
        monthlyCapBytes: monthlyCapBytes,
        warnPercent: _warnPercent,
        billingCycleDay: _billingCycleDay,
        capAlertsEnabled: _capAlertsEnabled,
        lastWarnCycleKey: resetAlerts
            ? null
            : widget.initialSettings.lastWarnCycleKey,
        lastCapCycleKey: resetAlerts
            ? null
            : widget.initialSettings.lastCapCycleKey,
        startInTray: _startInTray,
        closeToTray: _closeToTray,
        themeMode: _themeMode,
        interfaceName: _interfaceName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final interfaces = <String>{
      ...widget.availableInterfaces,
      ?_interfaceName,
    }.toList();

    return AlertDialog(
      backgroundColor: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.border),
      ),
      title: const Text('Settings'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Theme', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                    ButtonSegment(value: 'system', label: Text('System')),
                  ],
                  selected: {_themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) =>
                      setState(() => _themeMode = selection.first),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: _interfaceName,
                decoration: const InputDecoration(
                  labelText: 'Network interface',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Auto-detect active Wi-Fi'),
                  ),
                  for (final iface in interfaces)
                    DropdownMenuItem<String?>(
                      value: iface,
                      child: Text(
                        iface,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _interfaceName = value),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: _billingCycleDay,
                decoration: const InputDecoration(
                  labelText: 'Billing cycle reset day',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (var day = 1; day <= 28; day++)
                    DropdownMenuItem<int>(
                      value: day,
                      child: Text(_ordinalDay(day)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _billingCycleDay = value);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _capController,
                decoration: InputDecoration(
                  labelText: 'Cycle data cap',
                  hintText: 'Leave blank for unlimited',
                  suffixText: 'GiB',
                  errorText: _capError,
                  border: const OutlineInputBorder(),
                  suffixIcon: _capController.text.isEmpty
                      ? null
                      : IconButton(
                    tooltip: 'Clear cap',
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    onPressed: () => setState(() {
                      _capController.clear();
                      _capError = null;
                    }),
                  ),
                ),
                keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() => _capError = null),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Warn at cap threshold',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$_warnPercent%',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontFamily: 'monospace',
                      color: palette.accent,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _warnPercent.toDouble(),
                min: 50,
                max: 100,
                divisions: 10,
                label: '$_warnPercent%',
                onChanged: (value) =>
                    setState(() => _warnPercent = value.round()),
              ),
              const Divider(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Desktop alerts for data cap'),
                value: _capAlertsEnabled,
                onChanged: (value) =>
                    setState(() => _capAlertsEnabled = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Start minimized to tray'),
                value: _startInTray,
                onChanged: (value) => setState(() => _startInTray = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Close button minimizes to tray'),
                value: _closeToTray,
                onChanged: (value) => setState(() => _closeToTray = value),
              ),
              if (!widget.trayAvailable)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'No system tray host was detected in this desktop session, '
                        'so tray options will take effect once one is available.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.mutedText,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}