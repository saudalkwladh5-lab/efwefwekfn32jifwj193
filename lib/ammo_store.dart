import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'ammo_ball.dart';
import 'ammo_math.dart';
import 'damage.dart';
import 'settings.dart';

/// The ammunition store in the room, shown only when the player has no ammo left.
/// A phone without a gyroscope gets the ammunition after six seconds instead.
class AmmoStore extends StatefulWidget {
  const AmmoStore({super.key, required this.landscapeLeft});
  final bool Function() landscapeLeft;
  @override
  State<AmmoStore> createState() => _AmmoStoreState();
}

class _AmmoStoreState extends State<AmmoStore> {
  static const wait = 6; // seconds, without a gyroscope
  Walk walk = Walk();
  StreamSubscription<GyroscopeEvent>? gyro;
  StreamSubscription<AccelerometerEvent>? accel;
  Timer? tick;
  final clock = Stopwatch();
  double gyroAt = 0, accelAt = 0;
  bool turned = false, moved = false;
  void seen() => walk.see(growth.value);

  double get now => clock.elapsedMicroseconds / 1e6;
  // no gyroscope, or no accelerometer: nothing arrived in the first second and a half
  bool get blind => now > 1.5 && !(turned && moved);

  @override
  void initState() {
    super.initState();
    needAmmo.addListener(changed);
    pickedUp.addListener(flash);
    changed();
  }

  int flashes = 0;
  void flash() => setState(() => flashes++);

  // a short blue light over the screen when the ammunition is taken
  Widget light() => IgnorePointer(
      child: TweenAnimationBuilder<double>(
          key: ValueKey(flashes),
          tween: Tween(begin: .55, end: 0),
          duration: const Duration(milliseconds: 500),
          builder: (_, a, __) =>
              ColoredBox(color: const Color(0xFF29C5FF).withValues(alpha: a))));

  void changed() {
    if (needAmmo.value && tick == null) {
      start();
    } else if (!needAmmo.value && tick != null) {
      stop();
    }
    if (mounted) setState(() {});
  }

  void start() {
    walk = Walk()..place(Random());
    turned = moved = false;
    gyroAt = accelAt = 0;
    growth.addListener(seen);
    clock
      ..reset()
      ..start();
    gyro = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
      final dt = min(now - gyroAt, .1);
      gyroAt = now;
      turned = true;
      walk.turn((e.x, e.y, e.z), dt);
    }, onError: (Object _) {}, cancelOnError: true);
    accel = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
      final dt = min(now - accelAt, .1);
      accelAt = now;
      moved = true;
      walk.push((e.x, e.y, e.z), dt);
    }, onError: (Object _) {}, cancelOnError: true);
    var asked = -1.0;
    tick = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (!mounted) return;
      final ready = blind ? now >= wait : turned && moved && walk.arrived;
      // asked again while the weapon is still busy
      if (ready && now - asked > .5) {
        asked = now;
        resupply.value++;
      }
      if (mounted) setState(() {});
    });
  }

  void stop() {
    growth.removeListener(seen);
    tick?.cancel();
    tick = null;
    gyro?.cancel();
    accel?.cancel();
    clock.stop();
  }

  @override
  void dispose() {
    needAmmo.removeListener(changed);
    pickedUp.removeListener(flash);
    stop();
    super.dispose();
  }

  Widget words(String text, [double size = 16]) => Text(text,
      textDirection: settings.rtl ? TextDirection.rtl : TextDirection.ltr,
      style: TextStyle(
          color: Colors.amberAccent,
          fontSize: size,
          fontWeight: FontWeight.w900,
          decoration: TextDecoration.none,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)]));

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      if (tick != null) store(),
      if (flashes > 0) light(),
    ]);
  }

  Widget store() {
    return LayoutBuilder(builder: (_, box) {
      final screen = box.biggest;
      if (blind) {
        final left = max(0, wait - now.floor());
        return Stack(children: [
          Positioned(
              left: 0,
              right: 0,
              top: screen.height * .34,
              child: IgnorePointer(
                  child: Center(child: words('${tr('تصلك الذخيرة بعد', 'Ammo in')} $left', 20)))),
        ]);
      }
      final at = walk.onScreen(screen.width, screen.height, widget.landscapeLeft());
      // as big as a half metre box at that distance
      final side = at == null
          ? 0.0
          : (screen.width / 2 / tan(32.5 * pi / 180) * .5 / at.$3).clamp(40.0, 220.0);
      final seen = at != null &&
          at.$1 > 0 &&
          at.$1 < screen.width &&
          at.$2 - side / 2 < screen.height &&
          at.$2 + side / 2 > 0;
      // the arrow points across to the box, or down when it is ahead on the floor
      final turn = walk.bearing;
      final angle = turn.abs() > .45 ? (turn > 0 ? 0.0 : pi) : pi / 2;
      return Stack(children: [
        // its shadow on the floor, so it reads as standing there
        if (seen)
          Positioned(
              left: at.$1 - side * .45,
              top: at.$2 + side * .38,
              width: side * .9,
              height: side * .22,
              child: const IgnorePointer(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: RadialGradient(
                              radius: 1.6,
                              colors: [Color(0xCC000000), Color(0x6600AAFF), Color(0x0000AAFF)]))))),
        if (seen)
          Positioned(
              left: at.$1 - side / 2,
              top: at.$2 - side / 2,
              width: side,
              height: side,
              child: const IgnorePointer(child: AmmoBall())),
        Positioned(
            left: 0,
            right: 0,
            top: screen.height * .34,
            child: IgnorePointer(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!seen)
                Transform.rotate(
                    angle: angle,
                    child: const Icon(Icons.arrow_forward, size: 44, color: Colors.amberAccent)),
              words('${tr('مخزن الذخيرة', 'Ammo store')}  ${walk.distance.toStringAsFixed(1)} m'),
            ]))),
        Positioned(
            right: 16,
            top: screen.height * .34,
            child: GestureDetector(
                onTap: () => setState(() => walk.place(Random())),
                child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        border: Border.all(color: Colors.amberAccent, width: 1.5),
                        borderRadius: BorderRadius.circular(12)),
                    child: words(tr('مكان آخر', 'Move it'), 13)))),
      ]);
    });
  }
}
