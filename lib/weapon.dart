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
  // the SCAR keeps firing while the button is held
  static const autoShot = Duration(microseconds: 166667);
  // the SCAR's firing is the video itself: 48 pictures, a shot every 4 of them
  ui.Codec? fireFrames;
  ui.Image? fireFrame;
  bool shooting = false;
  Future<void>? rolling;
  // aiming through the sight: the way in, the way out and the firing, all from the video
  ui.Codec? adsIn, adsOut, adsFire;
  ui.Image? aimFrame;
  bool aimed = false;
  // 0 is the weapon at the hip, 1 is the eye behind the sight
  double aimT = 0;
  // the SCAR's sound: one unbroken burst of 30 shots, and the echo after the last one
  final autoPlayer = AudioPlayer(), tailPlayer = AudioPlayer();
  bool held = false, reloading = false;
  // what one hit takes away
  int get damage => rifle ? 10 : 25;
  // the weapon in the hands, remembered from one match to the next
  static bool rifle = false;
  // time of one picture of the reload; the SCAR follows its video, 24 pictures a second
  Duration get reloadStep => Duration(microseconds: rifle ? 41667 : 27000);
  int ammo = rifle ? 30 : 12, otherAmmo = rifle ? 12 : 30;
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
    // let the sounds play over each other
    AudioPlayer.global.setAudioContext(mix);
    sound.setAudioContext(mix);
    clickPlayer.setAudioContext(mix);
    prepareBurst();
    load();
    save('empty_click.wav', _click()).then((path) => clickSound = path);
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
    if (rifle) {
      final video = await rootBundle.load('assets/weapons/scar_fire.webp');
      fireFrames = await ui.instantiateImageCodec(
          video.buffer.asUint8List(video.offsetInBytes, video.lengthInBytes));
      adsIn = await codecOf('assets/weapons/ads_in.webp');
      adsOut = await codecOf('assets/weapons/ads_out.webp');
      adsFire = await codecOf('assets/weapons/ads_fire.webp');
    }
    reloadSound = await save('${name}_reload.m4a', reloadAudio);
    shotSound = await save('${name}_shot.m4a', shotAudio);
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

  Future<void> prepareBurst() async {
    try {
      for (final (player, file) in [(autoPlayer, 'scar_auto'), (tailPlayer, 'scar_tail')]) {
        await player.setAudioContext(mix);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setSource(AssetSource('weapons/$file.wav'));
      }
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  Future<void> control(Future<void> Function() action) async {
    try {
      await action();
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

  // raises the sight to the eye, or lowers it
  Future<void> aim(bool on) async {
    if (on == aimed) return;
    if (on) scoped.value = true;
    final clock = Stopwatch()..start();
    var part = 0.0;
    while (part < 1) {
      await Future.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;
      part = math.min(1.0, clock.elapsedMilliseconds / 220);
      final eased = part * part * (3 - 2 * part);
      setState(() => aimT = on ? eased : 1 - eased);
    }
    aimed = on;
    if (!on) dropAim();
  }

  void dropAim() {
    scoped.value = false;
    final old = aimFrame;
    setState(() {
      aimFrame = null;
      aimed = false;
      aimT = 0;
    });
    old?.dispose();
  }

  Future<void> toggleAim() async {
    if (busy || !rifle || frame == null) return;
    busy = true;
    await aim(!aimed);
    busy = false;
  }

  // plays the firing video while the shooting lasts
  Future<void> roll(Future<void>? before) async {
    await before;
    final codec = fireFrames;
    if (codec == null) return;
    final clock = Stopwatch()..start();
    var count = 0;
    while (mounted && shooting) {
      final picture = (await codec.getNextFrame()).image;
      if (!mounted || !shooting) return picture.dispose();
      final old = fireFrame;
      setState(() => fireFrame = picture);
      old?.dispose();
      final wait = Duration(microseconds: 41667 * ++count) - clock.elapsed;
      if (wait > Duration.zero) await Future.delayed(wait);
    }
  }

  // back to the aiming pose
  void rest() {
    shooting = false;
    final old = fireFrame;
    setState(() => fireFrame = null);
    old?.dispose();
  }

  Future<void> switchWeapon() async {
    if (busy || weaponFrames == null) return;
    busy = true;
    await rolling;
    dropAim();
    adsIn?.dispose();
    adsOut?.dispose();
    adsFire?.dispose();
    adsIn = null;
    adsOut = null;
    adsFire = null;
    fireFrames?.dispose();
    fireFrames = null;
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
    pulse();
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
    if (busy || frame == null) return;
    // an empty weapon only clicks, until the ammo gauge is touched
    if (ammo == 0) {
      HapticFeedback.selectionClick();
      play(clickPlayer, clickSound);
      return;
    }
    busy = true;
    final auto = rifle;
    if (auto) {
      control(tailPlayer.stop);
      control(autoPlayer.resume);
      shooting = true;
      rolling = roll(rolling);
    }
    final clock = Stopwatch()..start();
    var fired = 0;
    do {
      HapticFeedback.mediumImpact();
      if (!auto) bang();
      fired++;
      shake.duration = Duration(milliseconds: auto ? 110 : 220);
      // the SCAR's kick and flash are already in the video
      shake.forward(from: 0);
      shots.fire(damage);
      setState(() {
        ammo--;
        flash = !auto;
      });
      flashOff?.cancel();
      flashOff = Timer(const Duration(milliseconds: 50), () {
        if (mounted) setState(() => flash = false);
      });
      // the flash shows on the aiming pose first, then the weapon kicks
      await Future.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;
      if (!auto) {
        // the kick is squeezed so it fits between two shots
        await animate(shotFrames,
            Duration(milliseconds: 130 ~/ (shotFrames?.frameCount ?? 1)));
      }
      // counted from the first shot, so the shots stay in step with the sound
      final rest = (auto ? autoShot * fired : fastShot) - clock.elapsed;
      if (rest > Duration.zero) await Future.delayed(rest);
      if (!mounted) return;
    } while (rifle && held && ammo > 0);
    if (auto) {
      rest();
      control(autoPlayer.stop);
      control(tailPlayer.resume);
    }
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
    play(sound, reloadSound);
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
    fireFrame?.dispose();
    adsIn?.dispose();
    adsOut?.dispose();
    adsFire?.dispose();
    aimFrame?.dispose();
    sound.dispose();
    autoPlayer.dispose();
    tailPlayer.dispose();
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

  // moved this far down (in the design picture) so no gap shows under the hands
  static const drop = 30.0;

  // the SCAR pictures are the 1280 x 720 video, without the empty 34 on its left
  static const videoW = 1280.0, videoH = 720.0, cutLeft = 34.0;
  static const muzzle = Offset(860, 303);
  // its size against the screen height, and where the right edge of its picture
  // is, counted in screen heights from the middle of the screen
  static const rifleScale = 1.0, rifleRight = .847, rifleDrop = .018;
  // the video is cut at its right edge: this much more carries the stock on
  static const stock = 326.0;

  // where the tip of the barrel is, counted from the middle of the screen
  Offset tip(Size screen) => rifle
      ? Offset(rifleRight * screen.height, (.5 + rifleDrop - rifleScale) * screen.height) +
          Offset(muzzle.dx - videoW, muzzle.dy) * (screen.height * rifleScale / videoH)
      : const Offset((893 - 785) / 941, (515 + drop - 477) / 941) * screen.height;

  Widget scar(Size screen) {
    final u = screen.height * rifleScale / videoH;
    final image = fireFrame ?? aimFrame ?? frame;
    Widget picture = image == null
        ? const SizedBox.shrink()
        : CustomPaint(painter: _Rifle(image));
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
    // the place at the hip, and the place behind the sight, where the red dot
    // (605, 360 in the picture) is the middle of the screen
    final hip = Rect.fromLTWH(
        screen.width / 2 + rifleRight * screen.height - (videoW - cutLeft) * u,
        screen.height * (1 + rifleDrop) - videoH * u,
        (videoW - cutLeft + stock) * u,
        videoH * u);
    final v = screen.height / videoH * 1.5;
    final sight = Rect.fromLTWH(screen.width / 2 - 755 * v, screen.height / 2 - 395 * v,
        (videoW - cutLeft + stock) * v, videoH * v);
    return Positioned.fromRect(
        rect: Rect.lerp(hip, sight, aimT)!, child: IgnorePointer(child: picture));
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
        if (rifle) {
          // straight back towards the player: a touch bigger and lower, never sideways
          final kick = shake.isAnimating ? 1 - t : 0.0;
          return Transform.translate(
              offset: Offset(math.sin(t * math.pi * 4) * kick * screen.height * .005, kick * screen.height * .006),
              child: Transform.scale(
                  scale: 1 + .012 * kick,
                  alignment: const Alignment(.5, 1),
                  child: child));
        }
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
      // under the weapon button; the fire button sits at its lower corner
      Positioned(
          right: 18,
          top: 88,
          child: _Jiggle(ammo > 0 && ammo < 7 && !reloading, child: ammoGauge())),
      // aim through the sight, SCAR only
      if (rifle)
        Positioned(
            right: 158,
            top: 262,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: toggleAim,
                child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: aimed ? const Color(0x66FFFFFF) : const Color(0x0FFFFFFF),
                        border: Border.all(color: Colors.white, width: 1.5)),
                    child: const Icon(Icons.center_focus_strong,
                        color: Colors.white, size: 30)))),
      Positioned(right: 56, top: 232, child: fireButton()),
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

// draws the SCAR, then its cut right edge again and again down the slope of the stock
class _Rifle extends CustomPainter {
  const _Rifle(this.image);
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final w = image.width.toDouble(), h = image.height.toDouble();
    final paint = Paint()..filterQuality = FilterQuality.low;
    canvas.scale(size.height / h);
    const edge = 6.0;
    for (var k = w > 1300 ? 0.0 : _WeaponLayerState.stock; k > 0; k -= 2) {
      canvas.drawImageRect(image, Rect.fromLTWH(w - edge, 0, edge, h),
          Rect.fromLTWH(w - edge + k, k * .75, edge, h), paint);
    }
    canvas.drawImage(image, Offset.zero, paint);
  }

  @override
  bool shouldRepaint(_Rifle old) => old.image != image;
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
