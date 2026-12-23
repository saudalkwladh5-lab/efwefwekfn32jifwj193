import 'dart:math';
import 'package:material_ui/material_ui.dart';

// moving art and glowing frames over the menu picture (pixels of menu.jpg)
class MenuLive extends StatefulWidget {
  const MenuLive({super.key});
  @override
  State<MenuLive> createState() => _MenuLiveState();
}

class _MenuLiveState extends State<MenuLive> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // whole numbers of turns per loop, so the loop has no jump
  double _wave(int turns, [double shift = 0]) => sin(_c.value * 2 * pi * turns + shift);

  Widget _art(String name, double l, double t, double w, double h,
          {Offset move = Offset.zero, double turn = 0, double size = 1}) =>
      Positioned(
          left: l,
          top: t,
          width: w,
          height: h,
          child: Transform.translate(
              offset: move,
              child: Transform.rotate(
                  angle: turn,
                  child: Transform.scale(
                      scale: size,
                      child: Image.asset('assets/menu/$name.png', fit: BoxFit.fill)))));

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(
          child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final a = 7 * _wave(5), b = 7 * _wave(5, pi);
                return Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: _Glow(_c.value))),
                  _art('drone', 88, 287, 422, 161,
                      move: Offset(9 * _wave(3), 12 * _wave(5, 1)), turn: .035 * _wave(4)),
                  _art('gun_a', 707, 284, 275, 230, move: Offset(a, a * .7)),
                  _art('gun_b', 682, 281, 295, 233, move: Offset(-b, b * .7)),
                  _art('fox_blue', 1256, 309, 170, 175,
                      move: Offset(0, 7 * _wave(4)), size: 1.03 + .025 * _wave(6)),
                  _art('fox_purple', 1407, 318, 157, 176,
                      move: Offset(0, 7 * _wave(4, pi)), size: 1.03 + .025 * _wave(6, pi)),
                ]);
              })));
}

// soft light made of a few see-through strokes: no blur, so weak phones stay smooth
class _Glow extends CustomPainter {
  _Glow(this.t);
  final double t;

  static const _shapes = <(List<double>, Color, double)>[
    ([130, 243, 550, 242, 465, 692, 12, 690], Color(0xFFFFB62E), 0),
    ([616, 261, 1101, 261, 1057, 730, 520, 728], Color(0xFFB45CFF), 2.1),
    ([1213, 262, 1621, 263, 1572, 702, 1136, 703], Color(0xFF2DFFE0), 4.2),
    ([562, 646, 791, 646, 778, 708, 549, 708], Color(0xFF7FC0FF), 1),
    ([815, 646, 1046, 646, 1033, 710, 803, 710], Color(0xFF1E9BFF), 3.1),
    ([3, 773, 496, 773, 532, 835, 496, 896, 3, 896], Color(0xFFFFD45A), 5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (p, color, shift) in _shapes) {
      final path = Path()..moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      path.close();
      final beat = .5 + .5 * sin(t * 2 * pi * 6 + shift);
      for (final (width, alpha) in const [(22.0, .10), (13.0, .18), (7.0, .32), (3.0, .9)]) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = width
              ..color = color.withValues(alpha: alpha * (.35 + .65 * beat)));
      }
      // a bright spark that runs around the frame
      final m = path.computeMetrics().first;
      final start = (t * 3 + shift / 6) % 1 * m.length;
      canvas.drawPath(
          m.extractPath(start, start + 90),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 5
            ..color = Colors.white.withValues(alpha: .85));
    }
  }

  @override
  bool shouldRepaint(_Glow old) => old.t != t;
}