import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'account.dart';
import 'glow.dart';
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

  Widget link(String text, bool terms) => TextButton(
      onPressed: () => openLegal(context, terms: terms),
      child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 24)));

  Widget tap(Rect r, VoidCallback f) => Positioned.fromRect(
      rect: r, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: f));

  @override
  Widget build(BuildContext context) {
    if (entered == true) return widget.child;
    if (entered == null) return const ColoredBox(color: Color(0xFF060B3A));
    const googleButton = Rect.fromLTRB(472, 498, 1202, 614);
    const guestButton = Rect.fromLTRB(542, 691, 1131, 779);
    return Scaffold(
        backgroundColor: const Color(0xFF060B3A),
        body: Center(
            child: FittedBox(
                child: SizedBox(
                    width: 1672,
                    height: 941,
                    child: Stack(children: [
                      Positioned.fill(child: Image.asset('assets/ui/login.jpg', fit: BoxFit.fill)),
                      const Positioned.fill(child: Glow([googleButton, guestButton])),
                      tap(googleButton, google),
                      tap(guestButton, guest),
                      Positioned(
                          left: 20,
                          bottom: 16,
                          child: Row(children: [link('الشروط', true), link('الخصوصية', false)])),
                    ])))));
  }
}
