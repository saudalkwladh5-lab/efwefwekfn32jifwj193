import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'account.dart';
import 'battle.dart';
import 'crosshair.dart';
import 'health_bar.dart';
import 'hit_mark.dart';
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
  String rewardNote = ''; // why nothing was added
  late final Battle? battle =
      widget.link == null
      ? null
      : Battle(widget.link!.opponents().keys, widget.link!.mates().keys);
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
      final here = {...link.opponents(), ...link.mates()};
      for (final id in {...battle!.opponents, ...battle!.mates}) {
        missing[id] = here.containsKey(id) ? 0 : (missing[id] ?? 0) + 1;
        if (missing[id]! >= 6) gone(id);
      }
    });
  }

  void healthChanged() {
    if (playerHealth.value != 0 || battle!.won != null || battle!.down) return;
    battle!.died();
    // after the answer to the last hit has left, so the shooter gets its points
    scheduleMicrotask(leaveMatch);
    // in a team match the others may still be playing
    if (battle!.won != null) {
      finish();
    } else {
      setState(() {});
    }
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
      if (mounted) {
        setState(() {
          reward = added.amount;
          rewardNote = added.note;
        });
      }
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
      final side = controller.value.deviceOrientation == DeviceOrientation.landscapeRight
          ? DeviceOrientation.landscapeRight
          : DeviceOrientation.landscapeLeft;
      // iPhone: the picture turns with the phone by itself; locking a guessed side flips it
      if (!Platform.isIOS) try {
        await SystemChrome.setPreferredOrientations([side]);
        await controller.lockCaptureOrientation(side);
      } catch (_) {}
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
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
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
            note: rewardNote,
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
            const IgnorePointer(child: HitMark()),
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
          if (battle != null && battle!.down)
            Positioned.fill(
                child: AbsorbPointer(
                    child: ColoredBox(
                        color: const Color(0xB0000000),
                        child: Center(
                            child: Text(
                                tr('خرجت من الجولة، انتظر زميلك', 'You are out. Wait for your team'),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    decoration: TextDecoration.none)))))),
        ]));
  }
}
