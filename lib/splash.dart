import 'dart:math' as math;
import 'package:flutter/material.dart';

const _art = AssetImage('assets/ui/splash.jpg');
const _size = Size(1672, 941);
const _shield = <Offset>[
  Offset(836, 73),
  Offset(956, 145),
  Offset(1083, 130),
  Offset(1062, 240),
  Offset(1176, 268),
  Offset(1128, 535),
  Offset(836, 757),
  Offset(544, 535),
  Offset(497, 268),
  Offset(610, 240),
  Offset(590, 130),
  Offset(716, 145),
];

const _crystals = <Rect>[
  Rect.fromLTRB(263, 15, 304, 54),
  Rect.fromLTRB(313, 60, 440, 172),
  Rect.fromLTRB(315, 232, 370, 281),
  Rect.fromLTRB(1317, 246, 1380, 303),
  Rect.fromLTRB(1410, 312, 1515, 399),
];

/// Shows the splash over the app while it starts, then fades out.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.child});
  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);
  late final AnimationController _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))
        ..repeat();
  late final AnimationController _shine = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650));
  bool _started = false;
  bool _fading = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.deferFirstFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Future.wait([
      precacheImage(_art, context),
      for (var i = 0; i < _crystals.length; i++)
        precacheImage(AssetImage('assets/ui/crystal_$i.png'), context),
    ]).whenComplete(() {
      WidgetsBinding.instance.allowFirstFrame();
      Future.delayed(const Duration(milliseconds: 2800), () async {
        if (!mounted) return;
        await _shine.forward();
        if (mounted) setState(() => _fading = true);
      });
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _drift.dispose();
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (!_done)
            AnimatedOpacity(
              opacity: _fading ? 0 : 1,
              duration: const Duration(milliseconds: 500),
              onEnd: () {
                _pulse.stop();
                _drift.stop();
                setState(() => _done = true);
              },
              child: _splash(),
            ),
        ],
      ),
    );
  }

  // slow float; every crystal starts where it sits in the still picture
  Widget _crystal(int i, double s) {
    final r = _crystals[i];
    return Positioned(
      left: r.left * s,
      top: r.top * s,
      width: r.width * s,
      height: r.height * s,
      child: AnimatedBuilder(
        animation: _drift,
        child: Image.asset('assets/ui/crystal_$i.png', fit: BoxFit.fill),
        builder: (context, child) {
          final wave = math.sin(_drift.value * math.pi * 2);
          final dir = i.isEven ? 1.0 : -1.0;
          return Transform.translate(
            offset: Offset(4 * wave * s, 12 * dir * wave * s),
            child: Transform.rotate(angle: 0.06 * dir * wave, child: child),
          );
        },
      ),
    );
  }

  Widget _splash() {
    return ColoredBox(
      color: const Color(0xFF05030F),
      child: LayoutBuilder(builder: (context, box) {
        final sx = box.maxWidth / _size.width;
        final sy = box.maxHeight / _size.height;
        final wide = box.maxWidth > box.maxHeight;
        final s = wide ? math.max(sx, sy) : math.min(sx, sy);
        return ClipRect(
          child: OverflowBox(
            minWidth: _size.width * s,
            maxWidth: _size.width * s,
            minHeight: _size.height * s,
            maxHeight: _size.height * s,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Image(image: _art, fit: BoxFit.fill),
                for (var i = 0; i < _crystals.length; i++) _crystal(i, s),
                RepaintBoundary(
                  child: CustomPaint(painter: _Glow(_pulse)),
                ),
                RepaintBoundary(
                  child: CustomPaint(painter: _Effects(_pulse, _shine)),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

class _Effects extends CustomPainter {
  _Effects(this.pulse, this.shine)
      : super(repaint: Listenable.merge([pulse, shine]));
  final Animation<double> pulse, shine;

  static const _purple = Color(0xFFC45CFF);
  static const _blue = Color(0xFF45AEFF);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / _size.width;
    final t = Curves.easeInOut.transform(pulse.value);

    // floor reflection, pulsing with the glow
    for (final (x, color) in [(400.0, _purple), (836.0, _blue), (1270.0, _blue)]) {
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(x, 885) * k,
            width: (x == 836 ? 110 : 430) * k,
            height: 80 * k),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = color.withOpacity(0.05 + 0.25 * t)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 28 * k),
      );
    }

    // one quick shine across the logo before the splash leaves
    if (shine.value > 0 && shine.value < 1) {
      final path = Path()..addPolygon([for (final p in _shield) p * k], true);
      final x = (380 + 920 * shine.value) * k;
      canvas.save();
      canvas.clipPath(path);
      canvas.drawRect(
        path.getBounds(),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(colors: [
            Colors.white.withOpacity(0),
            Colors.white.withOpacity(0.65),
            Colors.white.withOpacity(0),
          ]).createShader(Rect.fromLTWH(x - 90 * k, 0, 180 * k, 120 * k),
              textDirection: TextDirection.ltr),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Effects old) => false;
}

class _Glow extends CustomPainter {
  _Glow(this.pulse) : super(repaint: pulse);
  final Animation<double> pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / _size.width;
    final t = Curves.easeInOut.transform(pulse.value);
    final path = Path()
      ..addPolygon([for (final p in _shield) p * k], true);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (18 + 22 * t) * k
      ..shader = LinearGradient(colors: [
        const Color(0xFFB026FF).withOpacity(0.45 + 0.55 * t),
        const Color(0xFF1E90FF).withOpacity(0.45 + 0.55 * t),
      ], stops: const [0.3, 0.7]).createShader(path.getBounds())
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, (16 + 20 * t) * k);
    // draw only outside the shield, so the logo stays sharp
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(path, Offset.zero));
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Glow old) => false;
}
