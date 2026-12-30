import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';

/// Breathing light, a spark running round each card and rising dots, over a picture.
/// On low quality only the breathing edge is drawn.
class Glow extends StatefulWidget {
  const Glow(this.cards, {super.key});
  final List<Rect> cards;
  @override
  State<Glow> createState() => _GlowState();
}

class _GlowState extends State<Glow> with SingleTickerProviderStateMixin {
  late final life = AnimationController(vsync: this, duration: const Duration(seconds: 3))
    ..repeat();

  @override
  void dispose() {
    life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(painter: _Light(widget.cards, life))));
}

class _Light extends CustomPainter {
  _Light(this.cards, this.life) : super(repaint: life);
  final List<Rect> cards;
  final Animation<double> life;

  @override
  void paint(Canvas canvas, Size size) {
    final t = life.value, low = settings.quality == 'منخفضة';
    for (var c = 0; c < cards.length; c++) {
      final color = c.isEven ? const Color(0xFFB14CFF) : const Color(0xFF29C5FF);
      final breath = .5 + .5 * sin(2 * pi * (t + c * .33));
      final edge = Path()..addRRect(RRect.fromRectAndRadius(cards[c], const Radius.circular(26)));
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 + 5 * breath
        ..color = color.withValues(alpha: .25 + .5 * breath);
      if (!low) line.maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas.drawPath(edge, line);
      if (low) continue;
      // a bright piece running round the edge
      for (final path in edge.computeMetrics()) {
        final from = path.length * ((t + c * .5) % 1);
        canvas.drawPath(
            path.extractPath(from, min(from + path.length * .12, path.length)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5
              ..strokeCap = StrokeCap.round
              ..color = Colors.white);
      }
      for (var i = 0; i < 8; i++) {
        final up = (t + i / 8 + c * .2) % 1;
        final x = cards[c].left + cards[c].width * ((i * .381 + .07) % 1);
        canvas.drawCircle(Offset(x, cards[c].bottom - cards[c].height * up), 2.5 + i % 3,
            Paint()..color = color.withValues(alpha: (1 - up) * .9));
      }
    }
  }

  @override
  bool shouldRepaint(_Light old) => old.cards != cards;
}
