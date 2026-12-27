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
        return Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              SizedBox(
                  width: 42,
                  child: Text('${value.round()}',
                      textAlign: TextAlign.right,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF245C49),
                          decoration: TextDecoration.none,
                          shadows: [
                            Shadow(color: Color(0xFFFFFFFF), blurRadius: 4, offset: Offset(1, 1))
                          ]))),
              const SizedBox(width: 8),
              Container(
                width: 180,
                height: 14,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  // light grey, so the white of full health stands out
                  color: const Color(0xFFB9C2C0),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFF79D5B1), width: 1.5),
                  boxShadow: const [
                    BoxShadow(color: Color(0x33245C49), blurRadius: 6, offset: Offset(0, 3))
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
      });
}
