import 'dart:io';
import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'crosshair.dart';
import 'hud.dart';
import 'link.dart';
import 'settings.dart';
import 'target.dart';
import 'weapon.dart';

// Temporary: enter a match alone to try it, until phones can be linked.
// The real room through the camera, the weapon and the same white circle as solo.
class TestMatch extends StatefulWidget {
  const TestMatch({super.key, this.link});
  final MatchLink? link;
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
          CameraController(back, cameraQuality,
          enableAudio: false,
          imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888);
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
            TargetLayer(preview, link: widget.link),
          ],
          if (failed)
            Center(
                child: Text(tr('تعذر تشغيل الكاميرا', 'Could not start the camera'),
                    style: const TextStyle(color: Colors.white))),
          const Positioned.fill(child: MatchHud()),
        ]));
  }
}
