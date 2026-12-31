import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

// The weapon calls this for every shot, with the damage that shot does.
class ShotSignal extends ChangeNotifier {
  int damage = 0;
  bool head = false; // set while the shot is handled, when it lands on a head
  void fire(int amount) {
    damage = amount;
    head = false;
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

  Widget number(int value, bool head) {
    final face = head ? const Color(0xFFFFC400) : Colors.white; // gold for the head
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
    final digits = Stack(alignment: Alignment.center, children: [
      Transform.translate(
          offset: const Offset(0, 3),
          child: text(style(color: const Color(0x66000000), shadows: const [
            Shadow(color: Color(0x99000000), blurRadius: 6)
          ]))),
      text(style(line: outline)),
      text(style(color: face, shadows: [
        Shadow(color: face.withValues(alpha: .4), blurRadius: 5)
      ])),
    ]);
    // a small gold skull beside the number of a head shot
    return RepaintBoundary(
        child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
      if (head) ...[
        const CustomPaint(size: Size(30, 32), painter: _Skull()),
        const SizedBox(width: 6),
      ],
      digits,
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
      damage = shots.head ? shots.damage * 2 : shots.damage;
      picture = number(damage, shots.head);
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
                left: middle.dx + spot.dx - 90,
                top: middle.dy + spot.dy - 32,
                width: 180,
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

// drawn in code, so no picture file is needed
class _Skull extends CustomPainter {
  const _Skull();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 30, size.height / 32);
    final head = Path.combine(
        PathOperation.union,
        Path()..addOval(const Rect.fromLTWH(2, 2, 26, 23)),
        Path()
          ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(8, 18, 14, 12), const Radius.circular(3))));
    canvas.drawPath(
        head,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF0A0A0A));
    canvas.drawPath(head, Paint()..color = const Color(0xFFFFC400));
    final dark = Paint()..color = const Color(0xFF0A0A0A);
    canvas.drawCircle(const Offset(10, 14), 4, dark);
    canvas.drawCircle(const Offset(20, 14), 4, dark);
    canvas.drawPath(
        Path()
          ..moveTo(15, 18)
          ..lineTo(12.5, 22)
          ..lineTo(17.5, 22)
          ..close(),
        dark);
    for (final x in const [11.5, 15.0, 18.5]) {
      canvas.drawRect(Rect.fromLTWH(x - .6, 25, 1.2, 5), dark);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
