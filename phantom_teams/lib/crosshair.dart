import 'package:material_ui/material_ui.dart';

class Crosshair extends CustomPainter {
  const Crosshair();
  static const radius = 9.0, thickness = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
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
