import 'package:material_ui/material_ui.dart';

class HpBar extends StatelessWidget {
  const HpBar(this.health, {super.key, this.maxHp = 500});
  final int health, maxHp;

  @override
  Widget build(BuildContext context) {
    final part = (health / maxHp).clamp(0.0, 1.0).toDouble();
    final target = part > 0.5
        ? const Color(0xFF399B79)
        : part > 0.2
            ? const Color(0xFFFF8C1A)
            : const Color(0xFFE51C1C);
    return SizedBox(
      width: MediaQuery.sizeOf(context).width * 0.45,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        textDirection: TextDirection.ltr,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 2),
            child: Text('$health',
                style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF245C49),
                    shadows: [
                      Shadow(color: Color(0xFFFFFFFF), blurRadius: 4, offset: Offset(1, 2))
                    ])),
          ),
          Container(
            height: 22,
            width: double.infinity,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: const Color(0xFF79D5B1), width: 2),
              boxShadow: const [
                BoxShadow(color: Color(0x33245C49),
                    blurRadius: 6,
                    offset: Offset(0, 3))
              ],
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: part),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: target),
                duration: const Duration(milliseconds: 300),
                builder: (_, color, __) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: value,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color.lerp(color ?? target, const Color(0xFFFFFFFF), 0.45)!,
                          color ?? target,
                          Color.lerp(color ?? target, const Color(0xFF245C49), 0.18)!,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


