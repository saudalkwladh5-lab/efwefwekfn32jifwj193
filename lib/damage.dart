import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

// The weapon calls this for every shot, with the damage that shot does.
class ShotSignal extends ChangeNotifier {
  int damage = 0;
  void fire(int amount) {
    damage = amount;
    notifyListeners();
  }
}

final shots = ShotSignal();

class _Pop {
  _Pop(this.damage, this.start, this.drift, this.life);
  final int damage;
  // both counted from the middle of the screen
  final Offset start, drift;
  final AnimationController life;
}

// White numbers that pop up around the aiming mark, float up and fade.
// A number appears only when the shot was fired with something under the mark.
class DamageNumbers extends StatefulWidget {
  const DamageNumbers(this.target, {super.key});
  final ValueNotifier<String?> target;
  @override
  State<DamageNumbers> createState() => _DamageNumbersState();
}

class _DamageNumbersState extends State<DamageNumbers> with TickerProviderStateMixin {
  // more than this at once would hide the view
  static const most = 8;
  final pops = <_Pop>[];
  final random = Random();

  @override
  void initState() {
    super.initState();
    shots.addListener(hit);
  }

  double between(double a, double b) => a + random.nextDouble() * (b - a);

  // a few random places around the mark; keep the one farthest from the others
  Offset place() {
    var best = Offset.zero;
    var room = -1.0;
    for (var i = 0; i < 12; i++) {
      final angle = between(0, 2 * pi);
      final far = between(42, 90);
      final spot = Offset(cos(angle) * far * 1.25, sin(angle) * far * .85);
      var nearest = double.infinity;
      for (final p in pops) {
        final now = p.start + p.drift * p.life.value;
        nearest = min(nearest, (spot - now).distance);
      }
      if (nearest > room) {
        room = nearest;
        best = spot;
      }
      if (nearest > 45) break;
    }
    return best;
  }

  void hit() {
    if (widget.target.value == null || !mounted) return;
    if (pops.length >= most) pops.removeAt(0).life.dispose();
    final life = AnimationController(
        vsync: this, duration: Duration(milliseconds: between(800, 1100).round()));
    final pop = _Pop(shots.damage, place(), Offset(between(-18, 18), -between(26, 46)), life);
    setState(() => pops.add(pop));
    life.forward().whenComplete(() {
      if (!mounted || !pops.remove(pop)) return;
      life.dispose();
      setState(() {});
    });
  }

  @override
  void dispose() {
    shots.removeListener(hit);
    for (final p in pops) {
      p.life.dispose();
    }
    super.dispose();
  }

  Widget number(_Pop p, Offset middle) => AnimatedBuilder(
      key: ObjectKey(p),
      animation: p.life,
      builder: (_, __) {
        final t = p.life.value;
        // grows past its size, then settles
        final scale = t < .12
            ? .5 + t / .12 * .85
            : t < .25
                ? 1.35 - (t - .12) / .13 * .35
                : 1.0;
        final seen = t < .6 ? 1.0 : (1 - (t - .6) / .4).clamp(0.0, 1.0);
        final at = middle + p.start + p.drift * Curves.easeOut.transform(t);
        return Positioned(
            left: at.dx - 40,
            top: at.dy - 22,
            width: 80,
            height: 44,
            child: Center(
                child: Transform.scale(
                    scale: scale,
                    child: Text('${p.damage}',
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                            color: Colors.white.withAlpha((255 * seen).round()),
                            // bigger damage, bigger number
                            fontSize: (18 + p.damage * .35).clamp(18.0, 34.0),
                            fontWeight: FontWeight.w900,
                            decoration: TextDecoration.none,
                            shadows: [
                              Shadow(
                                  color: Colors.black.withAlpha((170 * seen).round()),
                                  blurRadius: 1.5,
                                  offset: const Offset(0, 1))
                            ])))));
      });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final middle = box.biggest.center(Offset.zero);
        return Stack(children: [for (final p in pops) number(p, middle)]);
      });
}
