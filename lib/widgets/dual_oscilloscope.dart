import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/app_palette.dart';
import '../utils/formatters.dart';

/// Live rolling dual-series oscilloscope for download & upload transfer rates.
class DualOscilloscope extends StatelessWidget {
  const DualOscilloscope({
    super.key,
    required this.downSamples,
    required this.upSamples,
    required this.peakDown,
    required this.peakUp,
    this.height = 56,
  });

  final List<double> downSamples;
  final List<double> upSamples;
  final double peakDown;
  final double peakUp;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    var maxRate = 1024.0;
    for (final v in downSamples) {
      if (v > maxRate) maxRate = v;
    }
    for (final v in upSamples) {
      if (v > maxRate) maxRate = v;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: height,
          decoration: BoxDecoration(
            color: palette.chipTrack,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: palette.border),
          ),
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _OscilloscopePainter(
                    downSamples: downSamples,
                    upSamples: upSamples,
                    maxRate: maxRate,
                    downColor: palette.download,
                    upColor: palette.upload,
                    gridColor: palette.border,
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 2,
                child: Text(
                  formatRate(maxRate, decimals: 0),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.mutedText,
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Expanded(
              child: Text(
                'Peak ↓ ${formatRate(peakDown)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.download,
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '↑ ${formatRate(peakUp)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: palette.upload,
                fontFamily: 'monospace',
                fontSize: 10.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OscilloscopePainter extends CustomPainter {
  _OscilloscopePainter({
    required this.downSamples,
    required this.upSamples,
    required this.maxRate,
    required this.downColor,
    required this.upColor,
    required this.gridColor,
  });

  final List<double> downSamples;
  final List<double> upSamples;
  final double maxRate;
  final Color downColor;
  final Color upColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.5;
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);

    _drawSeries(canvas, size, upSamples, upColor, fillAlpha: 0.12);
    _drawSeries(canvas, size, downSamples, downColor, fillAlpha: 0.22);
  }

  void _drawSeries(
      Canvas canvas,
      Size size,
      List<double> samples,
      Color color, {
        required double fillAlpha,
      }) {
    if (samples.length < 2) return;
    final count = samples.length;
    final stepX = size.width / math.max(1, count - 1);
    final points = <Offset>[];
    for (var i = 0; i < count; i++) {
      final norm = (samples[i] / maxRate).clamp(0.0, 1.0);
      final y = size.height - (norm * (size.height - 6) + 2);
      points.add(Offset(i * stepX, y));
    }

    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }

    final area = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: fillAlpha),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final last = points.last;
    canvas.drawCircle(last, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _OscilloscopePainter oldDelegate) {
    return !listEquals(oldDelegate.downSamples, downSamples) ||
        !listEquals(oldDelegate.upSamples, upSamples) ||
        oldDelegate.maxRate != maxRate ||
        oldDelegate.downColor != downColor ||
        oldDelegate.upColor != upColor;
  }
}