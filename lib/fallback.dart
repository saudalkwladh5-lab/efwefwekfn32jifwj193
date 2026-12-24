import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'aim.dart';
import 'ar_test.dart';
import 'flow.dart';
import 'settings.dart';
import 'weapon.dart';

// camera picture + the same drones, turned by the phone's motion sensors
class SensorTest extends StatefulWidget {
  const SensorTest({super.key});
  @override
  State<SensorTest> createState() => _SensorTestState();
}

class _SensorTestState extends State<SensorTest>
    with SingleTickerProviderStateMixin {
  CameraController? camera;
  MethodChannel? models;
  Ticker? ticker;
  Duration last = Duration.zero;
  double time = 0;
  String message = '';
  final player = Vector3(0, 0, 2.2);
  Uint8List? previous;
  int previousAt = 0;
  final watch = Stopwatch()..start();
  final sight = Aim();
  Timer? aiming;

  @override
  void initState() {
    super.initState();
    openCamera();
  }

  Future<void> openCamera() async {
    try {
      final all = await availableCameras();
      final back = all.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => all.first);
      final controller = CameraController(back, ResolutionPreset.high,
          enableAudio: false);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => camera = controller);
      await controller.startImageStream(look);
    } catch (_) {
      if (mounted) setState(() => message = tr('تعذر تشغيل الكاميرا', 'Could not start the camera'));
    }
  }

  // ten times a second: did the view come closer or move away?
  void look(CameraImage image) {
    final now = watch.elapsedMilliseconds;
    if (now - previousAt < 100) return;
    final plane = image.planes.first;
    final small = Uint8List(flowWidth * flowHeight);
    for (var y = 0; y < flowHeight; y++) {
      final row = (y * image.height ~/ flowHeight) * plane.bytesPerRow;
      for (var x = 0; x < flowWidth; x++) {
        final at = row + (x * image.width ~/ flowWidth) * (plane.bytesPerPixel ?? 1);
        small[y * flowWidth + x] = (plane.bytes[at] +
                plane.bytes[at + 1] +
                plane.bytes[at + plane.bytesPerRow] +
                plane.bytes[at + plane.bytesPerRow + 1]) ~/
            4;
      }
    }
    final before = previous;
    if (before != null && now - previousAt < 300) {
      final zoom = zoomBetween(before, small);
      if (zoom != null) models?.invokeMethod('zoom', {'k': zoom});
    }
    previous = small;
    previousAt = now;
  }

  Future<void> created(int id) async {
    final channel = MethodChannel('phantom_sensor_$id');
    for (final d in squad) {
      await channel.invokeMethod('add',
          {'name': d.file, 'asset': 'assets/models/drone_${d.file}.glb'});
    }
    if (!mounted) return;
    models = channel;
    ticker = createTicker(animate)..start();
    aiming = Timer.periodic(const Duration(milliseconds: 100), (_) => aim());
  }

  Future<void> aim() async {
    final v = await models?.invokeMethod<Float64List>('aim', {'name': ''});
    if (!mounted || v == null) return;
    sight.update(
        Vector3(v[0], v[1], v[2]),
        Vector3(v[3], v[4], v[5]),
        {for (final d in squad) d.file: pose(d, time, player).getTranslation()});
  }

  void animate(Duration elapsed) {
    final dt = (elapsed - last).inMicroseconds / 1e6;
    last = elapsed;
    time += min(dt, 0.05);
    for (final d in squad) {
      models?.invokeMethod(
          'move', {'name': d.file, 'm': pose(d, time, player).storage});
    }
  }

  @override
  void dispose() {
    ticker?.dispose();
    aiming?.cancel();
    sight.dispose();
    camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preview = camera;
    return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          if (preview != null) ...[
            FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                    width: preview.value.previewSize!.width,
                    height: preview.value.previewSize!.height,
                    child: CameraPreview(preview))),
            AndroidView(
                viewType: 'phantom_sensor_view',
                onPlatformViewCreated: created),
          ],
          if (preview != null) const WeaponLayer(),
          if (preview != null) AimOverlay(sight),
          if (message.isNotEmpty)
            Center(
                child: Text(message,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Colors.white))),
        ]));
  }
}
