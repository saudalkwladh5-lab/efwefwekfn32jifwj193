import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'crosshair.dart';

// metres around a drone's centre that still count as pointing at it
const aimRadius = 0.35;

// The drone nearest to the middle of the screen, or null. The current target
// gets a wider circle, so its name does not flicker at the edge.
String? pickTarget(Vector3 eye, Vector3 forward, Map<String, Vector3> drones,
    String? current) {
  final ahead = forward.normalized();
  String? best;
  var bestOff = 1.0;
  drones.forEach((name, position) {
    final to = position - eye;
    final distance = to.length;
    if (distance == 0) return;
    final off = acos((to.dot(ahead) / distance).clamp(-1.0, 1.0));
    var limit = max(atan(aimRadius / distance), 0.07);
    if (name == current) limit *= 1.3;
    // 0 is dead centre, 1 is the edge of the circle
    if (off / limit < bestOff) {
      bestOff = off / limit;
      best = name;
    }
  });
  return best;
}

class AimOverlay extends StatelessWidget {
  const AimOverlay(this.target, {super.key});
  final ValueNotifier<String?> target;

  @override
  Widget build(BuildContext context) => IgnorePointer(
          child: Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: Crosshair())),
        Align(
          alignment: const Alignment(0, 0.18),
          // rebuilt only when the target changes
          child: ValueListenableBuilder<String?>(
            valueListenable: target,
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
