import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:frankn/services/dashboard_controller.dart';

class TelemetryStrip extends StatelessWidget {
  final DashboardController controller;

  const TelemetryStrip({super.key, required this.controller});

  static const Color _cpuColor = Color(0xFFF43F5E);
  static const Color _tempColor = Color(0xFFF97316);
  static const Color _ramColor = Color(0xFF94A3B8);
  static const Color _pingColor = Color(0xFF22C55E);

  @override
  Widget build(BuildContext context) {
    final has = controller.hasTelemetry;
    final ramPct = (controller.ramRatio * 100).round();

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0C0D12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _TelemetryColumn(
                label: 'CPU',
                value: has ? '${controller.cpuLoad.toStringAsFixed(1)}%' : '--',
                valueColor: _cpuColor,
                visual: _SparklineVisual(
                  samples: controller.cpuHistory,
                  maxValue: 100.0,
                  color: _cpuColor,
                ),
              ),
            ),
            _divider(),
            Expanded(
              child: _TelemetryColumn(
                label: 'TEMP',
                value: has && controller.cpuTemp > 0
                    ? '${controller.cpuTemp.round()}°C'
                    : '--',
                valueColor: Colors.white,
                visual: _SparklineVisual(
                  samples: controller.tempHistory,
                  maxValue: 100.0,
                  color: _tempColor,
                ),
              ),
            ),
            _divider(),
            Expanded(
              child: _TelemetryColumn(
                label: 'RAM',
                value: has
                    ? '${controller.usedMemGb.toStringAsFixed(1)} GB'
                    : '--',
                valueColor: Colors.white,
                visual: SizedBox(
                  height: 30,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(30, 30),
                      painter: _RamRingGaugePainter(
                        ratio: has ? controller.ramRatio : 0.0,
                        color: _ramColor,
                      ),
                      child: SizedBox(
                        width: 30,
                        height: 30,
                        child: Center(
                          child: Text(
                            has ? '$ramPct' : '-',
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFCBD5E1),
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _divider(),
            Expanded(
              child: _TelemetryColumn(
                label: 'PING',
                value: controller.pingMs > 0 ? '${controller.pingMs}ms' : '--',
                valueColor: _pingColor,
                visual: _SparklineVisual(
                  samples: controller.pingHistory,
                  maxValue: 150.0,
                  color: _pingColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}

class _TelemetryColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final Widget visual;

  const _TelemetryColumn({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.visual,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.0,
              color: Color(0xFF9CA3AF),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: valueColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 8),
          visual,
        ],
      ),
    );
  }
}

class _SparklineVisual extends StatelessWidget {
  final List<double> samples;
  final double maxValue;
  final Color color;

  const _SparklineVisual({
    required this.samples,
    required this.maxValue,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(
          samples: samples,
          maxValue: maxValue,
          color: color,
        ),
      ),
    );
  }
}

class _RamRingGaugePainter extends CustomPainter {
  final double ratio;
  final Color color;

  _RamRingGaugePainter({required this.ratio, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 4) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const startAngle = -math.pi / 2;
    const fullSweep = math.pi * 2;
    canvas.drawArc(rect, startAngle, fullSweep, false, trackPaint);

    final clamped = ratio.clamp(0.0, 1.0);
    if (clamped > 0) {
      final valuePaint = Paint()
        ..color = color
        ..strokeWidth = 3.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, fullSweep * clamped, false, valuePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RamRingGaugePainter oldDelegate) {
    return oldDelegate.ratio != ratio || oldDelegate.color != color;
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> samples;
  final double maxValue;
  final Color color;

  _SparklinePainter({
    required this.samples,
    required this.maxValue,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (samples.length < 2) {
      final y = size.height * 0.7;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        paint..color = color.withValues(alpha: 0.35),
      );
      return;
    }

    final path = Path();
    final fillPath = Path();
    final dx = size.width / (samples.length - 1);

    for (int i = 0; i < samples.length; i++) {
      final norm = (samples[i] / (maxValue > 0 ? maxValue : 1.0)).clamp(
        0.0,
        1.0,
      );
      final x = i * dx;
      final y = size.height - (norm * (size.height - 4)) - 2;
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.color != color ||
        oldDelegate.samples.length != samples.length;
  }
}
