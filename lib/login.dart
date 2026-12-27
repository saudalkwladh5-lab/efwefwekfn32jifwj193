import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'account.dart';
import 'legal.dart';

/// first screen: stays until the player signs in or chooses guest
class LoginGate extends StatefulWidget {
  const LoginGate({super.key, required this.child});
  final Widget child;
  @override
  State<LoginGate> createState() => _LoginState();
}

class _LoginState extends State<LoginGate> with SingleTickerProviderStateMixin {
  late final glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);
  bool? entered = Supabase.instance.client.auth.currentUser != null ? true : null;
  late final sub = Supabase.instance.client.auth.onAuthStateChange.listen((s) {
    if (s.session != null && mounted) setState(() => entered = true);
  }, onError: (_) {});

  @override
  void initState() {
    super.initState();
    sub;
    if (entered != true) {
      SharedPreferences.getInstance().then((p) {
        if (mounted && entered != true) final chosen = p.getBool('guest') ?? false;
        setState(() => entered = chosen);
        if (chosen) signInGuest();
      });
    }
  }

  @override
  void dispose() {
    sub.cancel();
    glow.dispose();
    super.dispose();
  }

  Future<void> guest() async {
    (await SharedPreferences.getInstance()).setBool('guest', true);
    await signInGuest();
    if (mounted) setState(() => entered = true);
  }

  Future<void> google() async {
    if (!await signInGoogle() && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر تسجيل الدخول، حاول مرة أخرى')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (entered == true) return widget.child;
    if (entered == null) return const ColoredBox(color: Color(0xFF060B3A));

    // positions are in the picture's own pixels (1672 x 941)
    Widget at(double l, double t, double w, double h, Widget child) =>
        Positioned(left: l, top: t, width: w, height: h, child: child);
    Widget tap(double l, double t, double w, double h, VoidCallback f) =>
        at(l, t, w, h, GestureDetector(behavior: HitTestBehavior.opaque, onTap: f));
    Widget light(double x, double y, double r, Color color) => at(
        x - r, y - r, r * 2, r * 2,
        IgnorePointer(
            child: FadeTransition(
                opacity: Tween(begin: 0.25, end: 0.9).animate(glow),
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                            colors: [color, color.withAlpha(60), color.withAlpha(0)])))))); 

    return Scaffold(
      backgroundColor: const Color(0xFF060B3A),
      body: Center(
        child: FittedBox(
          child: SizedBox(
            width: 1672,
            height: 941,
            child: Stack(children: [
              Positioned.fill(child: Image.asset('assets/ui/login.jpg')),
              light(362, 178, 170, const Color(0x668B4DFF)), // logo
              light(537, 438, 85, const Color(0x6600C8FF)), // Google G
              tap(345, 350, 985, 180, google),
              tap(345, 575, 985, 172, guest),
              tap(775, 780, 250, 50, () => openLegal(context, terms: true)),
              tap(1088, 780, 212, 50, () => openLegal(context, terms: false)),
            ]),
          ),
        ),
      ),
    );
  }
}
