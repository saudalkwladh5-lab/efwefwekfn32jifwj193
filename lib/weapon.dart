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
import 'damage.dart';
import 'crosshair.dart';
import 'controls.dart';
import 'profile.dart';

// Each weapon (pistol or SCAR) is made of pictures (same on iOS and Android), with the buttons, ammo and flash
// true while the pause menu is open
final menuOpen = ValueNotifier(false);

class WeaponLayer extends StatefulWidget {
  const WeaponLayer({super.key});
  @override
  State<WeaponLayer> createState() => _WeaponLayerState();
}

class _WeaponLayerState extends State<WeaponLayer>
    with TickerProviderStateMixin {
  // the SCAR holds 30 bullets, the pistol 12
  int get magazine => rifle ? 30 : 12;
  // the SCAR keeps firing while the button is held: each shot plays its video, picture by
  // picture, 24 a second, with that video's own sound
  ui.Codec? fireFrames, autoFrames;
  // the SCAR at rest, a sharper picture than the ones that move
  ui.Image? still;
  ui.Image? fireFrame;
  // aiming through the sight: the way in, the way out and the firing, all from the video
  ui.Codec? adsIn, adsOut, adsFire;
  ui.Image? aimFrame;
  bool aimed = false;
  // the SCAR's shot: the same sound at the hip and behind the sight
  final hipShots = List.generate(4, (_) => AudioPlayer());
  int nextShot = 0;
  bool held = false, reloading = false;
  // what one hit takes away
  int get damage => rifle ? 10 : 25;
  // the weapon in the hands: the one chosen in the armory
  final bool rifle = profile.weapon == 1;
  // time of one picture of the reload; the SCAR follows its video, 24 pictures a second
  Duration get reloadStep => Duration(microseconds: rifle ? 83333 : 27000);
  late int ammo = magazine;
  bool busy = false, flash = false;
  Timer? flashOff;
  // the short shake after a shot
  late final shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  // the dry click of an empty weapon, and the golden glow that asks for a reload
  final clickPlayer = AudioPlayer();
  String? clickSound;
  late final glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  // the weapon: one animated picture inside pistol_ios.bin. Its first picture is the aiming pose,
  // so aiming and reloading have exactly the same colours and size
  ui.Codec? weaponFrames, shotFrames;
  final sound = AudioPlayer();
  // several players take turns, so a new shot never cuts off the one before it
  final shotPlayers = List.generate(8, (_) => AudioPlayer());
  int nextPlayer = 0;
  // no player may take the audio focus, or it silences the ones still sounding
  static final mix =
      AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
  // the pistol: one shot for each press
  static const fastShot = Duration(milliseconds: 220);
  String? reloadSound, shotSound;
  ui.Image? frame;

  @override
  void initState() {
    super.initState();
    menuOpen.value = false;
    controls.load();
    // let the sounds play over each other
    AudioPlayer.global.setAudioContext(mix);
    sound.setAudioContext(mix);
    clickPlayer.setAudioContext(mix);
    if (rifle) prepareScarShots();
    load();
    save('empty_click.wav', _click()).then((path) => clickSound = path);
  }

  Future<void> load() async {
    if (rifle) return loadRifle();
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

    final reloadAudio = part();
    final shotAudio = part();
    final shotPictures = part();
    final reloadPictures = Uint8List.sublistView(bytes, at);
    // the pistol's aiming, from its video
    adsIn = await codecOf('assets/weapons/pistol_ads_in.webp');
    adsOut = await codecOf('assets/weapons/pistol_ads_out.webp');
    adsFire = await codecOf('assets/weapons/pistol_ads_fire.webp');
    reloadSound = await save('pistol_reload.m4a', reloadAudio);
    shotSound = await save('pistol_shot.m4a', shotAudio);
    await prepareShots();
    final kicks = await ui.instantiateImageCodec(shotPictures);
    final codec = await ui.instantiateImageCodec(reloadPictures);
    if (!mounted) {
      kicks.dispose();
      return codec.dispose();
    }
    shotFrames = kicks;
    weaponFrames = codec;
    show((await codec.getNextFrame()).image);
  }

  // the SCAR is all from its videos
  Future<void> loadRifle() async {
    fireFrames = await codecOf('assets/weapons/scar_fire.webp');
    autoFrames = await codecOf('assets/weapons/scar_auto.webp');
    adsIn = await codecOf('assets/weapons/ads_in.webp');
    adsOut = await codecOf('assets/weapons/ads_out.webp');
    adsFire = await codecOf('assets/weapons/ads_fire.webp');
    final sharp = await codecOf('assets/weapons/scar_idle.png');
    final idle = (await sharp.getNextFrame()).image;
    sharp.dispose();
    // the first picture of the reload is the weapon at rest, so it ends where it began
    final codec = await codecOf('assets/weapons/scar_reload.webp');
    if (!mounted) {
      idle.dispose();
      return codec.dispose();
    }
    still = idle;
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

  // each player loads the shot once, so a shot starts at once and only restarts itself
  Future<void> prepareShots() async {
    final path = shotSound;
    if (path == null) return;
    for (final player in shotPlayers) {
      try {
        await player.setAudioContext(mix);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(DeviceFileSource(path));
      } catch (e) {
        debugPrint('sound: $e');
      }
    }
  }

  Future<void> prepareScarShots() async {
    try {
      for (final player in hipShots) {
        await player.setAudioContext(mix);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource('weapons/hip_shot.wav'));
      }
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  Future<void> bang() async {
    final player = shotPlayers[nextPlayer++ % shotPlayers.length];
    try {
      await player.stop();
      await player.resume();
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  void show(ui.Image picture) {
    if (!mounted) return picture.dispose();
    final old = frame;
    setState(() => frame = picture);
    old?.dispose();
  }

  Future<ui.Codec> codecOf(String asset) async {
    final data = await rootBundle.load(asset);
    return ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  }

  // plays all the pictures of a video once; each one is given with how far the video is, 0 to 1
  Future<void> run(ui.Codec codec, void Function(ui.Image, double) put) async {
    final clock = Stopwatch()..start();
    final count = codec.frameCount;
    for (var i = 1; i <= count; i++) {
      final picture = (await codec.getNextFrame()).image;
      if (!mounted) return picture.dispose();
      put(picture, i / count);
      final wait = Duration(microseconds: 41667 * i) - clock.elapsed;
      if (wait > Duration.zero) await Future.delayed(wait);
      if (!mounted) return;
    }
  }

  // raises the sight to the eye, or lowers it, as in the video
  Future<void> aim(bool on) async {
    if (on == aimed) return;
    final codec = on ? adsIn : adsOut;
    if (codec == null) return;
    if (on) scoped.value = true;
    await run(codec, (picture, _) {
      final old = aimFrame;
      setState(() => aimFrame = picture);
      old?.dispose();
    });
    if (!mounted) return;
    aimed = on;
    if (!on) dropAim();
  }

  void dropAim() {
    scoped.value = false;
    final old = aimFrame;
    setState(() {
      aimFrame = null;
      aimed = false;
    });
    old?.dispose();
  }

  Future<void> toggleAim() async {
    if (busy || frame == null) return;
    busy = true;
    await aim(!aimed);
    busy = false;
  }

  // one bullet of the SCAR: its sound and its pictures. A press starts with the single
  // shot; while the button stays down the pictures are those of automatic fire
  Future<void> shot(bool first) async {
    final player = hipShots[nextShot++ % hipShots.length];
    final codec = aimed ? adsFire : (first ? fireFrames : autoFrames);
    player.stop().then((_) => player.resume()).catchError((Object e) => debugPrint('sound: $e'));
    if (codec == null) return Future.delayed(const Duration(milliseconds: 167));
    await run(codec, (picture, _) {
      final old = fireFrame;
      setState(() => fireFrame = picture);
      old?.dispose();
    });
  }

  // back to the resting picture
  void rest() {
    final old = fireFrame;
    setState(() => fireFrame = null);
    old?.dispose();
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
    if (busy || frame == null) return;
    // an empty weapon only clicks, until the ammo gauge is touched
    if (ammo == 0) {
      HapticFeedback.selectionClick();
      play(clickPlayer, clickSound);
      return;
    }
    busy = true;
    final auto = rifle;
    final clock = Stopwatch()..start();
    var fired = 0;
    do {
      HapticFeedback.mediumImpact();
      fired++;
      // behind the sights the kick and the flash are in the video
      final sighted = !auto && aimed && adsFire != null;
      if (sighted) bang();
      if (!auto && !sighted) {
        bang();
        shake.duration = const Duration(milliseconds: 220);
        shake.forward(from: 0);
      }
      shots.fire(damage);
      setState(() {
        ammo--;
        flash = !auto && !sighted;
      });
      if (auto) {
        // the kick and the flash are in the video, so the next shot comes when it ends
        await shot(fired == 1);
        if (!mounted) return;
        continue;
      }
      if (sighted) {
        await run(adsFire!, (picture, _) {
          final old = fireFrame;
          setState(() => fireFrame = picture);
          old?.dispose();
        });
        if (!mounted) return;
        rest();
        break;
      }
      flashOff?.cancel();
      flashOff = Timer(const Duration(milliseconds: 50), () {
        if (mounted) setState(() => flash = false);
      });
      // the flash shows on the aiming pose first, then the weapon kicks
      await Future.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;
      // the kick is squeezed so it fits between two shots
      await animate(shotFrames,
          Duration(milliseconds: 130 ~/ (shotFrames?.frameCount ?? 1)));
      // counted from the first shot, so the shots stay in step with the sound
      final left = fastShot * fired - clock.elapsed;
      if (left > Duration.zero) await Future.delayed(left);
      if (!mounted) return;
    } while (rifle && held && ammo > 0);
    if (auto) rest();
    busy = false;
    pulse();
  }

  // the gauge glows only while the weapon is empty
  void pulse() {
    if (ammo == 0 && !reloading) {
      glow.repeat(reverse: true);
    } else {
      glow.stop();
    }
  }

  Future<void> reload() async {
    if (busy || ammo == magazine) return;
    busy = true;
    // the weapon comes down from the eye before it is reloaded
    await aim(false);
    if (!mounted) return;
    setState(() => reloading = true);
    pulse();
    if (rifle) {
      sound
          .play(AssetSource('weapons/scar_reload.wav'))
          .catchError((Object e) => debugPrint('sound: $e'));
    } else {
      play(sound, reloadSound);
    }
    await animate(weaponFrames, reloadStep);
    if (!mounted) return;
    busy = false;
    setState(() {
      reloading = false;
      ammo = magazine;
    });
  }

  @override
  void dispose() {
    scoped.value = false;
    flashOff?.cancel();
    shake.dispose();
    glow.dispose();
    clickPlayer.dispose();
    weaponFrames?.dispose();
    shotFrames?.dispose();
    fireFrames?.dispose();
    autoFrames?.dispose();
    still?.dispose();
    fireFrame?.dispose();
    adsIn?.dispose();
    adsOut?.dispose();
    adsFire?.dispose();
    aimFrame?.dispose();
    sound.dispose();
    for (final player in hipShots) {
      player.dispose();
    }
    for (final player in shotPlayers) {
      player.dispose();
    }
    frame?.dispose();
    super.dispose();
  }

  // a see-through circle with a thin white ring and a bullet pointing up and left
  Widget fireButton() => Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        setState(() => held = true);
        fire();
      },
      onPointerUp: (_) => setState(() => held = false),
      onPointerCancel: (_) => setState(() => held = false),
      child: AnimatedScale(
          scale: held ? .88 : 1,
          duration: const Duration(milliseconds: 70),
          child: Container(
          width: 88,
          height: 88,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0x0FFFFFFF),
              border: Border.all(color: Colors.white, width: 1.5)),
          child: const CustomPaint(size: Size(46, 46), painter: _Bullet()))));

  Widget ammoGauge() => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: reload,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$ammo/$magazine',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                    color: ammo <= magazine ~/ 4 ? const Color(0xFFFF4040) : Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.none,
                    shadows: const [Shadow(color: Colors.black, blurRadius: 4)])),
            const SizedBox(height: 3),
            AnimatedBuilder(
                animation: glow,
                child: CustomPaint(
                    size: Size(16, magazine * 4.0 - 1),
                    painter: _Rounds(ammo, magazine)),
                builder: (_, rounds) {
                  final empty = ammo == 0 && !reloading;
                  final g = empty ? .35 + .65 * glow.value : 0.0;
                  return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                      decoration: BoxDecoration(
                          color: Color.lerp(
                              const Color(0x66000000), const Color(0xCCFFC53D), g * .7),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: empty
                                  ? Color.lerp(const Color(0x66FFD36A), const Color(0xFFFFE08A), g)!
                                  : Colors.transparent,
                              width: 1.5),
                          boxShadow: empty
                              ? [
                                  BoxShadow(
                                      color: const Color(0xFFFFC53D).withAlpha((230 * g).round()),
                                      blurRadius: 6 + 12 * g,
                                      spreadRadius: 3 * g)
                                ]
                              : null),
                      child: rounds);
                }),
          ])));

  Widget placed(Size screen, String name, Widget button) {
    final home = controlHomes[name]!;
    return ListenableBuilder(
        listenable: controls,
        child: button,
        builder: (_, child) {
          final set = controls.of(name);
          return Positioned(
              right: home.dx - set.dx * screen.width,
              top: home.dy + set.dy * screen.height,
              child: Transform.scale(scale: set.scale, child: child));
        });
  }

  // moved this far down (in the design picture) so no gap shows under the hands
  static const drop = 30.0;

  // the SCAR pictures are the whole 1696 x 960 videos, made 1280 x 720; the empty 34 on
  // the left of that width is counted out
  static const videoW = 1280.0, videoH = 720.0, cutLeft = 34.0;
  static const muzzle = Offset(860, 303);
  // its size against the screen height, and where the right edge of its picture
  // is, counted in screen heights from the middle of the screen
  static const rifleScale = 1.0, rifleRight = .847, rifleDrop = .018;

  // where the tip of the barrel is, counted from the middle of the screen
  Offset tip(Size screen) => rifle
      ? Offset(rifleRight * screen.height, (.5 + rifleDrop - rifleScale) * screen.height) +
          Offset(muzzle.dx - videoW, muzzle.dy) * (screen.height * rifleScale / videoH)
      : const Offset((893 - 785) / 941, (515 + drop - 477) / 941) * screen.height;

  Widget scar(Size screen) {
    // behind the sight the pictures are placed around the middle of the screen
    if (aimFrame != null) {
      final u = screen.height / 720;
      return Positioned(
          left: screen.width / 2 + (70 - 640) * u,
          top: 37 * u,
          width: 1041 * u,
          height: 683 * u,
          child: IgnorePointer(
              child: RawImage(
                  image: fireFrame ?? aimFrame,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.low)));
    }
    final u = screen.height * rifleScale / videoH;
    final image = fireFrame ?? (reloading ? frame : still ?? frame);
    return Positioned(
        left: screen.width / 2 + rifleRight * screen.height - (videoW - cutLeft) * u,
        top: screen.height * (1 + rifleDrop) - videoH * u,
        width: (videoW - cutLeft + 26) * u,
        height: videoH * u,
        child: IgnorePointer(
            child: image == null
                ? const SizedBox.shrink()
                : RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.low)));
  }

  // the pistol's aiming video is the whole 1888 x 864 screen; only the part with the
  // hands is kept, and it sits at the same place
  Widget sights(Size screen) {
    final u = screen.height / 540;
    return Positioned(
        left: screen.width / 2 + (279 - 1180 / 2) * u,
        top: 174 * u,
        width: 599 * u,
        height: 366 * u,
        child: IgnorePointer(
            child: RawImage(
                image: fireFrame ?? aimFrame,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.low)));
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
  Widget shaken(Size screen, Widget child) => ValueListenableBuilder<bool>(
      valueListenable: menuOpen,
      builder: (_, open, moving) => AnimatedSlide(
          offset: Offset(0, open ? .07 : 0),
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          child: moving),
      child: trembling(screen, child));

  Widget trembling(Size screen, Widget child) => AnimatedBuilder(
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
            rifle
                ? scar(screen)
                : (aimFrame ?? fireFrame) != null
                    ? sights(screen)
                    : photo(screen),
            if (flash)
              IgnorePointer(
                  child: Transform.translate(
                      // from the middle of the screen to the tip of the barrel
                      offset: tip(screen),
                      child: Center(
                      child: SizedBox(
                          width: rifle ? 34 : 80,
                          height: rifle ? 34 : 80,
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
      // the buttons, each where and as big as the player set it (controls.dart)
      placed(screen, 'ammo',
          _Jiggle(ammo > 0 && ammo < 7 && !reloading, child: ammoGauge())),
      // aim through the sights
      placed(screen, 'aim', aimButton(toggleAim, aimed)),
      placed(screen, 'fire', fireButton()),
      if (ammo == 0 && !reloading && frame != null)
        Positioned(
            top: screen.height / 2 + 24,
            left: 0,
            right: 0,
            child: const IgnorePointer(
                child: Text('NO AMMO',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        color: Color(0xFFFF2A1F),
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .5,
                        decoration: TextDecoration.none,
                        shadows: [Shadow(color: Color(0xCC000000), blurRadius: 2, offset: Offset(0, 1))])))),
    ]);
  }
}

Widget aimButton(VoidCallback onTap, bool aimed) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: aimed ? const Color(0x66FFFFFF) : const Color(0x0FFFFFFF),
            border: Border.all(color: Colors.white, width: 1.5)),
        child: const Icon(Icons.center_focus_strong, color: Colors.white, size: 30)));

