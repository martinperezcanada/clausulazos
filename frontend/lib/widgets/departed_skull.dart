import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Skull that marks a manager who left the league (Managers, "Tabla general" and the debt chart).
/// Painted as a flat, single-colour vector so it matches the rest of the UI on every platform, instead
/// of an emoji whose look depends on the device.
class DepartedSkull extends StatelessWidget {
  const DepartedSkull({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Abandonó la liga',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _SkullPainter(color ?? AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _SkullPainter extends CustomPainter {
  const _SkullPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    final clear = Paint()
      ..blendMode = BlendMode.clear
      ..isAntiAlias = true;

    canvas.saveLayer(Offset.zero & size, Paint());

    // Cranium and jaw.
    canvas.drawOval(Rect.fromLTWH(w * 0.08, h * 0.02, w * 0.84, h * 0.72), fill);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.27, h * 0.56, w * 0.46, h * 0.40),
        Radius.circular(w * 0.08),
      ),
      fill,
    );

    // Eye sockets.
    canvas.drawOval(Rect.fromLTWH(w * 0.22, h * 0.30, w * 0.21, h * 0.22), clear);
    canvas.drawOval(Rect.fromLTWH(w * 0.57, h * 0.30, w * 0.21, h * 0.22), clear);

    // Nose.
    final nose = Path()
      ..moveTo(w * 0.50, h * 0.55)
      ..lineTo(w * 0.44, h * 0.67)
      ..lineTo(w * 0.56, h * 0.67)
      ..close();
    canvas.drawPath(nose, clear);

    // Gaps between the teeth.
    final gap = w * 0.05;
    for (final x in [0.39, 0.50, 0.61]) {
      canvas.drawRect(
        Rect.fromLTWH(w * x - gap / 2, h * 0.79, gap, h * 0.17),
        clear,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkullPainter oldDelegate) => oldDelegate.color != color;
}
