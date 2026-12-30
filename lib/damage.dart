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

// a hit that landed on an opponent: the aiming mark shows it
final hitMark = ValueNotifier<int>(0);

// the ammunition store: the weapon says when it needs it, the store (ammo_store.dart) says when it is reached
final needAmmo = ValueNotifier<bool>(false);
final resupply = ValueNotifier<int>(0);
// the ammunition was taken: the screen flashes
final pickedUp = ValueNotifier<int>(0);

// how much the camera picture grew since the last one; null on a blank wall
class Growth extends ChangeNotifier {
  double? value;
  void add(double? v) {
    value = v;
    notifyListeners();
  }
}

final growth = Growth();

// One white number over the player under the aiming mark. A new hit replaces it at
// once and pops again, so numbers never pile up.
class DamageNumbers extends StatefulWidget {
  const DamageNumbers(this.target, {super.key});
  final ValueNotifier<String?> target;
  @override
  State<DamageNumbers> createState() => _DamageNumbersState();
}

class _DamageNumbersState extends State<DamageNumbers> with SingleTickerProviderStateMixin {
  late final life =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 850));
  final random = Random();
  int damage = 0;
  Offset spot = Offset.zero; // from the middle of the screen
  Widget? picture;

  @override
  void initState() {
    super.initState();
    shots.addListener(hit);
  }

  Widget number(int value) {
    TextStyle style({Paint? line, Color? color, List<Shadow>? shadows}) => TextStyle(
        fontFamily: 'Barlow',
        fontSize: 46,
        height: 1,
        foreground: line,
        color: color,
        shadows: shadows,
        decoration: TextDecoration.none);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF0A0A0A);
    Widget text(TextStyle s) =>
        Text('$value', textDirection: TextDirection.ltr, maxLines: 1, softWrap: false, style: s);
    // painted once, then only moved and scaled
    return RepaintBoundary(
        child: Stack(alignment: Alignment.center, children: [
      Transform.translate(
          offset: const Offset(0, 3),
          child: text(style(color: const Color(0x66000000), shadows: const [
            Shadow(color: Color(0x99000000), blurRadius: 6)
          ]))),
      text(style(line: outline)),
      text(style(color: Colors.white, shadows: const [
        Shadow(color: Color(0x66FFFFFF), blurRadius: 5)
      ])),
    ]));
  }

  void hit() {
    if (widget.target.value == null || !mounted) return;
    // a new place each time: above the mark, left or right of it
    var next = spot;
    for (var i = 0; i < 6 && (next - spot).distance < 40; i++) {
      next = Offset((random.nextDouble() - .5) * 150, -30 - random.nextDouble() * 65);
    }
    setState(() {
      spot = next;
      damage = shots.damage;
      picture = number(damage);
    });
    life.forward(from: 0);
  }

  @override
  void dispose() {
    shots.removeListener(hit);
    life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final middle = box.biggest.center(Offset.zero);
        return Stack(children: [
          if (picture != null)
            Positioned(
                left: middle.dx + spot.dx - 60,
                top: middle.dy + spot.dy - 32,
                width: 120,
                height: 64,
                child: AnimatedBuilder(
                    animation: life,
                    child: Center(child: picture),
                    builder: (_, child) {
                      final t = life.value;
                      if (t == 0 || t == 1) return const SizedBox.shrink();
                      // tiny, past its size, then settles
                      final scale = t < .13
                          ? .2 + Curves.easeOut.transform(t / .13) * 1.15
                          : t < .28
                              ? 1.35 - Curves.easeInOut.transform((t - .13) / .15) * .35
                              : 1.0;
                      return Opacity(
                          opacity: t < .65 ? 1 : (1 - t) / .35,
                          child: Transform.scale(scale: scale, child: child));
                    })),
        ]);
      });
}
