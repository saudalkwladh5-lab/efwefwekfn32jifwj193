import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'health_bar.dart';
import 'settings.dart';

// Top left of a match: pause button, the time played, and the pause menu.
// The time only counts up; how a match ends will be decided later.
class MatchHud extends StatefulWidget {
  const MatchHud({super.key});
  @override
  State<MatchHud> createState() => _MatchHudState();
}

class _MatchHudState extends State<MatchHud> {
  final played = Stopwatch()..start();
  Timer? tick;
  bool paused = false;

  @override
  void initState() {
    super.initState();
    playerHealth.value = fullHealth;
    playerHealth.addListener(healthChanged);
    tick = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));
  }

  @override
  void dispose() {
    tick?.cancel();
    playerHealth.removeListener(healthChanged);
    super.dispose();
  }

  // the time stops when the player dies
  void healthChanged() {
    if (playerHealth.value == 0) {
      played.stop();
    } else if (!played.isRunning) {
      played.start();
    }
  }

  // TEMPORARY, to try the health bar until the fighting is built: delete before publishing
  Widget trial(String label, VoidCallback onTap) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
          width: 52,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              color: const Color(0x66000000),
              border: Border.all(color: Colors.white70)),
          child: Text(label,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  decoration: TextDecoration.none))));

  String get time {
    final s = played.elapsed.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Widget bar() => Container(width: 4, height: 14, color: Colors.white);

  Widget choice(String label, bool filled, VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: Container(
          width: 200,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(23),
              color: filled ? const Color(0x2EFFFFFF) : null,
              border: Border.all(color: Colors.white, width: 1.5)),
          child: Text(label,
              textDirection: settings.rtl ? TextDirection.rtl : TextDirection.ltr,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  decoration: TextDecoration.none))));

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const Positioned.fill(child: IgnorePointer(child: _Hurt())),
        Positioned(
            top: 16,
            left: 12,
            child: SafeArea(
                left: false,
                child: Row(
                    textDirection: TextDirection.ltr,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => paused = true),
                      child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0x38FFFFFF),
                              border: Border.all(color: const Color(0xD9FFFFFF), width: 1.5)),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [bar(), const SizedBox(width: 5), bar()]))),
                  const SizedBox(width: 10),
                  IgnorePointer(
                      child: Text(time,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                              shadows: [Shadow(color: Color(0x73000000), blurRadius: 2)]))),
                ]))),
        // health, small, top middle
        Positioned(
            top: 3,
            left: 0,
            right: 0,
            child: SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              IgnorePointer(
                  child: ValueListenableBuilder<int>(
                      valueListenable: playerHealth,
                      builder: (_, value, __) => HpBar(value))),
              const SizedBox(height: 4),
              Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.ltr,
                  children: [
                    trial('-50', () => damagePlayer(50)),
                    const SizedBox(width: 8),
                    trial('+50', () => healPlayer(50)),
                  ]),
            ]))),
        // death: covers everything, so nothing can be fired
        Positioned.fill(
            child: ValueListenableBuilder<int>(
                valueListenable: playerHealth,
                builder: (context, value, __) => value > 0
                    ? const SizedBox.shrink()
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: ColoredBox(
                            color: const Color(0xB3400000),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(tr('لقد متّ', 'You died'),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      decoration: TextDecoration.none)),
                              const SizedBox(height: 22),
                              choice(tr('إعادة', 'Respawn'), true,
                                  () => playerHealth.value = fullHealth),
                              const SizedBox(height: 14),
                              choice(tr('خروج', 'Exit'), false, () => Navigator.pop(context)),
                            ]))))),
        if (paused)
          Positioned.fill(
              child: GestureDetector(
                  // swallows touches so nothing behind the menu reacts
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: ColoredBox(
                      color: const Color(0x8C000000),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        choice(tr('متابعة', 'Resume'), true, () => setState(() => paused = false)),
                        const SizedBox(height: 14),
                        choice(tr('خروج', 'Exit'), false, () => Navigator.pop(context)),
                      ])))),
      ]);
}

// a soft red light at the edges of the screen when the player is hit
class _Hurt extends StatefulWidget {
  const _Hurt();
  @override
  State<_Hurt> createState() => _HurtState();
}

class _HurtState extends State<_Hurt> with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  int last = playerHealth.value;

  void changed() {
    if (playerHealth.value < last) controller.reverse(from: 1);
    last = playerHealth.value;
  }

  @override
  void initState() {
    super.initState();
    playerHealth.addListener(changed);
  }

  @override
  void dispose() {
    playerHealth.removeListener(changed);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: controller,
      child: const DecoratedBox(
          decoration: BoxDecoration(
              gradient: RadialGradient(
                  radius: 1.1,
                  colors: [Color(0x00FF0000), Color(0x00FF0000), Color(0x99E00000)],
                  stops: [0, .55, 1]))));
}
