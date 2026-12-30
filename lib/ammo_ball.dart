import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';

/// The ammunition ball: its light breathes, rays turn round it and sparks rise.
/// The ball itself never moves up or down.
class AmmoBall extends StatefulWidget {
  const AmmoBall({super.key});
  @override
  State<AmmoBall> createState() => _AmmoBallState();
}

class _AmmoBallState extends State<AmmoBall> with SingleTickerProviderStateMixin {
  late final life = AnimationController(vsync: this, duration: const Duration(seconds: 2))
    ..repeat();

  @override
  void dispose() {
    life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(
          painter: _Shine(life, false),
          foregroundPainter: _Shine(life, true),
          child: Image.asset('assets/ui/ammo_box.png')));
}

class _Shine extends CustomPainter {
  _Shine(this.life, this.front) : super(repaint: life);
  final Animation<double> life;
  final bool front;

  @override
  void paint(Canvas canvas, Size size) {
    final t = life.value, low = settings.quality == 'منخفضة';
    final c = size.center(Offset.zero), r = size.width / 2;
    final beat = .5 + .5 * sin(2 * pi * t);
    if (!front) {
      final far = r * (1.35 + .25 * beat);
      canvas.drawCircle(
          c,
          far,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFF29C5FF).withValues(alpha: .5 + .4 * beat),
              const Color(0x0029C5FF)
            ], stops: const [.55, 1]).createShader(Rect.fromCircle(center: c, radius: far)));
      return;
    }
    if (low) return;
    final ring = Rect.fromCircle(center: c, radius: r * 1.06);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * .05
      ..color = Colors.white.withValues(alpha: .85);
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(ring, 2 * pi * (t + i / 3), .7, false, line);
    }
    for (var i = 0; i < 8; i++) {
      final up = (t + i * .137) % 1;
      canvas.drawCircle(
          Offset(c.dx + r * 1.1 * sin(i * 2.4), c.dy + r - 2.2 * r * up),
          r * .035,
          Paint()..color = const Color(0xFF9BE8FF).withValues(alpha: 1 - up));
    }
  }

  @override
  bool shouldRepaint(_Shine old) => false;
}
