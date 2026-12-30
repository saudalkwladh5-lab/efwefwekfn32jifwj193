import 'package:material_ui/material_ui.dart';
import 'damage.dart';

// four short slanted lines cutting the aiming circle when a hit lands
class HitMark extends StatefulWidget {
  const HitMark({super.key});
  @override
  State<HitMark> createState() => _HitMarkState();
}

class _HitMarkState extends State<HitMark> with SingleTickerProviderStateMixin {
  late final life =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  void show() => life.forward(from: 0);

  @override
  void initState() {
    super.initState();
    hitMark.addListener(show);
  }

  @override
  void dispose() {
    hitMark.removeListener(show);
    life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Strokes(life));
}

class _Strokes extends CustomPainter {
  _Strokes(this.life) : super(repaint: life);
  final Animation<double> life;

  @override
  void paint(Canvas canvas, Size size) {
    final t = life.value;
    if (t == 0 || t == 1) return;
    final c = size.center(Offset.zero);
    final fade = t < .6 ? 1.0 : (1 - t) / .4;
    final shadow = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: .5 * fade);
    final line = Paint()
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: fade);
    for (final way in const [Offset(-1, -1), Offset(1, -1), Offset(-1, 1), Offset(1, 1)]) {
      final from = c + way * 4.5, to = c + way * 13.0;
      canvas.drawLine(from, to, shadow);
      canvas.drawLine(from, to, line);
    }
  }

  @override
  bool shouldRepaint(_Strokes old) => false;
}
