import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Brass, used for the dial and the main button.
const Color brass = Color(0xFFE5B548);

/// Dark green, used for text on brass and as the dark background.
const Color spruce = Color(0xFF0F3B3A);

/// A safe's dial. It turns whenever [turns] changes.
class VaultDial extends StatelessWidget {
  /// Creates a dial.
  const VaultDial({super.key, required this.turns, required this.size});

  /// How far the dial has turned. 1 is one full turn.
  final double turns;

  /// The width and height.
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedRotation(
      turns: turns,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 1100),
      curve: Curves.easeInOutBack,
      child: CustomPaint(size: Size.square(size), painter: const _Dial()),
    ),
  );
}

class _Dial extends CustomPainter {
  const _Dial();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final fill = Paint()..color = brass;
    final dark = Paint()..color = spruce;
    canvas
      ..translate(r, r)
      ..drawCircle(Offset.zero, r, fill)
      ..drawCircle(Offset.zero, r * 0.97, dark)
      ..drawCircle(Offset.zero, r * 0.94, fill);

    for (var i = 0; i < 100; i++) {
      final long = i % 10 == 0;
      final length = long ? 0.13 : (i % 5 == 0 ? 0.09 : 0.055);
      final angle = i / 100 * 2 * math.pi;
      final direction = Offset(math.sin(angle), -math.cos(angle));
      canvas.drawLine(
        direction * r * 0.9,
        direction * r * (0.9 - length),
        Paint()
          ..color = spruce
          ..strokeWidth = r * (long ? 0.018 : 0.009)
          ..strokeCap = StrokeCap.round,
      );
      if (long) {
        final text = TextPainter(
          text: TextSpan(
            text: '$i',
            style: TextStyle(
              fontFamily: 'Bricolage',
              color: spruce,
              fontSize: r * 0.11,
              fontVariations: const [FontVariation('wght', 700)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas
          ..save()
          ..rotate(angle);
        text.paint(canvas, Offset(-text.width / 2, -r * 0.75));
        canvas.restore();
        text.dispose();
      }
    }

    // The knob, with grip notches around its edge.
    final knob = Path();
    for (var i = 0; i <= 240; i++) {
      final angle = i / 240 * 2 * math.pi;
      final edge = r * (0.5 + 0.018 * math.cos(angle * 20));
      final point = Offset(math.cos(angle) * edge, math.sin(angle) * edge);
      i == 0
          ? knob.moveTo(point.dx, point.dy)
          : knob.lineTo(point.dx, point.dy);
    }
    canvas
      ..drawPath(knob..close(), dark)
      ..drawCircle(Offset.zero, r * 0.4, fill)
      ..drawCircle(Offset.zero, r * 0.375, dark);

    // The handle points at the number that is set.
    final handle = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: r * 0.16, height: r * 0.62),
      Radius.circular(r * 0.08),
    );
    canvas
      ..drawRRect(handle, fill)
      ..drawCircle(Offset(0, -r * 0.22), r * 0.035, dark);
  }

  @override
  bool shouldRepaint(_Dial oldDelegate) => false;
}
