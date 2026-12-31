import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:material_ui/material_ui.dart';
import 'ammo_store.dart';
import 'zoom.dart';
import 'battle.dart';
import 'damage.dart';
import 'people.dart';
import 'health_bar.dart';
import 'link.dart';
import 'reid.dart';
import 'reid_crop.dart';
import 'settings.dart';
import 'target_lock.dart';
import 'weapon.dart';
import 'xp.dart';

// how often the camera picture is read, by graphics quality
int get _every => settings.quality == 'منخفضة' ? 250 : settings.quality == 'متوسطة' ? 170 : 110;

ResolutionPreset get cameraQuality => settings.quality == 'منخفضة'
    ? ResolutionPreset.low
    : settings.quality == 'متوسطة'
        ? ResolutionPreset.medium
        : ResolutionPreset.high;

// the colours of the shirt, and of the trousers when a knee is in view
Outfit? _lookOf(CameraImage image, int turn, Map<String, Point<double>> points) {
  final ls = points['leftShoulder'], rs = points['rightShoulder'];
  if (ls == null || rs == null) return null;
  final down = Point(0.0, max(ls.distanceTo(rs), 20.0) * 1.3);
  final lh = points['leftHip'] ?? ls + down, rh = points['rightHip'] ?? rs + down;
  final bytes = image.planes.first.bytes, row = image.planes.first.bytesPerRow;
  final w = image.width, h = image.height;
  void read(Look look, Point<double> p) {
      // back from the upright picture to the way the sensor stored it
      var x = p.x.round(), y = p.y.round();
      if (turn == 90) (x, y) = (y, h - 1 - x);
      if (turn == 180) (x, y) = (w - 1 - x, h - 1 - y);
      if (turn == 270) (x, y) = (w - 1 - y, x);
      if (x < 0 || y < 0 || x >= w || y >= h) return;
      if (Platform.isAndroid) {
        final c = h * row + (y ~/ 2) * row + (x & ~1);
        if (c + 1 >= bytes.length) return;
        addPixel(look, bytes[y * row + x], bytes[c + 1], bytes[c]);
      } else {
        final at = y * row + x * 4;
        final blue = bytes[at], green = bytes[at + 1], red = bytes[at + 2];
        addPixel(
            look,
            (.299 * red + .587 * green + .114 * blue).round(),
            (128 - .169 * red - .331 * green + .5 * blue).round(),
            (128 + .5 * red - .419 * green - .081 * blue).round());
      }
  }

  Look? done(Look look, int least) =>
      look.fold(0.0, (a, b) => a + b) < least ? null : shares(look);

  final top = List.filled(lookSize, 0.0), legs = List.filled(lookSize, 0.0);
  final wide = max(ls.distanceTo(rs), 20.0);
  for (var i = 0; i < 12; i++) {
    for (var j = 0; j < 12; j++) {
      final a = .2 + i * .6 / 11, b = .15 + j * .7 / 11;
      final from = ls + (rs - ls) * a, to = lh + (rh - lh) * a;
      read(top, from + (to - from) * b);
    }
  }
  for (final side in ['left', 'right']) {
    final hip = points['${side}Hip'], knee = points['${side}Knee'];
    if (hip == null || knee == null) continue;
    for (var i = 0; i < 12; i++) {
      for (var j = -2; j <= 2; j++) {
        read(legs, hip + (knee - hip) * (.25 + i * .6 / 11) + Point(j * wide * .04, 0.0));
      }
    }
  }
  final shirt = done(top, 40);
  return shirt == null ? null : Outfit(shirt, done(legs, 30));
}

/// Over the camera in a match: scans each opponent once, knows them again by their
/// clothes, and sends the damage of a hit to that player's phone.
class TargetLayer extends StatefulWidget {
  const TargetLayer(this.camera, {super.key, this.link, this.battle, this.onOut});
  final CameraController camera;
  final MatchLink? link; // null when trying the match alone
  final Battle? battle;
  final void Function(String id)? onOut; // an opponent died or left
  @override
  State<TargetLayer> createState() => _TargetLayerState();
}

