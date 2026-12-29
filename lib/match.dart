import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'account.dart';
import 'battle.dart';
import 'crosshair.dart';
import 'health_bar.dart';
import 'hud.dart';
import 'link.dart';
import 'results.dart';
import 'settings.dart';
import 'target.dart';
import 'weapon.dart';
import 'xp_widgets.dart';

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
  bool failed = false, over = false;
  int reward = 0; // PA the server added for this match
  late final Battle? battle =
      widget.link == null ? null : Battle(widget.link!.opponents().keys);
  Timer? watching, ending;
  final missing = <String, int>{}; // seconds each opponent has not been seen

  @override
  void initState() {
    super.initState();
    openCamera();
    final link = widget.link;
    if (link == null) return;
    battle; // the players of this match are those in the room now
    playerHealth.addListener(healthChanged);
    // a phone that closed or lost its connection says nothing
    watching = Timer.periodic(const Duration(seconds: 1), (_) {
      final here = link.opponents();
      for (final id in battle!.opponents) {
        missing[id] = here.containsKey(id) ? 0 : (missing[id] ?? 0) + 1;
        if (missing[id]! >= 6) gone(id);
      }
    });
  }

  void healthChanged() {
    if (playerHealth.value != 0 || battle!.won != null) return;
    battle!.died();
    // after the answer to the last hit has left, so the shooter gets its points
    scheduleMicrotask(leaveMatch);
    finish();
  }

  void leaveMatch() => widget.link!.send('out', {'from': widget.link!.me});

  void gone(String id) {
    battle!.left(id);
    if (battle!.won != null) finish();
  }

  // a short moment so the last answers arrive, then the results
  void finish() {
    if (ending != null) return; // once per match
    ending = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => over = true);
    });
    claimMatchReward(battle!.won!).then((added) {
      if (mounted) setState(() => reward = added);
    });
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
    watching?.cancel();
    ending?.cancel();
    if (widget.link != null) {
      playerHealth.removeListener(healthChanged);
      // walking out of a running match
      if (battle!.won == null) leaveMatch();
    }
    camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preview = camera;
    if (over) {
      return Scaffold(
          body: Stack(fit: StackFit.expand, children: [
        ResultsScreen(
            won: battle!.won!,
            damage: battle!.damage,
            coins: reward,
            onContinue: () => Navigator.pop(context)),
        const UnlockNotice(),
      ]));
    }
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
            TargetLayer(preview, link: widget.link, battle: battle, onOut: gone),
          ],
          if (failed)
            Center(
                child: Text(tr('تعذر تشغيل الكاميرا', 'Could not start the camera'),
                    style: const TextStyle(color: Colors.white))),
          Positioned.fill(child: MatchHud(respawn: widget.link == null)),
          const Positioned(
              left: 12,
              top: 64,
              child: SafeArea(left: false, child: IgnorePointer(child: XpCounter()))),
          const UnlockNotice(),
        ]));
  }
}
