import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;
import 'ar_test.dart';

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
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تشغيل الكاميرا');
    }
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
          if (message.isNotEmpty)
            Center(
                child: Text(message,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Colors.white))),
        ]));
  }
}