class _TargetLayerState extends State<TargetLayer> {
  // the more exact body model on high quality
  final detector = PoseDetector(
      options: PoseDetectorOptions(
          mode: PoseDetectionMode.stream,
          model: _every == 110 ? PoseDetectionModel.accurate : PoseDetectionModel.base));
  final targets = Targets();
  // the hit sound, for every weapon; a few players so quick hits overlap
  final bangs = List.generate(3, (_) => AudioPlayer());
  int bang = 0;
  // every person in the picture, and the last answer of it
  People? people;
  List<Person> persons = const [];
  int searched = -10000;
  // a second, single-picture pose detector for one cut-out person
  final middle = PoseDetector(
      options: PoseDetectorOptions(
          mode: PoseDetectionMode.single, model: PoseDetectionModel.base));
  List<double>? before; // the last small picture, to tell walking forward from back
  final clock = Stopwatch()..start();
  // not null while a shot would land: the damage numbers show only then
  final onTarget = ValueNotifier<String?>(null);
  final pending = <String, int>{}; // damage not sent yet
  final queue = Shots(); // shots waiting for the next picture
  Timer? sending, hiding;
  double spent = 0; // milliseconds one picture takes on this phone
  String notice = '';
  Color noticeColor = Colors.white;
  Size screen = Size.zero;
  Reid? reid; // null until loaded, or when it cannot run
  bool dim = false, dark = false; // dark: the warning is shown
  int? dimSince;
  int checked = 0;
  bool working = false, closed = false, broken = false;

  int get now => clock.elapsedMilliseconds;
  Point<double> get aim => Point(screen.width / 2, screen.height / 2);
  Map<String, String> get opponents =>
      widget.link?.opponents() ?? {'test': tr('هدف تجريبي', 'Test target')};

  @override
  void initState() {
    super.initState();
    shots.addListener(shot);
    // plays along with the weapon sounds instead of stopping them
    final mix = AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
    for (final p in bangs) {
      p.setAudioContext(mix).catchError((Object _) {});
    }
    widget.link?.listener = message;
    People.load().then((model) {
      if (mounted) people = model;
    });
    Reid.load().then((model) {
      if (!mounted) return;
      reid = model;
      if (model == null) {
        say(tr('النموذج الجديد لم يعمل، التعرف بالألوان فقط', 'New model failed. Colours only'),
            Colors.orangeAccent, 5);
      }
    });
    widget.camera.startImageStream(look).catchError((Object _) {
      if (mounted) setState(() => broken = true);
    });
  }

  void say(String text, Color color, [int seconds = 2]) {
    hiding?.cancel();
    setState(() {
      notice = text;
      noticeColor = color;
    });
    hiding = Timer(Duration(seconds: seconds), () => setState(() => notice = ''));
  }

  void message(String event, Map<String, dynamic> data) {
    final link = widget.link!, battle = widget.battle!;
    if (!mounted) return;
    if (event == 'out') {
      widget.onOut?.call(data['from'] as String);
      return;
    }
    if (data['to'] != link.me) return;
    final from = data['from'] as String, number = data['n'];
    var amount = data['amount'] as int;
    final name = link.opponents()[from] ?? '';
    if (event == 'hit') {
      if (playerHealth.value == 0 || amount <= 0 || !battle.fresh(from, number)) return;
      final before = playerHealth.value;
      damagePlayer(amount);
      // only what was really taken counts for the shooter
      amount = before - playerHealth.value;
      HapticFeedback.heavyImpact();
      link.send('took', {
        'to': from,
        'from': link.me,
        'amount': amount,
        'n': number,
        'dead': playerHealth.value == 0
      });
    } else if (event == 'took') {
      amount = battle.confirmed(from, number, amount);
      if (amount == 0) return;
      xp.add(amount);
      if (data['dead'] == true) say('${tr('هزمت', 'You defeated')} $name', Colors.greenAccent);
    }
  }

  // shots of an automatic weapon are added up, a few messages a second
  void flush() {
    if (pending.isEmpty) {
      sending = null;
      return;
    }
    final link = widget.link!;
    pending.forEach((to, amount) => link.send('hit',
        {'to': to, 'from': link.me, 'amount': amount, 'n': widget.battle!.hit(to, amount)}));
    pending.clear();
    // the first hit leaves at once; those that follow it closely go together
    sending = Timer(const Duration(milliseconds: 150), flush);
  }

