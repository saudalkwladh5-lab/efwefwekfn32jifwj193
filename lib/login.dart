import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'account.dart';
import 'legal.dart';

/// first screen: opens Google's window at once, and stays until the player
/// signs in or chooses guest
class LoginGate extends StatefulWidget {
  const LoginGate({super.key, required this.child});
  final Widget child;
  @override
  State<LoginGate> createState() => _LoginState();
}

class _LoginState extends State<LoginGate> {
  bool? entered = Supabase.instance.client.auth.currentUser != null ? true : null;
  late final sub = Supabase.instance.client.auth.onAuthStateChange.listen((s) {
    if (s.session != null && mounted) setState(() => entered = true);
  }, onError: (_) {
    if (mounted) failed();
  });

  @override
  void initState() {
    super.initState();
    sub;
    if (entered != true) start();
  }

  Future<void> start() async {
    final chosen = (await SharedPreferences.getInstance()).getBool('guest') ?? false;
    if (!mounted || entered == true) return;
    setState(() => entered = chosen);
    if (chosen) {
      signInGuest();
    } else {
      google();
    }
  }

  @override
  void dispose() {
    sub.cancel();
    super.dispose();
  }

  Future<void> guest() async {
    (await SharedPreferences.getInstance()).setBool('guest', true);
    await signInGuest();
    if (mounted) setState(() => entered = true);
  }

  Future<void> google() async {
    if (!await signInGoogle() && mounted) failed();
  }

  void failed() => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('تعذر تسجيل الدخول، حاول مرة أخرى\n$signInError')));

  Widget button(String text, Color color, Color ink, VoidCallback tap) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
          width: 320,
          height: 52,
          child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: ink),
              onPressed: tap,
              child: Text(text,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)))));

  Widget link(String text, bool terms) => TextButton(
      onPressed: () => openLegal(context, terms: terms),
      child: Text(text, style: const TextStyle(color: Color(0xFF9DB8FF))));

  @override
  Widget build(BuildContext context) {
    if (entered == true) return widget.child;
    if (entered == null) return const ColoredBox(color: Color(0xFF060B3A));
    return Scaffold(
      backgroundColor: const Color(0xFF060B3A),
      body: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/logo.png', height: 120),
            const SizedBox(height: 16),
            button('الدخول بحساب Google', Colors.white, const Color(0xFF0E2046), google),
            button('الدخول كضيف', const Color(0xFF24408C), Colors.white, guest),
            Row(mainAxisSize: MainAxisSize.min, children: [
              link('الشروط', true),
              link('الخصوصية', false),
            ]),
          ]),
        ),
      ),
    );
  }
}
