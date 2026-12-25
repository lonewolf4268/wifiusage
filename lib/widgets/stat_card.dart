import 'package:material_ui/material_ui.dart';

import '../utils/app_palette.dart';
import 'sparkline.dart';

/// A Neo-Terminal metric tile with tabular figures, optional delta chip,
/// optional sparkline, and optional footer widget.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.details,
    this.icon,
    this.accent,
    this.deltaLabel,
    this.deltaColor,
    this.sparklineValues,
    this.sparklineColor,
    this.footer,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final String? details;
  final IconData? icon;
  final Color? accent;

  final String? deltaLabel;
  final Color? deltaColor;

  final List<double>? sparklineValues;
  final Color? sparklineColor;
  final Widget? footer;
  final bool emphasized;

  static const _tabular = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final color = accent ?? palette.accent;

    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      padding: EdgeInsets.all(emphasized ? 20 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withValues(alpha: 0.25)),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.mutedText,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (deltaLabel != null) ...[
                const SizedBox(width: 8),
                _DeltaChip(
                  label: deltaLabel!,
                  color: deltaColor ?? palette.total,
                ),
              ],
            ],
          ),
          SizedBox(height: emphasized ? 14 : 11),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: (emphasized
                  ? theme.textTheme.headlineLarge
                  : theme.textTheme.headlineSmall)
                  ?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontFeatures: _tabular,
                letterSpacing: -0.5,
              ),
            ),
          ),
          if (sparklineValues != null) ...[
            const SizedBox(height: 8),
            Sparkline(
              values: sparklineValues!,
              color: sparklineColor ?? color,
              height: emphasized ? 50 : 34,
            ),
          ],
          if (details != null) ...[
            SizedBox(height: emphasized ? 10 : 7),
            Text(
              details!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.mutedText,
                fontFamily: 'monospace',
                fontSize: 11.5,
                fontFeatures: _tabular,
              ),
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }
}

class _DeltaChip extends StatelessWidget {
  const _DeltaChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontFamily: 'monospace',
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}