  Future<void> look(CameraImage image) async {
    if (working || closed || menuOpen.value || screen == Size.zero || now - checked < _every) return;
    working = true;
    checked = now;
    final taken = checked;
    try {
      final c = widget.camera;
      final held = (c.value.lockedCaptureOrientation ?? c.value.deviceOrientation) == DeviceOrientation.landscapeRight ? 270 : 90;
      final turn = Platform.isAndroid ? (c.description.sensorOrientation - held + 360) % 360 : 0;
      final size = Size(image.width.toDouble(), image.height.toDouble());
      final input = InputImage.fromBytes(
          bytes: image.planes.first.bytes,
          metadata: InputImageMetadata(
              size: size,
              rotation: InputImageRotationValue.fromRawValue(turn)!,
              format: Platform.isAndroid ? InputImageFormat.nv21 : InputImageFormat.bgra8888,
              bytesPerRow: image.planes.first.bytesPerRow));
      final poses = await detector.processImage(input);
      if (!mounted || closed) return;
      if (needAmmo.value) {
        final plane = image.planes.first;
        final small = shrink(plane.bytes, plane.bytesPerRow, image.width, image.height,
            Platform.isAndroid ? 1 : 4);
        if (before != null) growth.add(zoom(before!, small));
        before = small;
      } else {
        before = null;
      }
      // the camera picture covers the screen; move each point onto it
      final picture = turn == 90 || turn == 270 ? size.flipped : size;
      final s = max(screen.width / picture.width, screen.height / picture.height);
      Point<double> onto(Point<double> p) => Point((p.x - picture.width / 2) * s + screen.width / 2,
          (p.y - picture.height / 2) * s + screen.height / 2);
      var pose = poses.isEmpty ? null : poses.first;
      var shift = 0.0;
      Map<String, Point<double>> read(double sure) => {
            if (pose != null)
              for (final p in pose!.landmarks.values)
                if (p.likelihood > sure) p.type.name: Point(p.x + shift, p.y)
          };
      bool aimed() => inFrame(read(.4).map((k, p) => MapEntry(k, onto(p))), aim);
      // nobody under the aim: find all the persons and read the body of the one there
      if (!aimed()) {
        final plane = image.planes.first;
        final finder = people;
        if (finder != null && now - searched >= 500) {
          try {
            persons = await finder.find(image, turn);
          } catch (_) {
            people = null;
            persons = const [];
          }
          searched = now;
          if (!mounted || closed) return;
        }
        // the aim as a share of the upright picture
        final x = ((aim.x - screen.width / 2) / s + picture.width / 2) / picture.width;
        final y = ((aim.y - screen.height / 2) / s + picture.height / 2) / picture.height;
        final person = personAt(persons, x, y);
        // without the second model, the middle of the picture is tried as before
        if (person != null || (people == null && pose != null)) {
          final strip = middleStrip(
              plane.bytes,
              plane.bytesPerRow,
              image.width,
              image.height,
              turn,
              Platform.isAndroid,
              person == null ? .5 : (person.right - person.left + .1).clamp(.25, 1.0),
              person == null ? .5 : (person.left + person.right) / 2);
          final again = await middle.processImage(InputImage.fromBytes(
              bytes: strip.bytes,
              metadata: InputImageMetadata(
                  size: Size(strip.width.toDouble(), strip.height.toDouble()),
                  rotation: InputImageRotationValue.fromRawValue(turn)!,
                  format: Platform.isAndroid ? InputImageFormat.nv21 : InputImageFormat.bgra8888,
                  bytesPerRow: Platform.isAndroid ? strip.width : strip.width * 4)));
          if (!mounted || closed) return;
          if (again.isNotEmpty) {
            final first = pose, firstShift = shift;
            pose = again.first;
            shift = strip.left.toDouble();
            if (!aimed()) {
              pose = first;
              shift = firstShift;
            }
          }
        }
      }
      final points = read(.6);
      final found = points.map((k, p) => MapEntry(k, onto(p)));
      // for shots only, less certain points count too: old phones often doubt the limbs
      final limbs = read(.4).map((k, p) => MapEntry(k, onto(p)));
      final plane = image.planes.first;
      final light = brightness(
          plane.bytes, plane.bytesPerRow, image.width, image.height, Platform.isAndroid);
      // two limits, so the warning does not flicker
      dim = light < (dim ? 70 : 55);
      // shown only after seven seconds of low light without a break
      dimSince = dim ? dimSince ?? now : null;
      dark = dimSince != null && now - dimSince! >= 7000;
      final colours = _lookOf(image, turn, points);
      final back = targets.backFor != null;
      final whole = wholeBody(found, Point(screen.width, screen.height), head: !back);
      final model = reid;
      // the second model is heavy: asked while nobody is locked, then once in a while
      if (model != null && colours != null && whole && (back || targets.needsCheck(now))) {
        try {
          colours.person = await model.describe(image, turn, points.values);
        } catch (_) {
          reid = null;
          if (mounted) {
            say(tr('توقف النموذج الجديد، التعرف بالألوان فقط', 'New model stopped. Colours only'),
                Colors.orangeAccent, 5);
          }
        }
        if (!mounted || closed) return;
      }
      String? scanned;
      setState(() =>
          scanned = targets.update(found, colours, aim, opponents.keys, now,
          whole: whole, shot: limbs, taken: taken));
      if (scanned != null) {
        if (back && targets.backFor == null) {
          HapticFeedback.heavyImpact();
          say('${tr('تم مسح الظهر', 'Back scanned')}  ${opponents[scanned] ?? ''}',
              Colors.cyanAccent);
        } else {
          identified(scanned!);
        }
      }
      warnIfAlike();
      // judged on the picture itself, the moment it is read
      queue.confirm(targets.under(aim, taken), taken).forEach(hit);
      onTarget.value = targets.under(aim, now);
    } catch (_) {
      // one bad picture is skipped; the next one is tried
    } finally {
      working = false;
      // a slow phone is given a little longer, within limits
      spent = spent == 0 ? (now - taken).toDouble() : spent * .8 + (now - taken) * .2;
      targets.fresh = (spent * 1.8).round().clamp(400, 900);
      queue.window = (spent * 2.2).round().clamp(600, 1100);
    }
  }

