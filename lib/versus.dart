import 'dart:async';
import 'package:material_ui/material_ui.dart';

/// Shown before a match: this player in blue slides in from one side, the others
/// in violet from the other, and VS lands between them.
class Versus extends StatefulWidget {
  const Versus(this.mine, this.others, {super.key});
  final List<String> mine;
  final List<String> others;
  @override
  State<Versus> createState() => _VersusState();
}

class _VersusState extends State<Versus> with SingleTickerProviderStateMixin {
  late final life =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  Timer? done;

  @override
  void initState() {
    super.initState();
    done = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    done?.cancel();
    life.dispose();
    super.dispose();
  }

  Widget side(List<String> names, Color color, double from) => Expanded(
      child: SlideTransition(
          position: Tween(begin: Offset(from, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: life, curve: Curves.easeOutCubic)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final name in names)
              Container(
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: .25),
                      border: Border.all(color: color, width: 2),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: color.withValues(alpha: .7), blurRadius: 22)]),
                  child: Text(name, style: words(24, color))),
          ])));

  TextStyle words(double size, Color glow) => TextStyle(
      color: Colors.white,
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontStyle: FontStyle.italic,
      decoration: TextDecoration.none,
      shadows: [Shadow(color: glow, blurRadius: 18)]);

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      child: ColoredBox(
          color: const Color(0xFF070E26),
          child: Row(textDirection: TextDirection.ltr, children: [
            side(widget.mine, const Color(0xFF29C5FF), -1),
            ScaleTransition(
                scale: Tween(begin: 3.0, end: 1.0)
                    .animate(CurvedAnimation(parent: life, curve: Curves.easeOutBack)),
                child: Text('VS', style: words(84, const Color(0xFFFFC83D)))),
            side(widget.others, const Color(0xFFB14CFF), 1),
          ])));
}
