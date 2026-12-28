import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

// The player's health is this one value: the number, the bar and its colour all come from it
const fullHealth = 500;
final playerHealth = ValueNotifier<int>(fullHealth);

// call these when the player is hit or healed
void damagePlayer(int amount) =>
    playerHealth.value = (playerHealth.value - amount).clamp(0, fullHealth);

void healPlayer(int amount) {
  if (playerHealth.value == 0) return;
  playerHealth.value = (playerHealth.value + amount).clamp(0, fullHealth);
}

// one colour for the whole bar, with a short smooth change around 70%, 50% and 25%
Color healthColor(double part) {
  const white = Color(0xFFFFFFFF),
      yellow = Color(0xFFFFD500),
      orange = Color(0xFFFF8C1A),
      red = Color(0xFFE51C1C);
  const soft = .03;
  Color mix(Color low, Color high, double edge) =>
      Color.lerp(low, high, ((part - edge + soft) / (soft * 2)).clamp(0.0, 1.0).toDouble())!;
  if (part <= .25) return red;
  if (part > .60) return mix(yellow, white, .70);
  if (part > .375) return mix(orange, yellow, .50);
  return mix(red, orange, .25);
}

class HpBar extends StatelessWidget {
  const HpBar(this.health, {super.key, this.maxHp = fullHealth});
  final int health, maxHp;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
      // the number, the length and the colour move together on this one value
      tween: Tween<double>(end: health.toDouble()),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      builder: (_, value, __) {
        final part = (value / maxHp).clamp(0.0, 1.0).toDouble();
        final bar = Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              ConstrainedBox(
                  // as wide as the number needs, so it never breaks into two lines
                  constraints: const BoxConstraints(minWidth: 42),
                  child: Text('${value.round()}',
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.right,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          decoration: TextDecoration.none,
                          shadows: [
                            Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 1))
                          ]))),
              const SizedBox(width: 8),
              Container(
                width: 180,
                height: 14,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  // see-through dark, so the white of full health stands out
                  color: const Color(0x40000000),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0x80000000), width: 2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 3))
                  ],
                ),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: part,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: healthColor(part),
                        borderRadius: BorderRadius.circular(99)),
                  ),
                ),
              ),
            ]);
        return part > 0 && part <= .25 ? _Pulse(child: bar) : bar;
      });
}

// a calm beat while the health is very low
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 750))
        ..repeat(reverse: true);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: Tween<double>(begin: .45, end: 1).animate(controller), child: widget.child);
}
