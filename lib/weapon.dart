import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:audioplayers/audioplayers.dart';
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
  int ammo = magazine;
  bool busy = false, flash = false;
  Timer? next, flashOff;
  // the weapon: one animated picture inside pistol_ios.bin. Its first picture is the aiming pose,
  // so aiming and reloading have exactly the same colours and size
  ui.Codec? weaponFrames;
  final sound = AudioPlayer();
  String? reloadSound;
  ui.Image? frame;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final data = await rootBundle.load('assets/models/pistol_ios.bin');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    // 4 bytes: size of the reload sound, then the sound, then the animated picture
    final end = 4 + data.getUint32(0, Endian.little);
    try {
      final file = File('${Directory.systemTemp.path}/reload.m4a');
      await file.writeAsBytes(Uint8List.sublistView(bytes, 4, end), flush: true);
      reloadSound = file.path;
    } catch (e) {
      debugPrint('reload sound: $e');
    }
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(bytes, end));
    if (!mounted) return codec.dispose();
    weaponFrames = codec;
    show((await codec.getNextFrame()).image);
  }

  void show(ui.Image picture) {
    if (!mounted) return picture.dispose();
    final old = frame;
    setState(() => frame = picture);
    old?.dispose();
  }

  // plays all the pictures once; the last one asked for is the first again (the aiming pose)
  Future<void> animateReload() async {
    final codec = weaponFrames;
    if (codec == null) return;
    playReloadSound();
    final clock = Stopwatch()..start();
    for (var i = 1; i <= codec.frameCount; i++) {
      final picture = (await codec.getNextFrame()).image;
      final wait = i * frameMs - clock.elapsedMilliseconds;
      if (wait > 0) await Future.delayed(Duration(milliseconds: wait));
      if (!mounted) return picture.dispose();
      show(picture);
    }
  }

  Future<void> playReloadSound() async {
    final path = reloadSound;
    if (path == null) return;
    try {
      await sound.stop();
      await sound.play(DeviceFileSource(path));
    } catch (e) {
      debugPrint('reload sound: $e');
    }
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
    weaponFrames?.dispose();
    sound.dispose();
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

  // placed as in the 1672 x 941 design picture, whose aiming mark (785, 477) is the middle of the screen
  Widget photo(Size screen) {
    final u = screen.height / 941;
    return Positioned(
        left: screen.width / 2 + (247.3 - 785) * u,
        top: screen.height / 2 + (315.5 - 477) * u,
        width: 1203.6 * u,
        height: 625.5 * u,
        child: IgnorePointer(
            child: AnimatedSlide(
                offset: flash ? const Offset(.008, .025) : Offset.zero,
                duration: const Duration(milliseconds: 80),
                child: RawImage(image: frame, fit: BoxFit.fill))));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      photo(MediaQuery.sizeOf(context)),
      if (flash)
        IgnorePointer(
            child: Transform.translate(
                // from the middle of the screen to the tip of the barrel
                offset: const Offset((893 - 785) / 941, (515 - 477) / 941) *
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