  void identified(String id) {
    HapticFeedback.heavyImpact();
    say('${tr('تم تحديد الهدف', 'Target identified')}  ${opponents[id] ?? ''}', Colors.cyanAccent);
  }

  void shot() {
    final id = targets.under(aim, now);
    if (id == null) return;
    // the head takes double; the number on the screen reads the same flag
    shots.head = targets.headShot(aim, now);
    queue.fire(id, shots.head ? shots.damage * 2 : shots.damage, now);
  }

  // a shot that the next picture agreed with
  void hit(String id, int amount) {
    HapticFeedback.mediumImpact();
    hitMark.value++;
    final p = bangs[bang++ % bangs.length];
    p.stop().then((_) => p.play(AssetSource('sfx/hit.mp3'))).catchError((Object _) {});
    if (widget.link == null) return;
    pending[id] = (pending[id] ?? 0) + amount;
    if (sending == null) flush();
  }

  void warnIfAlike() {
    if (!targets.clash) return;
    targets.clash = false;
    onTarget.value = null;
    say(
        tr('الملابس متشابهة جداً! البسوا لوناً مختلفاً ثم أعيدوا المسح',
            'Clothes too alike! Wear a different colour and scan again'),
        Colors.orangeAccent,
        6);
  }

  // after the front, each player's back can be scanned too
  Widget backs() => Wrap(spacing: 12, children: [
        for (final p in opponents.entries)
          if (targets.saved[p.key] != null && targets.saved[p.key]!.back == null)
            GestureDetector(
                onTap: () => setState(
                    () => targets.scanBack(targets.backFor == p.key ? null : p.key)),
                child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        border: Border.all(color: Colors.cyanAccent, width: 1.5),
                        borderRadius: BorderRadius.circular(12)),
                    child: label(
                        targets.backFor == p.key
                            ? tr('صوّب على ظهره… (إلغاء)', 'Aim at the back… (cancel)')
                            : '${tr('أدار ظهره؟ امسحه', 'Turned around? Scan')}  ${p.value}',
                        Colors.white,
                        14))),
      ]);

  // offered when a recognised person may be another player dressed the same
  Widget another() => GestureDetector(
      onTap: () {
        setState(targets.notThem);
        warnIfAlike();
      },
      child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
              color: const Color(0x99000000),
              border: Border.all(color: Colors.orangeAccent, width: 1.5),
              borderRadius: BorderRadius.circular(12)),
          child: label(tr('هذا لاعب آخر', 'This is another player'), Colors.white, 14)));

  @override
  void dispose() {
    closed = true;
    shots.removeListener(shot);
    for (final p in bangs) {
      p.dispose();
    }
    widget.link?.listener = null;
    sending?.cancel();
    hiding?.cancel();
    detector.close();
    middle.close();
    onTarget.dispose();
    super.dispose();
  }

  Widget label(String text, Color color, [double size = 18]) => Text(text,
      style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w900,
          decoration: TextDecoration.none,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)]));

  // with two opponents, the shooter says which one was just scanned
  Widget who() => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final p in opponents.entries)
          if (!targets.saved.containsKey(p.key))
            GestureDetector(
                onTap: () {
                  var kept = false;
                  setState(() => kept = targets.name(p.key));
                  if (kept) identified(p.key);
                  warnIfAlike();
                },
                child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        border: Border.all(color: Colors.cyanAccent, width: 2),
                        borderRadius: BorderRadius.circular(14)),
                    child: label(p.value, Colors.white))),
      ]);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        screen = box.biggest;
        return Stack(fit: StackFit.expand, children: [
          if (targets.scan > 0 && targets.visible(now))
            IgnorePointer(child: CustomPaint(painter: _Frame(targets.body, targets.scan))),
          Positioned(
              left: 0,
              right: 0,
              top: screen.height * .2,
              child: IgnorePointer(
                  child: Center(
                      child: broken
                          ? label(tr('تعذر تشغيل التعرف', 'Recognition unavailable'), Colors.white)
                          : targets.scan > 0
                              ? label('${tr('جارٍ المسح', 'Scanning')} ${(targets.scan * 100).round()}%',
                                  Colors.cyanAccent)
                              : label(notice, noticeColor, 22)))),
          if (targets.waiting != null)
            Positioned(left: 0, right: 0, top: screen.height * .28, child: Center(child: who())),
          AmmoStore(
              landscapeLeft: () =>
                  (widget.camera.value.lockedCaptureOrientation ??
                      widget.camera.value.deviceOrientation) !=
                  DeviceOrientation.landscapeRight),
          IgnorePointer(child: DamageNumbers(onTarget)),
          // small, top left, under the pause button and the XP
          if (dark)
            Positioned(
                left: 12,
                top: 96,
                child: SafeArea(
                    left: false,
                    child: IgnorePointer(
                        child: label(tr('الإضاءة ضعيفة', 'Low light'), Colors.amberAccent, 12)))),
          // under the aiming circle, in the middle of the screen
          Positioned(
              left: 0,
              right: 0,
              top: screen.height * .58,
              child: IgnorePointer(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (targets.partial)
                  label(
                      tr('يجب أن يكون الهدف واقفاً وتظهر جميع أجزاء جسمه',
                          'The target must stand with the whole body in view'),
                      Colors.orangeAccent,
                      17),
              ]))),
          Positioned(left: 0, right: 0, bottom: screen.height * .05, child: Center(child: backs())),
          if (targets.current != null && opponents.keys.any((k) => !targets.saved.containsKey(k)))
            Positioned(left: 0, right: 0, top: screen.height * .12, child: Center(child: another())),
        ]);
      });
}

