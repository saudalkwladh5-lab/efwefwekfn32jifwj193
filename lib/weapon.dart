import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// The 3D pistol is drawn by the phone itself; here are only the buttons, ammo and flash
class WeaponLayer extends StatefulWidget {
  const WeaponLayer({super.key});
  @override
  State<WeaponLayer> createState() => _WeaponLayerState();
}

class _WeaponLayerState extends State<WeaponLayer> {
  static const magazine = 12;
  // how long the 'fire' and 'reload' clips of the model last
  static const shot = Duration(milliseconds: 500);
  static const refill = Duration(milliseconds: 1800);
  // where the muzzle is, as a part of the screen height
  static const muzzle = 0.556;
  // height of the weapon picture, as a part of the screen height (bigger = larger)
  static const photoHeight = 0.62;
  // where the muzzle of the picture is, as a part of the screen height
  static const tip = 0.405;

  MethodChannel? channel;
  int ammo = magazine;
  bool busy = false, flash = false, lowered = false, reloading = false;
  Timer? next, flashOff;
  final steps = <Timer>[];

  void created(int id) => channel = MethodChannel('phantom_weapon_$id');

  Future<bool> play(String clip) async {
    // on iOS the weapon is a picture, so there is no native clip to wait for
    if (defaultTargetPlatform == TargetPlatform.iOS) return true;
    try {
      return await channel?.invokeMethod<bool>('play', {'clip': clip}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> fire() async {
    if (busy) return;
    if (ammo == 0) return reload();
    busy = true;
    if (!await play('fire') || !mounted) {
      busy = false;
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      ammo--;
      flash = true;
    });
    flashOff = Timer(const Duration(milliseconds: 60), () => setState(() => flash = false));
    next = Timer(shot, () {
      busy = false;
      if (ammo == 0) reload();
    });
  }

  Future<void> reload() async {
    if (busy || ammo == magazine) return;
    busy = true;
    if (!await play('reload') || !mounted) {
      busy = false;
      return;
    }
    // on iOS: drop, come back holding the magazine, drop again, return to aiming.
    // The picture is swapped only while it is off the screen.
    void step(int ms, bool down, bool magazineInHand) =>
        steps.add(Timer(Duration(milliseconds: ms), () => setState(() {
              lowered = down;
              reloading = magazineInHand;
            })));
    steps.clear();
    setState(() => lowered = true);
    step(250, false, true);
    step(1350, true, true);
    step(1600, false, false);
    next = Timer(refill, () {
      busy = false;
      setState(() => ammo = magazine);
    });
  }

  @override
  void dispose() {
    next?.cancel();
    flashOff?.cancel();
    for (final t in steps) {
      t.cancel();
    }
    super.dispose();
  }

  Widget button(IconData icon, double size, VoidCallback onDown) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onDown(),
      child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x66000000),
              border: Border.all(color: Colors.white70, width: 2)),
          child: Icon(icon, color: Colors.white, size: size * .5)));

  // a see-through circle with a thin white ring and a bullet pointing up and left
  Widget fireButton() => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => fire(),
      child: Container(
          width: 88,
          height: 88,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x0FFFFFFF),
              border: Border.all(color: Colors.white, width: 1.5)),
          child: const CustomPaint(size: Size(46, 46), painter: _Bullet())));

  // two 1536 x 1024 pictures, one above the other (aiming, reloading), placed so that the muzzle sits under the flash
  Widget photo(Size screen) {
    final s = photoHeight * screen.height / 1024;
    return Positioned(
        left: screen.width / 2 + .084 * screen.height - 660 * s,
        top: tip * screen.height - 40 * s,
        width: 1536 * s,
        height: 1024 * s,
        child: IgnorePointer(
            child: AnimatedSlide(
                offset: flash
                    ? const Offset(.012, .03)
                    : lowered
                        ? const Offset(0, 1.1)
                        : Offset.zero,
                duration: Duration(milliseconds: flash ? 80 : 200),
                child: ClipRect(
                    child: OverflowBox(
                        alignment: reloading ? Alignment.bottomCenter : Alignment.topCenter,
                        minHeight: 2048 * s,
                        maxHeight: 2048 * s,
                        child: Image.asset('assets/models/pistol_ios.bin',
                            fit: BoxFit.fill, gaplessPlayback: true))))));
  }

  @override
  Widget build(BuildContext context) {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    if (!ios && defaultTargetPlatform != TargetPlatform.android) return const SizedBox.shrink();
    return Stack(fit: StackFit.expand, children: [
      if (ios)
        photo(MediaQuery.sizeOf(context))
      else
        // touches pass through, so tapping the floor still places the drones
        IgnorePointer(
            child: AndroidView(
                viewType: 'phantom_weapon_view',
                hitTestBehavior: PlatformViewHitTestBehavior.transparent,
                onPlatformViewCreated: created)),
      if (flash)
        IgnorePointer(
            child: Transform.translate(
                // from the middle of the screen to the tip of the barrel
                offset: (ios ? const Offset(.084, tip - .5) : const Offset(0, muzzle - .5)) *
                    MediaQuery.sizeOf(context).height,
                child: const Center(
                child: SizedBox(
                    width: 120,
                    height: 120,
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: RadialGradient(colors: [
                      Color(0xFFFFFFFF),
                      Color(0xCCFFB347),
                      Color(0x00FF7A00)
                    ], stops: [
                      0,
                      .3,
                      1
                    ]))))))),
      Positioned(right: 28, bottom: 36, child: fireButton()),
      Positioned(right: 136, bottom: 20, child: button(Icons.refresh, 56, reload)),
      Positioned(
          right: 40,
          bottom: 134,
          child: IgnorePointer(
              child: Text('$ammo / $magazine',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      color: ammo <= 3 ? const Color(0xFFFF4040) : Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.none,
                      shadows: const [Shadow(color: Colors.black, blurRadius: 4)])))),
    ]);
  }
}

class _Bullet extends CustomPainter {
  const _Bullet();

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()..color = Colors.white;
    // drawn upright on a 48 x 48 grid, then turned towards the top left
    canvas.scale(size.width / 48);
    canvas.translate(24, 24);
    canvas.rotate(-0.7853981634);
    canvas.translate(-24, -24);
    canvas.drawPath(
        Path()
          ..moveTo(18, 20)
          ..cubicTo(18, 11, 21, 6, 24, 4)
          ..cubicTo(27, 6, 30, 11, 30, 20)
          ..close(),
        white);
    canvas.drawRect(const Rect.fromLTWH(18, 22, 12, 17), white);
    canvas.drawRect(const Rect.fromLTWH(17, 40, 14, 4), white);
  }

  @override
  bool shouldRepaint(_Bullet old) => false;
}
