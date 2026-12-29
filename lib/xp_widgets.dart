import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';
import 'xp.dart';

const _blue = Color(0xFF27D9FF);

TextStyle _bar(double size, [Color color = Colors.white]) => TextStyle(
    fontFamily: 'Barlow',
    fontSize: size,
    color: color,
    height: 1.05,
    decoration: TextDecoration.none,
    shadows: const [Shadow(color: Color(0xAA27D9FF), blurRadius: 8)]);

/// XP icon and total, with "+50 XP" beside it for a moment after each gain
class XpCounter extends StatefulWidget {
  const XpCounter({super.key});
  @override
  State<XpCounter> createState() => _XpCounterState();
}

class _XpCounterState extends State<XpCounter> with SingleTickerProviderStateMixin {
  late final pop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  Timer? hide;
  int gained = 0, last = xp.total;

  @override
  void initState() {
    super.initState();
    xp.addListener(changed);
    xp.load().then((_) {
      if (mounted) setState(() => last = xp.total);
    });
  }

  void changed() {
    final more = xp.total - last;
    last = xp.total;
    if (!mounted) return;
    // gains close together are shown added up
    if (more > 0 && xp.lastGain == more) {
      gained += more;
      pop.forward(from: 0);
      hide?.cancel();
      hide = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => gained = 0);
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    xp.removeListener(changed);
    hide?.cancel();
    pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
        Container(
            padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
            decoration: BoxDecoration(
                color: const Color(0x990A1433),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _blue, width: 1.2),
                boxShadow: const [BoxShadow(color: Color(0x5527D9FF), blurRadius: 8)]),
            child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
              Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [Color(0xFF3FA9FF), Color(0xFF0A4FD6)])),
                  child: Text('XP', textDirection: TextDirection.ltr, style: _bar(16))),
              const SizedBox(width: 8),
              AnimatedBuilder(
                  animation: pop,
                  builder: (_, child) {
                    final t = pop.value;
                    final s = t < .45 ? 1 + t / .45 * .35 : 1.35 - (t - .45) / .55 * .35;
                    return Transform.scale(scale: pop.isAnimating ? s : 1, child: child);
                  },
                  child: Text('${xp.total}', textDirection: TextDirection.ltr, style: _bar(22))),
            ])),
        const SizedBox(width: 8),
        AnimatedOpacity(
            opacity: gained > 0 ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            child: Text(gained > 0 ? '+$gained XP' : '',
                textDirection: TextDirection.ltr, style: _bar(19, const Color(0xFF8FF0FF)))),
      ]);
}

/// NEW WEAPON UNLOCKED, shown once when the total reaches the SCAR's price
class UnlockNotice extends StatefulWidget {
  const UnlockNotice({super.key});
  @override
  State<UnlockNotice> createState() => _UnlockNoticeState();
}

class _UnlockNoticeState extends State<UnlockNotice> {
  Timer? close;

  @override
  void initState() {
    super.initState();
    xp.load();
  }

  @override
  void dispose() {
    close?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: xp,
      builder: (_, __) {
        if (!xp.announce) return const SizedBox.shrink();
        if (close == null) {
          HapticFeedback.heavyImpact();
          close = Timer(const Duration(seconds: 4), xp.announced);
        }
        return Center(
            child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutBack,
                builder: (_, t, child) => Transform.scale(scale: t, child: child),
                child: GestureDetector(
                    onTap: xp.announced,
                    child: Container(
                        width: 330,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: const Color(0xF20A1433),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: _blue, width: 2),
                            boxShadow: const [
                              BoxShadow(color: Color(0x9927D9FF), blurRadius: 30)
                            ]),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('NEW WEAPON UNLOCKED!',
                              textDirection: TextDirection.ltr, style: _bar(28)),
                          DecoratedBox(
                              decoration: const BoxDecoration(
                                  gradient: RadialGradient(
                                      colors: [Color(0x8827D9FF), Color(0x0027D9FF)])),
                              child: Image.asset('assets/weapons/w2.png', height: 120)),
                          Text(tr('SCAR متاح الآن من قائمة الأسلحة', 'SCAR is now in the armory'),
                              textDirection:
                                  settings.rtl ? TextDirection.rtl : TextDirection.ltr,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  decoration: TextDecoration.none)),
                        ])))));
      });
}
