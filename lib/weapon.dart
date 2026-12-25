import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// The pistol is made of pictures (same on iOS and Android), with the buttons, ammo and flash
class WeaponLayer extends StatefulWidget {
  const WeaponLayer({super.key});
  @override
  State<WeaponLayer> createState() => _WeaponLayerState();
}

class _WeaponLayerState extends State<WeaponLayer> {
  static const magazine = 12;
  // how long to wait between two shots
  static const shot = Duration(milliseconds: 500);
  // time of one picture of the reload (25 ms = 40 per second)
  static const frameMs = 25;
  // height of the weapon picture, as a part of the screen height (bigger = larger)
  static const photoHeight = 0.62;
  // where the muzzle of the picture is, as a part of the screen height
  static const tip = 0.405;

  int ammo = magazine;
  bool busy = false, flash = false;
  Timer? next, flashOff;
  // the weapon: the aiming picture and the reload animation, both inside pistol_ios.bin
  Uint8List? aiming;
  ui.Codec? reloadFrames;
  ui.Image? frame;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final data = await rootBundle.load('assets/models/pistol_ios.bin');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    // 4 bytes: size of the aiming PNG, then the PNG, then an animated WebP
    final end = 4 + data.getUint32(0, Endian.little);
    if (!mounted) return;
    setState(() => aiming = Uint8List.sublistView(bytes, 4, end));
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(bytes, end));
    if (!mounted) return codec.dispose();
    reloadFrames = codec;
  }

  // shows every picture once, so the next reload starts from the first one again
  Future<void> animateReload() async {
    final codec = reloadFrames;
    if (codec == null) return;
    final clock = Stopwatch()..start();
    for (var i = 0; i < codec.frameCount; i++) {
      final picture = (await codec.getNextFrame()).image;
      final wait = i * frameMs - clock.elapsedMilliseconds;
      if (wait > 0) await Future.delayed(Duration(milliseconds: wait));
      if (!mounted) return picture.dispose();
      final old = frame;
      setState(() => frame = picture);
      old?.dispose();
    }
    final last = frame;
    setState(() => frame = null);
    last?.dispose();
  }

  Future<void> fire() async {
    if (busy) return;
    if (ammo == 0) return reload();
    busy = true;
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
    await animateReload();
    if (!mounted) return;
    busy = false;
    setState(() => ammo = magazine);
  }

  @override
  void dispose() {
    next?.cancel();
    flashOff?.cancel();
    reloadFrames?.dispose();
    frame?.dispose();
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

  // the 1536 x 1024 aiming picture, placed so that the muzzle sits under the flash;
  // the reload pictures are larger (1856 x 1280) and start 160 to the left and 256 above it
  Widget photo(Size screen) {
    final s = photoHeight * screen.height / 1024;
    return Positioned(
        left: screen.width / 2 + .084 * screen.height - 660 * s,
        top: tip * screen.height - 40 * s,
        width: 1536 * s,
        height: 1024 * s,
        child: IgnorePointer(
            child: AnimatedSlide(
                offset: flash ? const Offset(.012, .03) : Offset.zero,
                duration: const Duration(milliseconds: 80),
                child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
                  if (frame != null)
                    Positioned(
                        left: -160 * s,
                        top: -256 * s,
                        width: 1856 * s,
                        height: 1280 * s,
                        child: RawImage(image: frame, fit: BoxFit.fill))
                  else if (aiming != null)
                    Image.memory(aiming!, fit: BoxFit.fill, gaplessPlayback: true),
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      photo(MediaQuery.sizeOf(context)),
      if (flash)
        IgnorePointer(
            child: Transform.translate(
                // from the middle of the screen to the tip of the barrel
                offset: const Offset(.084, tip - .5) *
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
