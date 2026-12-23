import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'lobby.dart';
import 'profile.dart';

// the menu picture with moving art and glowing frames (pixels of menu.jpg)
class MenuLive extends StatefulWidget {
  const MenuLive({super.key});
  @override
  State<MenuLive> createState() => _MenuLiveState();
}

class _MenuLiveState extends State<MenuLive> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  // outline of the card or button under the finger
  List<double>? _down;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touch);
    profile.load().then((_) {
      if (mounted && profile.name.isEmpty) askName(context);
    });
  }

  void _touch(PointerEvent e) {
    List<double>? hit = _down;
    if (e is PointerDownEvent && (ModalRoute.of(context)?.isCurrent ?? false)) {
      final box = context.findRenderObject() as RenderBox;
      final at = box.globalToLocal(e.position);
      hit = null;
      // buttons come after their card, so the last match wins
      for (final (p, _, _) in _Glow._shapes) {
        if (_outline(p).contains(at)) hit = p;
      }
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      hit = null;
    }
    if (hit != _down) setState(() => _down = hit);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touch);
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

  Widget _scene() => Stack(children: [
        Positioned.fill(child: Image.asset('assets/menu.jpg', fit: BoxFit.fill)),
        Positioned.fill(
            child: RepaintBoundary(
                child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) {
                      final a = 7 * _wave(5), b = 7 * _wave(5, pi);
                      // the gift hops twice every three seconds
                      final g = (_c.value * 4) % 1;
                      final hop = g < .35 ? sin(g / .35 * 2 * pi).abs() : 0.0;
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
                        _art('gift', 44, 764, 136, 128,
                            move: Offset(0, -20 * hop), turn: .07 * hop * _wave(36), size: 1 + .06 * hop),
                        Positioned.fill(child: CustomPaint(painter: _Sparks(_c.value, a, b, 7 * _wave(4), hop))),
                      ]);
                    }))),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = _down;
    final center = p == null ? Offset.zero : _outline(p).getBounds().center;
    return IgnorePointer(
        child: Stack(children: [
      Positioned.fill(child: _scene()),
      if (p != null)
        Positioned.fill(
            child: TweenAnimationBuilder<double>(
                key: ValueKey(p),
                tween: Tween(begin: 1, end: 1.045),
                duration: const Duration(milliseconds: 120),
                builder: (_, size, child) => Transform.scale(scale: size, origin: center - const Offset(836, 470.5), child: child),
                child: ClipPath(clipper: _Zoom(p), child: _scene()))),
    ]));
  }
}

Path _outline(List<double> p) {
  final path = Path()..moveTo(p[0], p[1]);
  for (var i = 2; i < p.length; i += 2) {
    path.lineTo(p[i], p[i + 1]);
  }
  return path..close();
}

class _Zoom extends CustomClipper<Path> {
  _Zoom(this.p);
  final List<double> p;

  @override
  Path getClip(Size size) => _outline(p);

  @override
  bool shouldReclip(_Zoom old) => old.p != p;
}

// muzzle fire, eye glints and gift stars
class _Sparks extends CustomPainter {
  _Sparks(this.t, this.a, this.b, this.fox, this.hop);
  final double t, a, b, fox, hop;

  void _star(Canvas c, Offset at, double r, Color color) {
    if (r <= 1) return;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final d = i.isEven ? r : r * .22, w = i * pi / 4;
      final q = at + Offset(cos(w) * d, sin(w) * d);
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    c.drawCircle(at, r * .55, Paint()..color = color.withValues(alpha: .35));
    c.drawPath(path..close(), Paint()..color = color);
    c.drawCircle(at, r * .2, Paint()..color = Colors.white);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // two short shots, one gun after the other, every two seconds
    double flash(double shift) {
      final q = (t * 6 + shift) % 1;
      return q < .09 ? sin(q / .09 * pi) : 0;
    }

    _star(canvas, Offset(716 + a, 298 + a * .7), 46 * flash(0), const Color(0xFFFFB62E));
    _star(canvas, Offset(964 - b, 292 + b * .7), 46 * flash(.12), const Color(0xFFFFB62E));
    // eyes shine every four seconds
    final e = (t * 3) % 1;
    final shine = e < .12 ? sin(e / .12 * pi) : 0.0;
    for (final eye in const [Offset(1315, 398), Offset(1361, 398)]) {
      _star(canvas, eye + Offset(0, fox), 24 * shine, const Color(0xFF9FF3FF));
    }
    for (final eye in const [Offset(1460, 410), Offset(1505, 410)]) {
      _star(canvas, eye - Offset(0, fox), 24 * shine, const Color(0xFFE3B8FF));
    }
    _star(canvas, const Offset(58, 784), 20 * hop, const Color(0xFFFFE27A));
    _star(canvas, const Offset(176, 772), 15 * hop, const Color(0xFFFFE27A));
    _star(canvas, const Offset(186, 862), 11 * hop, const Color(0xFFFFE27A));
  }

  @override
  bool shouldRepaint(_Sparks old) => old.t != t;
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
      final path = _outline(p);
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