// pictures of the fire button and the bullets gauge, for the screen that moves the buttons
Widget firePreview() => Container(
    width: 88,
    height: 88,
    alignment: Alignment.center,
    decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0x0FFFFFFF),
        border: Border.all(color: Colors.white, width: 1.5)),
    child: const CustomPaint(size: Size(46, 46), painter: _Bullet()));

Widget ammoPreview() => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 12),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text('30/30',
          textDirection: TextDirection.ltr,
          style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              decoration: TextDecoration.none)),
      SizedBox(height: 3),
      Padding(
          padding: EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: CustomPaint(size: Size(16, 119), painter: _Rounds(30, 30))),
    ]));

// a gentle trembling while the magazine is nearly empty
class _Jiggle extends StatefulWidget {
  const _Jiggle(this.on, {required this.child});
  final bool on;
  final Widget child;
  @override
  State<_Jiggle> createState() => _JiggleState();
}

class _JiggleState extends State<_Jiggle> with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260));

  @override
  void initState() {
    super.initState();
    if (widget.on) controller.repeat();
  }

  @override
  void didUpdateWidget(_Jiggle old) {
    super.didUpdateWidget(old);
    if (widget.on == old.on) return;
    if (widget.on) {
      controller.repeat();
    } else {
      controller.stop();
      controller.value = 0;
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (_, child) => Transform.translate(
          offset: Offset(math.sin(controller.value * 2 * math.pi) * 1.6, 0),
          child: child));
}