// Four corners around the body and a line sweeping down it, only while scanning.
class _Frame extends CustomPainter {
  _Frame(this.body, this.scan);
  final Body body;
  final double scan;

  @override
  void paint(Canvas canvas, Size size) {
    if (body.isEmpty) return;
    var box = Rect.fromCircle(center: Offset(body.values.first.x, body.values.first.y), radius: 1);
    for (final p in body.values) {
      box = box.expandToInclude(Rect.fromLTWH(p.x, p.y, 0, 0));
    }
    box = box.inflate(18);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = const Color(0xFF18FFFF);
    final c = min(box.shortestSide * .25, 26.0);
    for (final (corner, x, y) in [
      (box.topLeft, c, c),
      (box.topRight, -c, c),
      (box.bottomLeft, c, -c),
      (box.bottomRight, -c, -c),
    ]) {
      canvas.drawLine(corner, corner + Offset(x, 0), paint);
      canvas.drawLine(corner, corner + Offset(0, y), paint);
    }
    // the sweep is left out on low quality
    if (settings.quality != 'منخفضة') {
      final y = box.top + box.height * ((scan * 2) % 1);
      canvas.drawLine(Offset(box.left, y), Offset(box.right, y), paint);
    }
  }

  @override
  bool shouldRepaint(_Frame old) => old.body != body || old.scan != scan;
}
