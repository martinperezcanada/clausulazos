import 'package:flutter/material.dart';

/// Colours for a manager who left the league: a lighter grey than the regular cards, so his row and
/// card stand out as "no longer playing" against the dark UI.
class DepartedStyle {
  DepartedStyle._();

  static const Color background = Color(0xFF2E3744);
  static const Color border = Color(0xFF4A5566);
  static const Color text = Color(0xFFC7CED8);
  static const Color mutedText = Color(0xFF9AA5B4);
  static const Color skull = Color(0xFFE6EBF1);
}

/// Skull and crossbones that marks a manager who left the league (Managers, "Tabla general" and the
/// debt chart). Painted as a flat, single-colour vector so it matches the rest of the UI on every
/// platform, instead of an emoji whose look depends on the device.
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
          painter: _SkullPainter(color ?? DepartedStyle.skull),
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
    final bone = Paint()
      ..color = color
      ..isAntiAlias = true
      ..strokeWidth = w * 0.10
      ..strokeCap = StrokeCap.round;
    final clear = Paint()
      ..blendMode = BlendMode.clear
      ..isAntiAlias = true;

    canvas.saveLayer(Offset.zero & size, Paint());

    // Crossbones behind the skull, with a knob at each end.
    final ends = [
      [Offset(w * 0.14, h * 0.20), Offset(w * 0.86, h * 0.92)],
      [Offset(w * 0.86, h * 0.20), Offset(w * 0.14, h * 0.92)],
    ];
    for (final e in ends) {
      canvas.drawLine(e[0], e[1], bone);
      final dir = (e[1] - e[0]) / (e[1] - e[0]).distance;
      final perp = Offset(-dir.dy, dir.dx) * (w * 0.05);
      for (final end in e) {
        canvas.drawCircle(end + perp, w * 0.065, fill);
        canvas.drawCircle(end - perp, w * 0.065, fill);
      }
    }

    // Gap between bones and skull, so the skull reads clearly on top.
    canvas.drawOval(Rect.fromLTWH(w * 0.17, h * 0.02, w * 0.66, h * 0.58), clear);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.29, h * 0.44, w * 0.42, h * 0.38),
        Radius.circular(w * 0.08),
      ),
      clear,
    );

    // Cranium and jaw.
    canvas.drawOval(Rect.fromLTWH(w * 0.21, h * 0.05, w * 0.58, h * 0.52), fill);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.46, w * 0.34, h * 0.32),
        Radius.circular(w * 0.06),
      ),
      fill,
    );

    // Eye sockets.
    canvas.drawOval(Rect.fromLTWH(w * 0.30, h * 0.24, w * 0.15, h * 0.15), clear);
    canvas.drawOval(Rect.fromLTWH(w * 0.55, h * 0.24, w * 0.15, h * 0.15), clear);

    // Nose.
    final nose = Path()
      ..moveTo(w * 0.50, h * 0.42)
      ..lineTo(w * 0.455, h * 0.51)
      ..lineTo(w * 0.545, h * 0.51)
      ..close();
    canvas.drawPath(nose, clear);

    // Gaps between the teeth.
    final gap = w * 0.04;
    for (final x in [0.43, 0.50, 0.57]) {
      canvas.drawRect(
        Rect.fromLTWH(w * x - gap / 2, h * 0.63, gap, h * 0.15),
        clear,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkullPainter oldDelegate) => oldDelegate.color != color;
}
