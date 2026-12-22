import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_colors.dart';

class SpeedGauge extends StatelessWidget {
  const SpeedGauge({
    super.key,
    required this.speedKmh,
    required this.maxSpeedKmh,
    this.hasReading = true,
  });

  final double speedKmh;
  final double maxSpeedKmh;
  final bool hasReading;

  @override
  Widget build(BuildContext context) {
    final clampedSpeed = speedKmh.clamp(0.0, maxSpeedKmh);

    return LayoutBuilder(
      builder: (context, constraints) {
        // 直接把可用空间交给画笔：表盘的宽高限制由 _SpeedGaugePainter 内部
        // 按弧形真实比例求解，避免固定宽高比盒子里出现成片无效留白。
        final maxWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 340.0;
        final maxHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : 260.0;
        final gaugeSize = Size(maxWidth, maxHeight);

        return Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: clampedSpeed),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (context, animatedSpeed, _) {
              return SizedBox(
                width: gaugeSize.width,
                height: gaugeSize.height,
                child: ClipRect(
                  child: CustomPaint(
                    size: gaugeSize,
                    painter: _SpeedGaugePainter(
                      speedKmh: hasReading ? animatedSpeed : 0,
                      hasReading: hasReading,
                      maxSpeedKmh: maxSpeedKmh,
                      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _SpeedGaugePainter extends CustomPainter {
  _SpeedGaugePainter({
    required this.speedKmh,
    required this.maxSpeedKmh,
    this.fontFamily,
    required this.hasReading,
  });

  final double speedKmh;
  final double maxSpeedKmh;

  /// 刻度文字字体，取主题字体以保证与界面其余文字一致
  final String? fontFamily;
  final bool hasReading;

  static const double _startAngle = math.pi * 0.75;
  static const double _sweepAngle = math.pi * 1.5;

  // 非线性刻度：0-160 km/h 展开（占 72% 的弧长），160-400 km/h 压缩（占 28%）
  static const double _breakpointKmh = 160;
  static const double _breakpointFraction = 0.72;

  /// 把速度 km/h 映射到表盘的弧长比例 [0, 1]
  double _speedToFraction(double kmh) {
    final s = kmh.clamp(0.0, maxSpeedKmh);
    if (s <= _breakpointKmh) {
      return (s / _breakpointKmh) * _breakpointFraction;
    }
    return _breakpointFraction +
        ((s - _breakpointKmh) / (maxSpeedKmh - _breakpointKmh)) *
            (1 - _breakpointFraction);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 表盘纵向占用 1.707r（顶端指针刻度到两端弧口的距离）加描边与外发光留白。
    final radius = math.min(
      size.width / 2 - 26,
      math.max(0.0, (size.height - 44) / 1.707),
    );
    if (radius <= 0) return;
    final center = Offset(size.width / 2, radius + 22);

    final arcRect = Rect.fromCircle(center: center, radius: radius);
    final value = _speedToFraction(speedKmh);
    final needleAngle = _startAngle + _sweepAngle * value;

    // 轨道弧
    canvas.drawArc(
      arcRect,
      _startAngle,
      _sweepAngle,
      false,
      Paint()
        ..color = AppColors.track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round,
    );

    // 进度弧：渐变 + 外发光
    if (value > 0.004) {
      final gradient = const SweepGradient(
        startAngle: _startAngle,
        endAngle: _startAngle + _sweepAngle,
        colors: [AppColors.arcLow, AppColors.arcMid, AppColors.arcHigh],
        stops: [0.0, 0.62, 1.0],
      ).createShader(arcRect);

      final arcPaint = Paint()
        ..shader = gradient
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        arcRect,
        _startAngle,
        _sweepAngle * value,
        false,
        Paint()
          ..shader = gradient
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
      canvas.drawArc(
        arcRect,
        _startAngle,
        _sweepAngle * value,
        false,
        arcPaint,
      );
    }

    // 主刻度：0-160 每 20 km/h（展开、刻度更密），160-400 稀疏
    const List<double> majorTickSpeeds = [
      0,
      20,
      40,
      60,
      80,
      100,
      120,
      140,
      160,
      200,
      250,
      300,
      350,
      400,
    ];
    // 次刻度：仅在 0-160 内，每 10 km/h
    const List<double> minorTickSpeeds = [10, 30, 50, 70, 90, 110, 130, 150];

    final minorTickPaint = Paint()
      ..color = const Color(0x2EFFFFFF)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    // 刻度全部画在弧带内侧：弧带占 radius±9，因此刻度从 radius-11 起向内延伸，
    // 避免刻度压在彩色进度弧上形成"划痕"。
    for (final tickSpeed in minorTickSpeeds) {
      final angle = _startAngle + _sweepAngle * _speedToFraction(tickSpeed);
      canvas.drawLine(
        _pointOnCircle(center, radius - 11, angle),
        _pointOnCircle(center, radius - 19, angle),
        minorTickPaint,
      );
    }

    for (final tickSpeed in majorTickSpeeds) {
      final t = _speedToFraction(tickSpeed);
      final angle = _startAngle + _sweepAngle * t;
      final isActive = hasReading && t <= value;

      canvas.drawLine(
        _pointOnCircle(center, radius - 11, angle),
        _pointOnCircle(center, radius - 26, angle),
        Paint()
          ..color = isActive ? AppColors.textPrimary : const Color(0x59FFFFFF)
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );

      _drawCenteredText(
        canvas,
        tickSpeed.round().toString(),
        _pointOnCircle(center, radius - 39, angle),
        TextStyle(
          color: isActive ? AppColors.textPrimary : AppColors.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          fontFamily: fontFamily,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }

    if (hasReading) {
      // 指针：从中心轴射出的等腰三角形，根部完全藏在中心轴之下。
      // 不再额外绘制配重尾针——细长的尾针在 11px 轴心外会露出单边尖刺。
      final normal = Offset(-math.sin(needleAngle), math.cos(needleAngle));
      final tip = _pointOnCircle(center, radius - 26, needleAngle);
      const double baseHalfWidth = 5.0;

      final needlePath = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(
          center.dx + normal.dx * baseHalfWidth,
          center.dy + normal.dy * baseHalfWidth,
        )
        ..lineTo(
          center.dx - normal.dx * baseHalfWidth,
          center.dy - normal.dy * baseHalfWidth,
        )
        ..close();

      canvas.drawPath(
        needlePath,
        Paint()
          ..color = AppColors.accent
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawPath(needlePath, Paint()..color = AppColors.accent);
    }

    // 中心轴
    canvas.drawCircle(center, 11, Paint()..color = AppColors.bgBottom);
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..color = AppColors.accent.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(center, 4.2, Paint()..color = AppColors.textPrimary);
  }

  Offset _pointOnCircle(Offset center, double radius, double angle) {
    return Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    TextStyle style,
  ) {
    final textPainter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final offset = Offset(
      center.dx - textPainter.width / 2,
      center.dy - textPainter.height / 2,
    );
    textPainter.paint(canvas, offset);
    textPainter.dispose();
  }

  @override
  bool shouldRepaint(covariant _SpeedGaugePainter oldDelegate) {
    return oldDelegate.speedKmh != speedKmh ||
        oldDelegate.maxSpeedKmh != maxSpeedKmh ||
        oldDelegate.fontFamily != fontFamily ||
        oldDelegate.hasReading != hasReading;
  }
}
