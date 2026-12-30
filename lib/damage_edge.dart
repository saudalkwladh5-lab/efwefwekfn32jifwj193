import 'package:material_ui/material_ui.dart';
import 'health_bar.dart';

/// The edges of the screen turn red when this player is hurt. Hits that follow
/// each other add up, and the red fades away once they stop.
class DamageEdge extends StatefulWidget {
  const DamageEdge({super.key});
  @override
  State<DamageEdge> createState() => _DamageEdgeState();
}

class _DamageEdgeState extends State<DamageEdge> with SingleTickerProviderStateMixin {
  // 0 clear, 1 deepest red; runs down to 0 by itself
  late final red = AnimationController(vsync: this);
  int health = playerHealth.value;

  @override
  void initState() {
    super.initState();
    playerHealth.addListener(changed);
  }

  void changed() {
    final lost = health - playerHealth.value;
    health = playerHealth.value;
    if (lost <= 0) return; // healed or a new round
    // one hit already shows; more of them go deeper
    red.value = (red.value + .3 + lost / 200).clamp(0.0, 1.0);
    red.animateTo(0, duration: Duration(milliseconds: (500 + 2200 * red.value).round()));
  }

  @override
  void dispose() {
    playerHealth.removeListener(changed);
    red.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: AnimatedBuilder(
          animation: red,
          builder: (_, __) {
            final a = red.value;
            if (a == 0) return const SizedBox.shrink();
            return DecoratedBox(
                decoration: BoxDecoration(
                    gradient: RadialGradient(radius: 1.1, colors: [
              const Color(0x00FF0000),
              const Color(0xFFD00000).withValues(alpha: (.35 + .65 * a) * (a * 4).clamp(0.0, 1.0)),
            ], stops: [
              // the red reaches further in as it deepens
              .75 - .4 * a,
              1
            ])));
          }));
}
