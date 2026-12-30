import 'splash.dart';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'crosshair.dart';
import 'health_bar.dart';

const purple = Color(0xFF399B79);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(SplashGate(child: const MaterialApp(debugShowCheckedModeBanner: false, home: Game())));
}

class Game extends StatefulWidget {
  const Game({super.key});
  @override
  State<Game> createState() => _GameState();
}

class _GameState extends State<Game>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const magazine = 12, maxHealth = 500;
  CameraController? camera;
  String? error;
  int ammo = magazine, health = maxHealth, nextId = 0;
  bool starting = false, reloading = false, torch = false;
  final pops = <(int, int, bool)>[];
  late final AnimationController hit = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    startCamera();
  }

  Future<void> startCamera() async {
    if (starting || camera != null) return;
    starting = true;
    try {
      final all = await availableCameras();
      final back = all.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => all.first);
      final c = CameraController(back, ResolutionPreset.medium,
          enableAudio: false);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        camera = c;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      starting = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && camera != null) {
      final old = camera!;
      setState(() {
        camera = null;
        torch = false;
      });
      old.dispose();
    } else if (state == AppLifecycleState.resumed) {
      startCamera();
    }
  }

  void fire() {
    if (health == 0 || reloading || ammo == 0) return;
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.click);
    setState(() => ammo--);
  }

  void takeHit(int damage, {bool head = false}) {
    if (health == 0) return;
    if (head) damage *= 2;
    HapticFeedback.vibrate();
    setState(() {
      health = max(0, health - damage);
      pops.add((nextId++, damage, head));
    });
    hit.reverse(from: min(1.0, hit.value + 0.35 + damage / 100));
  }

  void heal() {
    if (health == 0) return;
    setState(() => health = min(maxHealth, health + 50));
  }

  void restart() {
    hit.value = 0;
    setState(() {
      health = maxHealth;
      ammo = magazine;
      pops.clear();
    });
  }

  Future<void> reload() async {
    if (reloading || ammo == magazine) return;
    setState(() => reloading = true);
    await Future.delayed(const Duration(milliseconds: 1500));
    if (mounted) {
      setState(() {
        ammo = magazine;
        reloading = false;
      });
    }
  }

  Future<void> toggleTorch() async {
    try {
      await camera?.setFlashMode(torch ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => torch = !torch);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    hit.dispose();
    camera?.dispose();
    super.dispose();
  }

  Widget button(String text, VoidCallback onTap, double size) => GestureDetector(
        onTapDown: (_) => onTap(),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xCCFFFFFF),
            border: Border.all(color: purple, width: 3),
          ),
          child: Text(text,
              textDirection: TextDirection.rtl,
              style: const TextStyle(color: Color(0xFF245C49), fontSize: 18)),
        ),
      );

  Widget damageNumber((int, int, bool) pop) => IgnorePointer(
        key: ValueKey(pop.$1),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          onEnd: () =>
              setState(() => pops.removeWhere((p) => p.$1 == pop.$1)),
          builder: (_, t, __) => Align(
            alignment: Alignment(0.15 + (pop.$1 % 3) * 0.05, -0.1 - t * 0.2),
            child: Opacity(
              opacity: 1 - t * t,
              child: Text('-${pop.$2}',
                  style: TextStyle(
                      color: pop.$3 ? Colors.yellow : Color(0xFF245C49),
                      fontSize: pop.$3 ? 30 : 24,
                      fontWeight: FontWeight.w900,
                      shadows: const [
                        Shadow(color: Color(0xFFFFFFFF), blurRadius: 4, offset: Offset(1, 2))
                      ])),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = camera;
    return Scaffold(
      backgroundColor: Color(0xFFE9F8F1),
      body: Stack(fit: StackFit.expand, children: [
        if (c != null)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: c.value.previewSize!.width,
              height: c.value.previewSize!.height,
              child: CameraPreview(c),
            ),
          )
        else
          Center(
              child: Text(error ?? '...',
                  style: const TextStyle(color: Color(0xFF245C49)))),
        IgnorePointer(
          child: AnimatedBuilder(
            animation: hit,
            builder: (_, __) =>
                CustomPaint(painter: DamageVignette(hit.value)),
          ),
        ),
        const IgnorePointer(child: CustomPaint(painter: Crosshair())),
        for (final pop in pops) damageNumber(pop),
        Positioned(
            key: const ValueKey('hp'),
            top: 8,
            left: 0,
            right: 0,
            child: Center(child: HpBar(health, maxHp: maxHealth))),
        Positioned(
          top: 20,
          right: 30,
          child: Text(
              reloading
                  ? '\u062A\u0644\u0642\u064A\u0645...'
                  : '$ammo / $magazine',
              textDirection:
                  reloading ? TextDirection.rtl : TextDirection.ltr,
              style: const TextStyle(color: Color(0xFF245C49), fontSize: 28)),
        ),
        Positioned(
            right: 30,
            bottom: 30,
            child: button('\u0625\u0637\u0644\u0627\u0642', fire, 110)),
        Positioned(
            left: 30,
            bottom: 30,
            child: button('\u062A\u0644\u0642\u064A\u0645', reload, 80)),
        Positioned(
            left: 30,
            top: 20,
            child: button('\u0636\u0648\u0621', toggleTorch, 64)),
        
        if (health == 0)
          Container(
            color: Color(0xCCFFFFFF),
            alignment: Alignment.center,
            child: button('\u0625\u0639\u0627\u062F\u0629', restart, 130),
          ),
      ]),
    );
  }
}

class DamageVignette extends CustomPainter {
  DamageVignette(this.power);
  final double power;

  @override
  void paint(Canvas canvas, Size size) {
    if (power == 0) return;
    const area = Rect.fromLTRB(-1, -1, 1, 1);
    const red = Color(0xFF8E0000);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 2, size.height / 2);
    canvas.drawRect(
        area,
        Paint()
          ..shader = RadialGradient(colors: [
            red.withValues(alpha: 0),
            red.withValues(alpha: 0),
            red.withValues(alpha: 0.7 * power),
            red.withValues(alpha: 0.95 * power),
          ], stops: const [
            0,
            0.45,
            0.75,
            1
          ]).createShader(
              Rect.fromCircle(center: Offset.zero, radius: 1.414)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(DamageVignette old) => old.power != power;
}


