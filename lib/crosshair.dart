import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';

// true while the eye is on the scope
final scoped = ValueNotifier<bool>(false);

class Crosshair extends CustomPainter {
  const Crosshair();
  static const radius = 9.0, thickness = 2.0;

  // repaints when the scope is raised or lowered
  @override
  void addListener(VoidCallback listener) => scoped.addListener(listener);
  @override
  void removeListener(VoidCallback listener) => scoped.removeListener(listener);

  @override
  void paint(Canvas canvas, Size size) {
    if (scoped.value) return;
    canvas.drawCircle(
        size.center(Offset.zero),
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness
          ..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(Crosshair old) => false;
}
