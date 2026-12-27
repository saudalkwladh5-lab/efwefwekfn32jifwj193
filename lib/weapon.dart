import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';

// Each weapon (pistol or SCAR) is made of pictures (same on iOS and Android), with the buttons, ammo and flash
class WeaponLayer extends StatefulWidget {
  const WeaponLayer({super.key});
  @override
  State<WeaponLayer> createState() => _WeaponLayerState();
}

class _WeaponLayerState extends State<WeaponLayer>
    with SingleTickerProviderStateMixin {
  static const magazine = 12;
  // how long to wait between two shots
  static const shot = Duration(milliseconds: 500);
  // the weapon in the hands, remembered from one match to the next
  static bool rifle = false;
  // time of one picture of the reload; the SCAR follows its video, 24 pictures a second
  Duration get reloadStep => Duration(microseconds: rifle ? 41667 : 27000);
  int ammo = magazine, otherAmmo = magazine;
  bool busy = false, flash = false;
  Timer? flashOff;
  // the short shake after a shot
  late final shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  // the weapon: one animated picture inside pistol_ios.bin. Its first picture is the aiming pose,
  // so aiming and reloading have exactly the same colours and size
  ui.Codec? weaponFrames, shotFrames;
  final sound = AudioPlayer();
  // several players take turns, so a new shot never cuts off the one before it
  final shotPlayers = List.generate(8, (_) => AudioPlayer());
  int nextPlayer = 0;
  // the pistol: one shot for each press
  static const fastShot = Duration(milliseconds: 220);
  String? reloadSound, shotSound;
  ui.Image? frame;

  @override
  void initState() {
    super.initState();
    // let the sounds play over each other
    AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    load();
  }

  Future<void> load() async {
    final data = await rootBundle
        .load(rifle ? 'assets/models/rifle.bin' : 'assets/models/pistol_ios.bin');
    final name = rifle ? 'rifle' : 'pistol';
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    // the file holds: the reload sound, the shot sound and the shot pictures (each one after
    // 4 bytes giving its size), then the reload pictures
    var at = 0;
    Uint8List part() {
      final size = data.getUint32(at, Endian.little);
      at += 4 + size;
      return Uint8List.sublistView(bytes, at - size, at);
    }

    var reloadAudio = part();
    final shotAudio = part();
    var shotPictures = part();
    var reloadPictures = Uint8List.sublistView(bytes, at);
    if (rifle) {
      // the SCAR's look and reload come from its video; only its shot sound is from rifle.bin
      final video = await rootBundle.load('assets/models/rifle_v2.bin');
      final all = video.buffer.asUint8List(video.offsetInBytes, video.lengthInBytes);
      var next = 0;
      Uint8List piece() {
        final size = video.getUint32(next, Endian.little);
        next += 4 + size;
        return Uint8List.sublistView(all, next - size, next);
      }

      reloadAudio = piece();
      shotPictures = piece();
      reloadPictures = Uint8List.sublistView(all, next);
    }
    reloadSound = await save('${name}_reload.m4a', reloadAudio);
    shotSound = await save('${name}_shot.m4a', shotAudio);
    final shots = await ui.instantiateImageCodec(shotPictures);
    final codec = await ui.instantiateImageCodec(reloadPictures);
    if (!mounted) {
      shots.dispose();
      return codec.dispose();
    }
    shotFrames = shots;
    weaponFrames = codec;
    show((await codec.getNextFrame()).image);
  }

  Future<String?> save(String name, Uint8List audio) async {
    try {
      final file = File('${Directory.systemTemp.path}/$name');
      await file.writeAsBytes(audio, flush: true);
      return file.path;
    } catch (e) {
      debugPrint('$name: $e');
      return null;
    }
  }

  void show(ui.Image picture) {
    if (!mounted) return picture.dispose();
    final old = frame;
    setState(() => frame = picture);
    old?.dispose();
  }

  Future<void> switchWeapon() async {
    if (busy || weaponFrames == null) return;
    busy = true;
    weaponFrames?.dispose();
    shotFrames?.dispose();
    weaponFrames = null;
    shotFrames = null;
    final old = frame;
    setState(() {
      frame = null;
      rifle = !rifle;
      final kept = ammo;
      ammo = otherAmmo;
      otherAmmo = kept;
    });
    old?.dispose();
    try {
      await load();
    } finally {
      busy = false;
    }
  }

  // plays all the pictures once; the last one is the aiming pose
  Future<void> animate(ui.Codec? codec, Duration step) async {
    if (codec == null) return;
    final clock = Stopwatch()..start();
    for (var i = 1; i <= codec.frameCount; i++) {
      final picture = (await codec.getNextFrame()).image;
      final wait = step * i - clock.elapsed;
      if (wait > Duration.zero) await Future.delayed(wait);
      if (!mounted) return picture.dispose();
      show(picture);
    }
  }

  Future<void> play(AudioPlayer player, String? path) async {
    if (path == null) return;
    try {
      await player.stop();
      await player.play(DeviceFileSource(path));
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  Future<void> fire() async {
    if (busy) return;
    if (ammo == 0) return reload();
    busy = true;
    final clock = Stopwatch()..start();
    HapticFeedback.mediumImpact();
    play(shotPlayers[nextPlayer++ % shotPlayers.length], shotSound);
    shake.forward(from: 0);
    setState(() {
      ammo--;
      flash = true;
    });
    flashOff = Timer(const Duration(milliseconds: 70), () {
      if (mounted) setState(() => flash = false);
    });
    // the flash shows on the aiming pose first, then the pistol kicks
    await Future.delayed(Duration(milliseconds: rifle ? 45 : 16));
    if (!mounted) return;
    // the pistol's kick is squeezed so it fits between two fast shots
    await animate(
        shotFrames,
        rifle
            ? const Duration(milliseconds: 36)
            : Duration(milliseconds: 130 ~/ (shotFrames?.frameCount ?? 1)));
    final rest = (rifle ? shot : fastShot) - clock.elapsed;
    if (rest > Duration.zero) await Future.delayed(rest);
    if (!mounted) return;
    busy = false;
    if (ammo == 0) await reload();
  }

  Future<void> reload() async {
    if (busy || ammo == magazine) return;
    busy = true;
    play(sound, reloadSound);
    await animate(weaponFrames, reloadStep);
    if (!mounted) return;
    busy = false;
    setState(() => ammo = magazine);
  }

  @override
  void dispose() {
    flashOff?.cancel();
    shake.dispose();
    weaponFrames?.dispose();
    shotFrames?.dispose();
    sound.dispose();
    for (final player in shotPlayers) {
      player.dispose();
    }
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

  // moved this far down (in the design picture) so no gap shows under the hands
  static const drop = 30.0;

  // the SCAR pictures are the 1280 x 720 video, without the empty 34 on its left
  static const videoW = 1280.0, videoH = 720.0, cutLeft = 34.0;
  static const muzzle = Offset(684, 233);

  // where the tip of the barrel is, counted from the middle of the screen
  Offset tip(Size screen) => rifle
      ? Offset(screen.width / 2, -screen.height / 2) +
          Offset(muzzle.dx - videoW, muzzle.dy) * (screen.height / videoH)
      : const Offset((893 - 785) / 941, (515 + drop - 477) / 941) * screen.height;

  Widget scar(Size screen) {
    final u = screen.height / videoH;
    Widget picture = RawImage(image: frame, fit: BoxFit.fill);
    if (flash) {
      picture = ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (box) => ui.Gradient.radial(
              Offset((muzzle.dx - cutLeft) * u, muzzle.dy * u),
              230 * u,
              const [Color(0x55FFD58A), Color(0x28FF9A30), Color(0x00FF7A00)],
              const [0, .45, 1]),
          child: picture);
    }
    return Positioned(
        right: 0,
        top: 0,
        width: (videoW - cutLeft) * u,
        height: screen.height,
        child: IgnorePointer(child: picture));
  }

  // placed as in the 1672 x 941 design picture, whose aiming mark (785, 477) is the middle of the screen
  Widget photo(Size screen) {
    final u = screen.height / 941;
    const scale = 625.5 / 688;
    // the shot pictures are taller, to leave room above for the kick
    final extra = ((frame?.height ?? 688) - 688) * scale;
    Widget picture = RawImage(image: frame, fit: BoxFit.fill);
    if (flash) {
      // warm light from the muzzle, only on the pixels of the pistol and gloves
      picture = ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (box) => ui.Gradient.radial(
              Offset((893 - 247.3) * u, (520 - 315.5 + extra) * u),
              300 * u,
              const [Color(0x55FFD58A), Color(0x28FF9A30), Color(0x00FF7A00)],
              const [0, .45, 1]),
          child: picture);
    }
    return Positioned(
        left: screen.width / 2 + (247.3 - 785) * u,
        top: screen.height / 2 + (315.5 + drop - extra - 477) * u,
        width: 1203.6 * u,
        height: (625.5 + extra) * u,
        child: IgnorePointer(child: picture));
  }

  // moves the pistol and flash, dying out; never upwards, so no gap opens under the arms
  Widget shaken(Size screen, Widget child) => AnimatedBuilder(
      animation: shake,
      child: child,
      builder: (context, child) {
        final t = shake.value;
        final power = shake.isAnimating ? (1 - t) * screen.height * .016 : 0.0;
        return Transform.translate(
            offset: Offset(math.sin(t * math.pi * 8) * power,
                math.sin(t * math.pi * 7).abs() * power),
            child: child);
      });

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Stack(fit: StackFit.expand, children: [
      shaken(
          screen,
          Stack(fit: StackFit.expand, children: [
            rifle ? scar(screen) : photo(screen),
            if (flash)
              IgnorePointer(
                  child: Transform.translate(
                      // from the middle of the screen to the tip of the barrel
                      offset: tip(screen),
                      child: const Center(
                      child: SizedBox(
                          width: 80,
                          height: 80,
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                                  gradient: RadialGradient(colors: [
                            Color(0x99FFF2CC),
                            Color(0x55FFB347),
                            Color(0x00FF7A00)
                          ], stops: [
                            0,
                            .3,
                            1
                          ]))))))),
          ])),
      // change the weapon, top right
      Positioned(
          right: 16,
          top: 40,
          child: SafeArea(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: switchWeapon,
                  child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          color: const Color(0x66000000),
                          border: Border.all(color: Colors.white70, width: 1.5)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.swap_horiz, color: Colors.white, size: 20),
                        const SizedBox(width: 6),
                        Text(rifle ? tr('مسدس', 'Pistol') : 'SCAR',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.none)),
                      ]))))),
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
