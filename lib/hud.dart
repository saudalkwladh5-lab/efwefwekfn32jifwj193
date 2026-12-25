import 'dart:async';
import 'package:material_ui/material_ui.dart';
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
    tick = Timer.periodic(const Duration(milliseconds: 250), (_) => setState(() {}));
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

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
        Positioned(
            top: 16,
            left: 16,
            child: SafeArea(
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
