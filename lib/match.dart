import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'crosshair.dart';
import 'settings.dart';
import 'weapon.dart';

// Temporary: enter a match alone to try it, until phones can be linked.
// The real room through the camera, the weapon and the same white circle as solo.
class TestMatch extends StatefulWidget {
  const TestMatch({super.key});
  @override
  State<TestMatch> createState() => _TestMatchState();
}

class _TestMatchState extends State<TestMatch> {
  CameraController? camera;
  bool failed = false;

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
      final controller =
          CameraController(back, ResolutionPreset.high, enableAudio: false);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => camera = controller);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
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
            const WeaponLayer(),
            const IgnorePointer(child: CustomPaint(painter: Crosshair())),
          ],
          if (failed)
            Center(
                child: Text(tr('تعذر تشغيل الكاميرا', 'Could not start the camera'),
                    style: const TextStyle(color: Colors.white))),
          Positioned(
              top: 12,
              left: 12,
              child: SafeArea(
                  child: IconButton.filled(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)))),
        ]));
  }
}
