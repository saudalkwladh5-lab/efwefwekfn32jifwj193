import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'crosshair.dart';
import 'damage.dart';

// half width and half height, in metres, that count as pointing at a drone
const aimSizes = {'alpha': (0.12, 0.06)};
const aimSize = (0.162, 0.09);
// half of what the screen shows, in radians: outside this a drone gets an arrow
const viewX = 0.52, viewY = 0.30;

// how far a drone is to the right of and above the middle of the screen
(double, double) offsetTo(Vector3 to, Vector3 ahead) {
  double turn(double a) => atan2(sin(a), cos(a));
  double lift(Vector3 v) => atan2(v.y, sqrt(v.x * v.x + v.z * v.z));
  return (
    turn(atan2(ahead.x, ahead.z) - atan2(to.x, to.z)),
    lift(to) - lift(ahead)
  );
}

// The drone under the reticle, or null. The current target gets a slightly
// wider area, so its name does not flicker at the edge.
String? pickTarget(Vector3 eye, Vector3 forward, Map<String, Vector3> drones,
    String? current) {
  String? best;
  var bestOff = 1.0;
  drones.forEach((name, position) {
    final to = position - eye;
    final distance = to.length;
    if (distance == 0) return;
    var (x, y) = offsetTo(to, forward);
    x *= cos(atan2(forward.y, sqrt(forward.x * forward.x + forward.z * forward.z)));
    final (w, h) = aimSizes[name] ?? aimSize;
    final grow = name == current ? 1.15 : 1.0;
    final wide = max(atan(w / distance), 0.021) * grow;
    final tall = max(atan(h / distance), 0.015) * grow;
    final off = sqrt(x * x / (wide * wide) + y * y / (tall * tall));
    if (off < bestOff) {
      bestOff = off;
      best = name;
    }
  });
  return best;
}

// One point on the screen edge (-1..1, y down) for each drone out of view
List<Offset> edgeArrows(
    Vector3 eye, Vector3 forward, Iterable<Vector3> drones) {
  final arrows = <Offset>[];
  for (final position in drones) {
    final (x, y) = offsetTo(position - eye, forward);
    final far = max(x.abs() / viewX, y.abs() / viewY);
    if (far <= 1) continue;
    // rounded, so tiny hand shakes do not repaint
    double step(double v) => (v * 50).round() / 50;
    arrows.add(Offset(step(x / viewX / far), step(-y / viewY / far)));
  }
  return arrows;
}

class Aim {
  final target = ValueNotifier<String?>(null);
  final arrows = ValueNotifier<List<Offset>>(const []);

  void update(Vector3 eye, Vector3 forward, Map<String, Vector3> drones) {
    target.value = pickTarget(eye, forward, drones, target.value);
    final next = edgeArrows(eye, forward, drones.values);
    if (!listEquals(next, arrows.value)) arrows.value = next;
  }

  void dispose() {
    target.dispose();
    arrows.dispose();
  }
}

class Arrows extends CustomPainter {
  Arrows(this.arrows) : super(repaint: arrows);
  final ValueListenable<List<Offset>> arrows;

  static final head = Path()
    ..moveTo(26, 0)
    ..lineTo(-20, -28)
    ..lineTo(-8, 0)
    ..lineTo(-20, 28)
    ..close();

  static Paint line(int color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..color = Color(color);

  // see-through strokes give the glow without any blur
  static final glow = line(0x55FF1F1F, 12),
      edge = line(0xAA000000, 2),
      ring = line(0xCCFF1F1F, 3),
      fill = Paint()..color = const Color(0xFFFF1F1F);

  @override
  void paint(Canvas canvas, Size size) {
    for (final a in arrows.value) {
      final x = a.dx * (size.width / 2 - 36);
      final y = a.dy * (size.height / 2 - 36);
      canvas.save();
      canvas.translate(size.width / 2 + x, size.height / 2 + y);
      // point the way to turn the phone
      canvas.rotate(atan2(a.dy * viewY, a.dx * viewX));
      canvas.scale(0.6);
      for (final r in const [72.0, 92.0]) {
        canvas.drawArc(Rect.fromCircle(center: const Offset(40, 0), radius: r),
            pi - 0.55, 1.1, false, ring);
      }
      canvas.drawPath(head, glow);
      canvas.drawPath(head, fill);
      canvas.drawPath(head, edge);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(Arrows old) => old.arrows != arrows;
}

class AimOverlay extends StatelessWidget {
  const AimOverlay(this.aim, {super.key});
  final Aim aim;

  @override
  Widget build(BuildContext context) => IgnorePointer(
          child: Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: Crosshair())),
        RepaintBoundary(child: DamageNumbers(aim.target)),
        RepaintBoundary(child: CustomPaint(painter: Arrows(aim.arrows))),
        Align(
          alignment: const Alignment(0, 0.18),
          // rebuilt only when the target changes
          child: ValueListenableBuilder<String?>(
            valueListenable: aim.target,
            builder: (_, name, __) => Text(name?.toUpperCase() ?? '',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.none,
                    shadows: [Shadow(color: Colors.black, blurRadius: 4)])),
          ),
        ),
      ]));
}