// one small bullet lying flat for each round; the spent ones fade from the top
class _Rounds extends CustomPainter {
  const _Rounds(this.left, this.all);
  final int left, all;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < all; i++) {
      final paint = Paint()
        ..color = i >= all - left ? const Color(0xFFFFD36A) : const Color(0x40FFFFFF);
      final y = i * 4.0;
      canvas.drawPath(
          Path()
            ..moveTo(6, y)
            ..quadraticBezierTo(1, y, 0, y + 1.5)
            ..quadraticBezierTo(1, y + 3, 6, y + 3)
            ..close(),
          paint);
      canvas.drawRect(Rect.fromLTWH(6.5, y, size.width - 6.5, 3), paint);
    }
  }

  @override
  bool shouldRepaint(_Rounds old) => old.left != left || old.all != all;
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

// a short dry "click": two tiny metal taps, made here so no sound file is needed
Uint8List _click() {
  const rate = 44100, count = 3087;
  final data = ByteData(44 + count * 2);
  void text(int at, String t) {
    for (var i = 0; i < t.length; i++) {
      data.setUint8(at + i, t.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + count * 2, Endian.little);
  text(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, count * 2, Endian.little);
  final noise = math.Random(7);
  for (var i = 0; i < count; i++) {
    var v = 0.0;
    for (final (start, loud) in const [(0, .9), (1500, .6)]) {
      if (i < start) continue;
      final t = (i - start) / rate;
      v += loud *
          math.exp(-t * 320) *
          (.55 * (noise.nextDouble() * 2 - 1) + .45 * math.sin(2 * math.pi * 2600 * t));
    }
    data.setInt16(44 + i * 2, (v.clamp(-1.0, 1.0) * 30000).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
