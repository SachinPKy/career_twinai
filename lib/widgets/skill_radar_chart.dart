import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SkillRadarChart extends StatelessWidget {
  final Map<String, double> studentVector;
  final Map<String, double> benchmarkVector;
  final List<String> labels;

  const SkillRadarChart({
    super.key,
    required this.studentVector,
    required this.benchmarkVector,
    this.labels = const [
      "DSA & Coding",
      "System Design",
      "Cloud & DevOps",
      "AI & Data",
      "Web & Mobile",
      "Soft Skills"
    ],
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.3,
      child: CustomPaint(
        painter: RadarChartPainter(
          studentValues: labels.map((l) => studentVector[l] ?? 50.0).toList(),
          benchmarkValues: labels.map((l) => benchmarkVector[l] ?? 70.0).toList(),
          labels: labels,
          primaryColor: AppColors.primary,
          benchmarkColor: AppColors.secondary,
        ),
      ),
    );
  }
}

class RadarChartPainter extends CustomPainter {
  final List<double> studentValues;
  final List<double> benchmarkValues;
  final List<String> labels;
  final Color primaryColor;
  final Color benchmarkColor;

  RadarChartPainter({
    required this.studentValues,
    required this.benchmarkValues,
    required this.labels,
    required this.primaryColor,
    required this.benchmarkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 36;
    final numSides = labels.length;
    final angleStep = (2 * pi) / numSides;

    // Paints
    final gridPaint = Paint()
      ..color = const Color(0xFFE0E5EC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final axisPaint = Paint()
      ..color = const Color(0xFFD0D7E2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final benchmarkLinePaint = Paint()
      ..color = benchmarkColor.withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final benchmarkFillPaint = Paint()
      ..color = benchmarkColor.withOpacity(0.12)
      ..style = PaintingStyle.fill;

    final studentLinePaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8;

    final studentFillPaint = Paint()
      ..color = primaryColor.withOpacity(0.25)
      ..style = PaintingStyle.fill;

    final pointPaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.fill;

    // 1. Draw Concentric Web Grids (20%, 40%, 60%, 80%, 100%)
    for (int step = 1; step <= 5; step++) {
      final stepRadius = (radius / 5) * step;
      final webPath = Path();
      for (int i = 0; i < numSides; i++) {
        final angle = i * angleStep - (pi / 2);
        final x = center.dx + stepRadius * cos(angle);
        final y = center.dy + stepRadius * sin(angle);
        if (i == 0) {
          webPath.moveTo(x, y);
        } else {
          webPath.lineTo(x, y);
        }
      }
      webPath.close();
      canvas.drawPath(webPath, gridPaint);
    }

    // 2. Draw Spokes / Axes
    for (int i = 0; i < numSides; i++) {
      final angle = i * angleStep - (pi / 2);
      final x = center.dx + radius * cos(angle);
      final y = center.dy + radius * sin(angle);
      canvas.drawLine(center, Offset(x, y), axisPaint);

      // Draw Axis Labels
      final labelRadius = radius + 22;
      final lx = center.dx + labelRadius * cos(angle);
      final ly = center.dy + labelRadius * sin(angle);

      final textSpan = TextSpan(
        text: labels[i],
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: Color(0xFF4A5568),
        ),
      );

      final textPainter = TextPainter(
        text: textSpan,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(lx - textPainter.width / 2, ly - textPainter.height / 2),
      );
    }

    // 3. Draw Benchmark Polygon
    final benchmarkPath = Path();
    for (int i = 0; i < numSides; i++) {
      final val = (benchmarkValues[i].clamp(0.0, 100.0)) / 100.0;
      final angle = i * angleStep - (pi / 2);
      final x = center.dx + (radius * val) * cos(angle);
      final y = center.dy + (radius * val) * sin(angle);
      if (i == 0) {
        benchmarkPath.moveTo(x, y);
      } else {
        benchmarkPath.lineTo(x, y);
      }
    }
    benchmarkPath.close();
    canvas.drawPath(benchmarkPath, benchmarkFillPaint);
    canvas.drawPath(benchmarkPath, benchmarkLinePaint);

    // 4. Draw Student Twin Polygon
    final studentPath = Path();
    final List<Offset> studentPoints = [];
    for (int i = 0; i < numSides; i++) {
      final val = (studentValues[i].clamp(0.0, 100.0)) / 100.0;
      final angle = i * angleStep - (pi / 2);
      final x = center.dx + (radius * val) * cos(angle);
      final y = center.dy + (radius * val) * sin(angle);
      final pt = Offset(x, y);
      studentPoints.add(pt);
      if (i == 0) {
        studentPath.moveTo(x, y);
      } else {
        studentPath.lineTo(x, y);
      }
    }
    studentPath.close();
    canvas.drawPath(studentPath, studentFillPaint);
    canvas.drawPath(studentPath, studentLinePaint);

    // Draw vertex dots
    for (final pt in studentPoints) {
      canvas.drawCircle(pt, 4.0, pointPaint);
      canvas.drawCircle(pt, 2.0, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant RadarChartPainter oldDelegate) {
    return oldDelegate.studentValues != studentValues ||
        oldDelegate.benchmarkValues != benchmarkValues;
  }
}
