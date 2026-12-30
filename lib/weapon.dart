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

// the empty see-through part of every picture file is cut away to save memory. This is
// the part that was kept, as a share of the whole picture
const _kept = {
  'scar_fire': Rect.fromLTWH(385 / 954, 245 / 540, 505 / 954, 295 / 540),
  'scar_auto': Rect.fromLTWH(411 / 954, 226 / 540, 543 / 954, 314 / 540),
  'ads_in': Rect.fromLTWH(0 / 781, 44 / 512, 781 / 781, 468 / 512),
  'ads_fire': Rect.fromLTWH(35 / 781, 0 / 512, 725 / 781, 512 / 512),
  'scar_reload': Rect.fromLTWH(188 / 763, 181 / 432, 575 / 763, 251 / 432),
  'pistol_ads_in': Rect.fromLTWH(12 / 599, 87 / 366, 587 / 599, 279 / 366),
  'pistol_ads_fire': Rect.fromLTWH(0 / 599, 0 / 366, 498 / 599, 366 / 366),
  'pistol_shot': Rect.fromLTWH(299 / 861, 54 / 590, 562 / 861, 536 / 590),
  'pistol_reload': Rect.fromLTWH(0 / 728, 0 / 378, 651 / 728, 378 / 378),
  'scar_idle': Rect.fromLTWH(885 / 1908, 517 / 1080, 738 / 1908, 563 / 1080),
  'pistol_idle': Rect.fromLTWH(461 / 1324, 202 / 688, 722 / 1324, 486 / 688),
};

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
  // every moving picture is decoded before the match needs it, so no animation waits
  // for its pictures when it starts
  List<ui.Image> fireFrames = [], autoFrames = [];
  bool ready = false, reloadReady = false;
  // where each decoded picture belongs inside the whole picture
  final cuts = <ui.Image, Rect>{};
  // the SCAR at rest, a sharper picture than the ones that move
  ui.Image? still;
  ui.Image? fireFrame;
  // aiming through the sight: the way in, the way out and the firing, all from the video
  List<ui.Image> adsIn = [], adsFire = [];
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
  Duration get reloadStep => Duration(microseconds: rifle ? 83333 : 54000);
  late int ammo = magazine;
  // one more full magazine; after it only the ammunition store gives ammo
  int spare = 1;
  void tellNeed() => needAmmo.value = ammo == 0 && spare == 0;

  // the player reached the ammunition store
  void takeBox() {
    if (busy || !reloadReady) return; // the camera asks again in a moment
    HapticFeedback.heavyImpact();
    pickedUp.value++;
    pickup.play(AssetSource('sfx/pickup.wav'), ctx: mix).catchError((Object e) => debugPrint('sound: $e'));
    if (ammo == magazine) {
      setState(() => spare = 1);
      tellNeed();
    } else {
      spare = 2; // one goes into the weapon now
      reload();
    }
  }
  bool busy = false, flash = false;
  Timer? flashOff;
  // the short shake after a shot
  late final shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  // the dry click of an empty weapon, and the golden glow that asks for a reload
  final clickPlayer = AudioPlayer();
  final pickup = AudioPlayer();
  String? clickSound;
  late final glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  // the weapon: one animated picture inside pistol_ios.bin. Its first picture is the aiming pose,
  // so aiming and reloading have exactly the same colours and size
  List<ui.Image> weaponFrames = [], shotFrames = [];
  final sound = AudioPlayer();
  // several players take turns, so a new shot never cuts off the one before it
  final shotPlayers = List.generate(8, (_) => AudioPlayer());
  int nextPlayer = 0;
  // no player may take the audio focus, or it silences the ones still sounding
  static final mix =
      AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
  // the pistol: one shot for each press
  static const fastShot = Duration(milliseconds: 220);
  String? shotSound;
  ui.Image? frame;

  @override
  void initState() {
    super.initState();
    menuOpen.value = false;
    controls.load();
    needAmmo.value = false;
    resupply.addListener(takeBox);
    // let the sounds play over each other
    AudioPlayer.global.setAudioContext(mix);
    sound.setAudioContext(mix);
    clickPlayer.setAudioContext(mix);
    if (rifle) prepareScarShots();
    load();
    save('empty_click.wav', _click()).then((path) => clickSound = path);
  }

  Future<void> load() async {
    // the loading screen stays until shooting and aiming are ready. A file that fails
    // must not leave it there for ever
    try {
      await loadShooting();
    } catch (e) {
      debugPrint('weapon: $e');
    }
    if (!mounted) return free();
    setState(() => ready = true);
    // the reload is the largest, so it is made ready during the first shots
    try {
      weaponFrames = await decode('assets/weapons/${rifle ? 'scar' : 'pistol'}_reload.webp');
    } catch (e) {
      debugPrint('weapon: $e');
    }
    if (!mounted) return free();
    setState(() => reloadReady = true);
  }

  Future<void> loadShooting() async {
    final rest = (await decode('assets/weapons/${rifle ? 'scar' : 'pistol'}_idle.png')).first;
    if (!mounted) return rest.dispose();
    setState(() => still = frame = rest);
    if (rifle) {
      fireFrames = await decode('assets/weapons/scar_fire.webp');
      autoFrames = await decode('assets/weapons/scar_auto.webp');
      adsIn = await decode('assets/weapons/ads_in.webp');
      adsFire = await decode('assets/weapons/ads_fire.webp');
      await preload(sound, AssetSource('weapons/scar_reload.wav'));
    } else {
      shotFrames = await decode('assets/weapons/pistol_shot.webp');
      adsIn = await decode('assets/weapons/pistol_ads_in.webp');
      adsFire = await decode('assets/weapons/pistol_ads_fire.webp');
      // pistol_ios.bin holds the reload sound, then the shot sound, each after 4 bytes
      // giving its size
      final data = await rootBundle.load('assets/models/pistol_ios.bin');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      var at = 0;
      Uint8List part() {
        final size = data.getUint32(at, Endian.little);
        at += 4 + size;
        return Uint8List.sublistView(bytes, at - size, at);
      }

      final reloadSound = await save('pistol_reload.m4a', part());
      shotSound = await save('pistol_shot.m4a', part());
      await prepareShots();
      if (reloadSound != null) await preload(sound, DeviceFileSource(reloadSound));
    }
  }

  // a sound loaded before its first use starts without a wait
  Future<void> preload(AudioPlayer player, Source source) async {
    try {
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(source);
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  // all the pictures of one file
  Future<List<ui.Image>> decode(String asset) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    final part = _kept[asset.split('/').last.split('.').first];
    final pictures = <ui.Image>[];
    for (var i = 0; i < codec.frameCount; i++) {
      final picture = (await codec.getNextFrame()).image;
      if (part != null) cuts[picture] = part;
      pictures.add(picture);
    }
    codec.dispose();
    return pictures;
  }

  void free() {
    for (final picture in [
      ...fireFrames, ...autoFrames, ...adsIn, ...adsFire, ...weaponFrames, ...shotFrames
    ]) {
      picture.dispose();
    }
    fireFrames = autoFrames = adsIn = adsFire = weaponFrames = shotFrames = [];
    cuts.clear();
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

  void show(ui.Image? picture) {
    if (mounted) setState(() => frame = picture);
  }

  // plays the pictures once, 24 a second; a slow phone skips some instead of dragging
  Future<void> run(List<ui.Image> pictures, void Function(ui.Image) put,
      [Duration step = const Duration(microseconds: 41667)]) async {
    final clock = Stopwatch()..start();
    var last = -1;
    while (mounted) {
      final i = clock.elapsedMicroseconds ~/ step.inMicroseconds;
      if (i >= pictures.length) return;
      if (i != last) put(pictures[last = i]);
      final wait = step * (i + 1) - clock.elapsed;
      if (wait > Duration.zero) await Future.delayed(wait);
    }
  }

  // raises the sight to the eye, or lowers it: the same pictures backwards
  Future<void> aim(bool on) async {
    if (on == aimed) return;
    final pictures = on ? adsIn : adsIn.reversed.toList();
    if (pictures.isEmpty) return;
    if (on) scoped.value = true;
    await run(pictures, (picture) => setState(() => aimFrame = picture));
    if (!mounted) return;
    aimed = on;
    if (on) {
      setState(() => aimFrame = adsIn.last);
    } else {
      dropAim();
    }
  }

  void dropAim() {
    scoped.value = false;
    setState(() {
      aimFrame = null;
      aimed = false;
    });
  }

  Future<void> toggleAim() async {
    if (busy || !ready) return;
    busy = true;
    await aim(!aimed);
    busy = false;
  }

  // one bullet of the SCAR: its sound and its pictures. A press starts with the single
  // shot; while the button stays down the pictures are those of automatic fire
  Future<void> shot(bool first) async {
    final player = hipShots[nextShot++ % hipShots.length];
    final pictures = aimed ? adsFire : (first ? fireFrames : autoFrames);
    player.stop().then((_) => player.resume()).catchError((Object e) => debugPrint('sound: $e'));
    await run(pictures, (picture) => setState(() => fireFrame = picture));
  }

  // back to the resting picture
  void rest() => setState(() => fireFrame = null);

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
    if (busy || !ready) return;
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
      final sighted = !auto && aimed;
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
      tellNeed();
      if (auto) {
        // the kick and the flash are in the video, so the next shot comes when it ends
        await shot(fired == 1);
        if (!mounted) return;
        continue;
      }
      if (sighted) {
        await run(adsFire, (picture) => setState(() => fireFrame = picture));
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
      await run(shotFrames, show,
          Duration(microseconds: 130000 ~/ math.max(1, shotFrames.length)));
      show(still);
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
    if (ammo == 0 && spare > 0 && !reloading) {
      glow.repeat(reverse: true);
    } else {
      glow.stop();
    }
  }

  Future<void> reload() async {
    if (busy || !reloadReady || ammo == magazine) return;
    if (spare == 0) {
      HapticFeedback.selectionClick();
      play(clickPlayer, clickSound);
      return;
    }
    busy = true;
    // the weapon comes down from the eye before it is reloaded
    await aim(false);
    if (!mounted) return;
    setState(() => reloading = true);
    pulse();
    // loaded already, so it starts together with the first picture
    sound.stop().then((_) => sound.resume()).catchError((Object e) => debugPrint('sound: $e'));
    await run(weaponFrames, show, reloadStep);
    show(still);
    if (!mounted) return;
    busy = false;
    setState(() {
      reloading = false;
      ammo = magazine;
      spare--;
    });
    tellNeed();
    pulse();
  }

  @override
  void dispose() {
    scoped.value = false;
    resupply.removeListener(takeBox);
    pickup.dispose();
    flashOff?.cancel();
    shake.dispose();
    glow.dispose();
    clickPlayer.dispose();
    free();
    still?.dispose();
    sound.dispose();
    for (final player in hipShots) {
      player.dispose();
    }
    for (final player in shotPlayers) {
      player.dispose();
    }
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
                    fontSize: rifle ? 14 : 22,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.none,
                    shadows: const [Shadow(color: Colors.black, blurRadius: 4)])),
            Text('x$spare',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                    color: spare == 0 ? const Color(0xFFFF4040) : const Color(0xFFFFD36A),
                    fontSize: rifle ? 12 : 16,
                    fontWeight: FontWeight.w900,
                    decoration: TextDecoration.none,
                    shadows: const [Shadow(color: Colors.black, blurRadius: 4)])),
            const SizedBox(height: 3),
            AnimatedBuilder(
                animation: glow,
                child: CustomPaint(
                    size: rifle ? Size(16, magazine * 4.0 - 1) : Size(32, magazine * 8.0 - 2),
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
    final home = homeOf(name, screen);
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
  static const rifleScale = 1.15, rifleRight = .9, rifleDrop = .018;

  // where the tip of the barrel is, counted from the middle of the screen
  Offset tip(Size screen) => rifle
      ? Offset(rifleRight * screen.height, (.5 + rifleDrop - rifleScale) * screen.height) +
          Offset(muzzle.dx - videoW, muzzle.dy) * (screen.height * rifleScale / videoH)
      : const Offset((893 - 785) / 941, (515 + drop - 477) / 941) * screen.height;

  // the place of a cut picture, when the whole picture would fill this one
  Rect place(Rect whole, ui.Image? picture) {
    final part = cuts[picture] ?? const Rect.fromLTWH(0, 0, 1, 1);
    return Rect.fromLTWH(whole.left + part.left * whole.width, whole.top + part.top * whole.height,
        part.width * whole.width, part.height * whole.height);
  }

  Widget scar(Size screen) {
    // behind the sight the pictures are placed around the middle of the screen
    if (aimFrame != null) {
      final u = screen.height / 720;
      return Positioned.fromRect(
          rect: place(
              Rect.fromLTWH(screen.width / 2 + (70 - 640) * u, 37 * u, 1041 * u, 683 * u),
              fireFrame ?? aimFrame),
          child: IgnorePointer(
              child: RawImage(
                  image: fireFrame ?? aimFrame,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.low)));
    }
    final u = screen.height * rifleScale / videoH;
    final image = fireFrame ?? frame;
    return Positioned.fromRect(
        rect: place(
            Rect.fromLTWH(
                screen.width / 2 + rifleRight * screen.height - (videoW - cutLeft) * u,
                screen.height * (1 + rifleDrop) - videoH * u,
                (videoW - cutLeft + 26) * u,
                videoH * u),
            image),
        child: IgnorePointer(
            child: image == null
                ? const SizedBox.shrink()
                : RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.high)));
  }

  // the pistol's aiming video is the whole 1888 x 864 screen; only the part with the
  // hands is kept, and it sits at the same place
  Widget sights(Size screen) {
    final u = screen.height / 540;
    return Positioned.fromRect(
        rect: place(
            Rect.fromLTWH(screen.width / 2 + (279 - 1180 / 2) * u, 174 * u, 599 * u, 366 * u),
            fireFrame ?? aimFrame),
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
    final part = cuts[frame] ?? const Rect.fromLTWH(0, 0, 1, 1);
    final extra = frame == null
        ? 0.0
        : ((frame!.height / part.height) * 1324 / (frame!.width / part.width) - 688).round() *
            scale;
    Widget picture = RawImage(image: frame, fit: BoxFit.fill);
    if (flash) {
      // warm light from the muzzle, only on the pixels of the pistol and gloves
      picture = ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (box) => ui.Gradient.radial(
              Offset((893 - 247.3 - part.left * 1203.6) * u,
                  (520 - 315.5 + extra - part.top * (625.5 + extra)) * u),
              300 * u,
              const [Color(0x55FFD58A), Color(0x28FF9A30), Color(0x00FF7A00)],
              const [0, .45, 1]),
          child: picture);
    }
    return Positioned.fromRect(
        rect: place(
            Rect.fromLTWH(
                screen.width / 2 + (247.3 - 785) * u,
                screen.height / 2 + (315.5 + drop - extra - 477) * u,
                1203.6 * u,
                (625.5 + extra) * u),
            frame),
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
            child: IgnorePointer(
                child: Text(
                    spare == 0
                        ? tr('نفدت الذخيرة! اذهب إلى مخزن الذخيرة', 'No ammo! Go to the ammo store')
                        : 'NO AMMO',
                    textAlign: TextAlign.center,
                    textDirection: spare == 0 && settings.rtl ? TextDirection.rtl : TextDirection.ltr,
                    style: const TextStyle(
                        color: Color(0xFFFF2A1F),
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .5,
                        decoration: TextDecoration.none,
                        shadows: [Shadow(color: Color(0xCC000000), blurRadius: 2, offset: Offset(0, 1))])))),
      // shown for the moment the weapon needs to get ready
      if (!ready)
        Positioned.fill(
            child: AbsorbPointer(
                child: ColoredBox(
                    color: const Color(0xF20B0F1A),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const CircularProgressIndicator(color: Color(0xFF27D9FF)),
                      const SizedBox(height: 16),
                      Text(tr('جارٍ تجهيز السلاح', 'Getting the weapon ready'),
                          textDirection:
                              tr('ar', 'en') == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              decoration: TextDecoration.none)),
                    ])))),
    ]);
  }
}

Widget aimButton(VoidCallback onTap, bool aimed) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: CustomPaint(size: const Size(56, 56), painter: _Scope(aimed)));

// a simple scope: a ring, four short lines and a red dot; blue while aiming
class _Scope extends CustomPainter {
  const _Scope(this.aimed);
  final bool aimed;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0x55000000));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = aimed ? const Color(0xFF27D9FF) : Colors.white;
    canvas.drawCircle(c, r * .58, line);
    for (final way in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
      canvas.drawLine(c + way * (r * .34), c + way * (r * .8), line);
    }
    canvas.drawCircle(c, 3, Paint()..color = const Color(0xFFFF3B30));
  }

  @override
  bool shouldRepaint(_Scope old) => old.aimed != aimed;
}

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
    // drawn 16 wide, then made as big as the space given
    final k = size.width / 16;
    canvas.scale(k);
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
      canvas.drawRect(Rect.fromLTWH(6.5, y, 9.5, 3), paint);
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
