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
  late int _warnPercent;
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
    _warnPercent = widget.initialSettings.warnPercent;
    _themeMode = widget.initialSettings.themeMode;
    _interfaceName = widget.initialSettings.interfaceName;
  }

  @override
  void dispose() {
    _capController.dispose();
    super.dispose();
  }

  void _save() {
    final raw = _capController.text.trim();
    int? monthlyCapBytes;
    if (raw.isNotEmpty) {
      final gib = double.tryParse(raw);
      if (gib == null || gib <= 0) {
        setState(() {
          _capError = 'Enter a positive number in GiB, or leave blank for none.';
        });
        return;
      }
      monthlyCapBytes = (gib * 1024 * 1024 * 1024).round();
    }

    Navigator.pop(
      context,
      widget.initialSettings.copyWith(
        monthlyCapBytes: monthlyCapBytes,
        warnPercent: _warnPercent,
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
      if (_interfaceName != null) _interfaceName!,
    }.toList();

    return AlertDialog(
      backgroundColor: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.border),
      ),
      title: const Text('Settings'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
              const SizedBox(height: 16),
              TextField(
                controller: _capController,
                decoration: InputDecoration(
                  labelText: 'Monthly data cap',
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
                  Text('Warn at cap threshold', style: theme.textTheme.bodyMedium),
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