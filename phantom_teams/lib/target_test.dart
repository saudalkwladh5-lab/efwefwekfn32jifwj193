import 'dart:io';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:material_ui/material_ui.dart';
import 'health_bar.dart';

/// test mode: any person the camera sees can be hit. Nothing is saved or sent.
class TargetTest extends StatefulWidget {
  const TargetTest({super.key});
  @override
  State<TargetTest> createState() => _TargetState();
}

class _TargetState extends State<TargetTest> {
  final detector = PoseDetector(options: PoseDetectorOptions(mode: PoseDetectionMode.stream));
  CameraController? camera;
  Map<PoseLandmarkType, Offset> body = {}; // points in the upright picture
  Size picture = Size.zero;
  DateTime seen = DateTime(0), shot = DateTime(0), checked = DateTime(0);
  int hp = 100;
  bool working = false, closed = false;
  String message = '';

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      final all = await availableCameras();
      final back = all.firstWhere((c) => c.lensDirection == CameraLensDirection.back);
      final c = CameraController(back, ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888);
      await c.initialize();
      if (closed) return c.dispose();
      setState(() => camera = c);
      await c.startImageStream(look);
    } catch (e) {
      if (mounted) setState(() => message = 'تعذر تشغيل الكاميرا: $e');
    }
  }

  // one picture at a time, at most about 7 a second, to stay light on old phones
  Future<void> look(CameraImage image) async {
    if (working || closed || DateTime.now().difference(checked).inMilliseconds < 140) return;
    working = true;
    checked = DateTime.now();
    try {
      final c = camera!;
      final held = c.value.deviceOrientation == DeviceOrientation.landscapeRight ? 270 : 90;
      final turn = Platform.isAndroid ? (c.description.sensorOrientation - held + 360) % 360 : 0;
      final size = Size(image.width.toDouble(), image.height.toDouble());
      final poses = await detector.processImage(InputImage.fromBytes(
          bytes: image.planes.first.bytes,
          metadata: InputImageMetadata(
              size: size,
              rotation: InputImageRotationValue.fromRawValue(turn)!,
              format: Platform.isAndroid ? InputImageFormat.nv21 : InputImageFormat.bgra8888,
              bytesPerRow: image.planes.first.bytesPerRow)));
      if (!mounted) return;
      setState(() {
        picture = turn == 90 || turn == 270 ? size.flipped : size;
        body = {
          if (poses.isNotEmpty)
            for (final p in poses.first.landmarks.values)
              if (p.likelihood > 0.6) p.type: Offset(p.x, p.y)
        };
        if (body.isNotEmpty) seen = checked;
      });
    } catch (e) {
      if (mounted) setState(() => message = 'خطأ في الاكتشاف: $e');
    } finally {
      working = false;
    }
  }

  /// the camera picture covers the screen; this moves a picture point onto it
  Offset onScreen(Offset p, Size screen) {
    final s = max(screen.width / picture.width, screen.height / picture.height);
    return (p - picture.center(Offset.zero)) * s + screen.center(Offset.zero);
  }

  /// true only when the middle of the screen is on the body itself
  bool aimed(Size screen) {
    if (picture == Size.zero || DateTime.now().difference(seen).inMilliseconds > 400) return false;
    Offset? at(PoseLandmarkType t) => body[t] == null ? null : onScreen(body[t]!, screen);
    final aim = screen.center(Offset.zero);
    final ls = at(PoseLandmarkType.leftShoulder), rs = at(PoseLandmarkType.rightShoulder);
    if (ls == null || rs == null) return false;
    final width = max((ls - rs).distance, 30.0);
    final head = at(PoseLandmarkType.nose);
    if (head != null && (aim - head).distance < width * .4) return true;
    bool near(Offset? a, Offset? b, double r) {
      if (a == null || b == null) return false;
      final d = b - a;
      final t = d.distanceSquared == 0
          ? 0.0
          : (((aim - a).dx * d.dx + (aim - a).dy * d.dy) / d.distanceSquared).clamp(0.0, 1.0);
      return (aim - (a + d * t)).distance < r;
    }

    final lh = at(PoseLandmarkType.leftHip), rh = at(PoseLandmarkType.rightHip);
    // chest and stomach
    final down = lh != null && rh != null ? (lh + rh) / 2 : (ls + rs) / 2 + Offset(0, width);
    if (near((ls + rs) / 2, down, width * .55)) return true;
    const limbs = [
      (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow),
      (PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist),
      (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow),
      (PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist),
      (PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee),
      (PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle),
      (PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee),
      (PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle),
    ];
    return limbs.any((l) => near(at(l.$1), at(l.$2), width * .18));
  }

  void fire(Size screen) {
    final now = DateTime.now();
    if (hp == 0 || now.difference(shot).inMilliseconds < 220) return;
    shot = now;
    final hit = aimed(screen);
    if (hit) HapticFeedback.mediumImpact();
    setState(() {
      if (hit) hp = max(hp - 20, 0);
      message = hit ? (hp == 0 ? 'مهزوم' : 'إصابة') : 'لم تصب';
    });
  }

  @override
  void dispose() {
    closed = true;
    camera?.dispose();
    detector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final c = camera;
    final top = body[PoseLandmarkType.nose] ?? body[PoseLandmarkType.leftShoulder];
    final visible = top != null && DateTime.now().difference(seen).inMilliseconds < 400;
    final head = visible ? onScreen(top, screen) : Offset.zero;
    const white = TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: [
        if (c != null)
          FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                  width: c.value.previewSize!.width,
                  height: c.value.previewSize!.height,
                  child: CameraPreview(c))),
        if (visible)
          Positioned(
              left: head.dx - 80,
              top: max(head.dy - 80, 8),
              width: 160,
              child: Center(child: FittedBox(child: HpBar(hp, maxHp: 100)))),
        const Center(child: Icon(Icons.add, color: Colors.white, size: 40)),
        Positioned(top: 12, left: 12, child: IconButton.filled(
            onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back))),
        Positioned(top: 20, left: 0, right: 0, child: Center(child: Text(message, style: white))),
        Positioned(
            bottom: 24,
            right: 32,
            child: GestureDetector(
                onTapDown: (_) => fire(screen),
                child: const CircleAvatar(
                    radius: 46,
                    backgroundColor: Color(0xCCD9342B),
                    child: Icon(Icons.gps_fixed, color: Colors.white, size: 40)))),
        Positioned(
            bottom: 24,
            left: 32,
            child: FilledButton(
                onPressed: () => setState(() => hp = 100), child: const Text('إعادة الصحة'))),
      ]),
    );
  }
}
