import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'app.dart' show Menu, neon;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, colorSchemeSeed: neon),
      home: const Stack(fit: StackFit.expand, children: [
        Menu(),
        IgnorePointer(child: Effects()),
      ])));
}

class Effects extends StatefulWidget {
  const Effects({super.key});
  @override
  State<Effects> createState() => _EffectsState();
}

class _EffectsState extends State<Effects>
    with SingleTickerProviderStateMixin {
  late final AnimationController time =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..repeat();

  @override
  void dispose() {
    time.dispose();
    super.dispose();
  }

  // same layout as the PHANTOM word in the logo
  Widget shine() => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 660,
              height: 130,
              child: FittedBox(
                child: AnimatedBuilder(
                  animation: time,
                  child: const Text('PHANTOM',
                      style: TextStyle(
                          fontSize: 130,
                          height: 1,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          letterSpacing: 2,
                          color: Colors.white)),
                  builder: (_, child) {
                    // sweep takes 1 second, then waits 3 seconds
                    final x = -1.6 + 3.2 * min(1.0, time.value * 4);
                    return ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (r) => LinearGradient(
                        begin: Alignment(x - 0.25, -0.4),
                        end: Alignment(x + 0.25, 0.4),
                        colors: const [
                          Color(0x00FFFFFF),
                          Color(0xFFFFF4FF),
                          Color(0x00FFFFFF),
                        ],
                      ).createShader(r),
                      child: child,
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 130),
          ]);

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: FittedBox(
          child: SizedBox(
            width: 1672,
            height: 941,
            child: Stack(children: [
              Positioned(
                  left: 466,
                  top: 130,
                  width: 740,
                  height: 340,
                  child: shine()),
              Positioned(
                  left: 38,
                  top: 462,
                  width: 486,
                  height: 132,
                  child: CustomPaint(painter: PulseGlow(time))),
            ]),
          ),
        ),
      );
}

class PulseGlow extends CustomPainter {
  PulseGlow(this.time) : super(repaint: time);
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size s) {
    final wave = (1 - cos(time.value * 2 * pi)) / 2;
    const c = 16.0;
    final path = Path()
      ..addPolygon([
        const Offset(c, 0),
        Offset(s.width - c, 0),
        Offset(s.width, c),
        Offset(s.width, s.height - c),
        Offset(s.width - c, s.height),
        Offset(c, s.height),
        Offset(0, s.height - c),
        const Offset(0, c),
      ], true);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8 + 10 * wave
          ..color = neon.withValues(alpha: 0.25 + 0.6 * wave)
          ..maskFilter =
              MaskFilter.blur(BlurStyle.outer, 6 + 10 * wave));
  }

  @override
  bool shouldRepaint(PulseGlow old) => false;
}
