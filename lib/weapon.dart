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

// The pistol is made of pictures (same on iOS and Android), with the buttons, ammo and flash
class WeaponLayer extends StatefulWidget {
  const WeaponLayer({super.key});
  @override
  State<WeaponLayer> createState() => _WeaponLayerState();
}

class _WeaponLayerState extends State<WeaponLayer>
    with SingleTickerProviderStateMixin {
  static const magazine = 12;
  // how long to wait between two shots (also the speed while the button is held)
  static const shot = Duration(milliseconds: 180);
  // time of one picture of the reload
  static const frameMs = 27;
  int ammo = magazine;
  bool busy = false, flash = false;
  Timer? flashOff, autoFire;
  final sinceShot = Stopwatch();
  // goes up with every new shot or reload, so an older shot animation stops
  int shotId = 0;
  final shotPictures = <ui.Image>[];
  // the short shake after a shot
  late final shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  // the weapon: one animated picture inside pistol_ios.bin. Its first picture is the aiming pose,
  // so aiming and reloading have exactly the same colours and size
  ui.Codec? weaponFrames;
  final sound = AudioPlayer();
  // the shot sound lasts 1 second: 8 players taking turns never cut one short
  final shotPlayers = List.generate(8, (_) => AudioPlayer());
  int nextPlayer = 0;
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
    final data = await rootBundle.load('assets/models/pistol_ios.bin');
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    // the file holds: the reload sound, the shot sound and the shot pictures (each one after
    // 4 bytes giving its size), then the reload pictures
    var at = 0;
    Uint8List part() {
      final size = data.getUint32(at, Endian.little);
      at += 4 + size;
      return Uint8List.sublistView(bytes, at - size, at);
    }

    final reloadAudio = part(), shotAudio = part(), shotBytes = part();
    reloadSound = await save('reload.m4a', reloadAudio);
    shotSound = await save('shot.m4a', shotAudio);
    if (shotSound != null) {
      try {
        for (final player in shotPlayers) {
          await player.setReleaseMode(ReleaseMode.stop);
          await player.setSource(DeviceFileSource(shotSound!));
        }
      } catch (e) {
        debugPrint('sound: $e');
      }
    }
    final shots = await ui.instantiateImageCodec(shotBytes);
    // opened once here, so fast shooting does not decode them again and again
    for (var i = 0; i < shots.frameCount; i++) {
      final picture = (await shots.getNextFrame()).image;
      if (!mounted) {
        picture.dispose();
        break;
      }
      shotPictures.add(picture);
    }
    shots.dispose();
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(bytes, at));
    if (!mounted) return codec.dispose();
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

  // plays all the pictures once; the last one is the aiming pose
  Future<void> animate(ui.Codec? codec, int ms) async {
    if (codec == null) return;
    final clock = Stopwatch()..start();
    for (var i = 1; i <= codec.frameCount; i++) {
      final picture = (await codec.getNextFrame()).image;
      final wait = i * ms - clock.elapsedMilliseconds;
      if (wait > 0) await Future.delayed(Duration(milliseconds: wait));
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

  Future<void> playShot() async {
    final player = shotPlayers[nextPlayer++ % shotPlayers.length];
    try {
      await player.stop();
      await player.resume();
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  void startFire() {
    autoFire?.cancel();
    fire();
    autoFire = Timer.periodic(shot, (_) => fire());
  }

  void stopFire() => autoFire?.cancel();

  Future<void> fire() async {
    if (busy) return;
    if (ammo == 0) return reload();
    // tapping quickly is never faster than holding
    if (sinceShot.isRunning && sinceShot.elapsedMilliseconds < shot.inMilliseconds - 20) {
      return;
    }
    sinceShot
      ..reset()
      ..start();
    final id = ++shotId;
    HapticFeedback.mediumImpact();
    playShot();
    shake.forward(from: 0);
    setState(() {
      ammo--;
      flash = true;
    });
    flashOff?.cancel();
    flashOff = Timer(const Duration(milliseconds: 70), () {
      if (mounted) setState(() => flash = false);
    });
    // the flash shows on the aiming pose first, then the pistol kicks
    await Future.delayed(const Duration(milliseconds: 30));
    for (final picture in shotPictures) {
      if (!mounted || id != shotId) return;
      show(picture.clone());
      await Future.delayed(const Duration(milliseconds: 24));
    }
    if (mounted && id == shotId && ammo == 0) reload();
  }

  Future<void> reload() async {
    if (busy || ammo == magazine) return;
    busy = true;
    shotId++;
    stopFire();
    play(sound, reloadSound);
    await animate(weaponFrames, frameMs);
    if (!mounted) return;
    busy = false;
    setState(() => ammo = magazine);
  }

  @override
  void dispose() {
    flashOff?.cancel();
    autoFire?.cancel();
    shake.dispose();
    weaponFrames?.dispose();
    for (final picture in shotPictures) {
      picture.dispose();
    }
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
  Widget fireButton() => Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => startFire(),
      onPointerUp: (_) => stopFire(),
      onPointerCancel: (_) => stopFire(),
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
            photo(screen),
            if (flash)
              IgnorePointer(
                  child: Transform.translate(
                      // from the middle of the screen to the tip of the barrel
                      offset: const Offset((893 - 785) / 941, (515 + drop - 477) / 941) *
                          MediaQuery.sizeOf(context).height,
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
