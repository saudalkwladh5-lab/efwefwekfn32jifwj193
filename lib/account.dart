import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'progress.dart';
import 'package:url_launcher/url_launcher.dart' show closeInAppWebView;

// the publishable key is meant to be inside the app. Never put a secret key here.
Future<void> initAccount() async {
  await Supabase.initialize(
      url: 'https://ggzsozswelaulowkbtje.supabase.co',
      anonKey: 'sb_publishable_ZO38tg_knLpAuAyNT9K0Hg_sfqt31nu');
  // close the in-game Google window once the player is back
  _db.auth.onAuthStateChange.listen((s) async {
    if (s.event == AuthChangeEvent.signedOut) {
      serverCoins.value = null;
      progress.sync(null);
    } else {
      refreshCoins();
    }
    if (s.event == AuthChangeEvent.signedIn) {
      try {
        await closeInAppWebView();
      } catch (_) {}
    }
  }, onError: (_) {});
}

/// a guest also gets a server account, tied to this install
Future<void> signInGuest() async {
  try {
    await _db.auth.signInAnonymously().timeout(const Duration(seconds: 8));
  } catch (_) {}
}

// public identifiers, not secrets
const _webClient = '32935430081-n6h1u7b8vkufkjbfi51o3kkr7utt6ntd.apps.googleusercontent.com';
const _iosClient = '32935430081-tiapa0djdfl82r6ctq4pvgt5m27dh4jl.apps.googleusercontent.com';

/// why the last Google sign-in failed, shown to the player
String signInError = '';
Future<void>? _googleReady;

// Google gets the hash and Supabase gets the original, so it can check the token
final String _nonce =
    base64UrlEncode(List.generate(32, (_) => Random.secure().nextInt(256)));

/// Google's own sign-in: the player never leaves the game
Future<bool> _signInNative() async {
  try {
    final google = GoogleSignIn.instance;
    // Android is recognised by its package name and signing key, not by an id here
    await (_googleReady ??= google.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS ? _iosClient : null,
        serverClientId: _webClient,
        nonce: sha256.convert(utf8.encode(_nonce)).toString()));
    final user = await google.authenticate();
    final idToken = user.authentication.idToken;
    if (idToken == null) throw 'Google returned no id token';
    const scopes = ['email', 'profile'];
    final access = await user.authorizationClient.authorizationForScopes(scopes) ??
        await user.authorizationClient.authorizeScopes(scopes);
    await _db.auth.signInWithIdToken(
        provider: OAuthProvider.google, idToken: idToken,
        accessToken: access.accessToken,
        nonce: _nonce);
    return true;
  } on GoogleSignInException catch (e) {
    // closing Google's window is not an error. Android also says "canceled"
    // when the app is not registered, so there the reason is shown
    if (e.code == GoogleSignInExceptionCode.canceled &&
        defaultTargetPlatform == TargetPlatform.iOS) return true;
    signInError = '${e.code.name} ${e.description ?? ''}';
  } catch (e) {
    signInError = '$e';
  }
  return false;
}

/// native on phones, Google's web page anywhere else
Future<bool> signInGoogle() async {
  signInError = '';
  if (defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android) return _signInNative();
  try {
    return await _db.auth.signInWithOAuth(OAuthProvider.google,
        redirectTo: 'phantomar://login',
        authScreenLaunchMode: LaunchMode.inAppBrowserView,
        queryParams: {'prompt': 'select_account'});
  } catch (_) {
    return false;
  }
}

/// coins on the server; null while signed out
final serverCoins = ValueNotifier<int?>(null);

SupabaseClient get _db => Supabase.instance.client;

Future<void> refreshCoins() async {
  if (_db.auth.currentUser == null) {
    serverCoins.value = null;
    return;
  }
  try {
    final a = await _db.rpc('my_account');
    serverCoins.value = a?['coins'] as int?;
    final p = await _db.from('player_progress').select().maybeSingle();
    progress.sync(p);
  } catch (_) {}
}

/// Asks the server for the PA of a finished match: what was added, and why if nothing.
/// The same id is sent again after a lost connection, so it is paid only once.
Future<({int amount, String note})> claimMatchReward(bool won) async {
  final user = _db.auth.currentUser;
  if (user == null || user.isAnonymous) {
    return (
      amount: 0,
      note: tr('لن يزيد PA حتى تسجل الدخول بحساب Google', 'Sign in with Google to earn PA')
    );
  }
  final match = _uuid();
  var why = '';
  for (var attempt = 0; attempt < 4; attempt++) {
    if (attempt > 0) await Future.delayed(Duration(seconds: 2 * attempt));
    try {
      final r = await _db.rpc('claim_match_reward',
          params: {'p_match': match, 'p_won': won}).timeout(const Duration(seconds: 8));
      if (r['ok'] != true) return (amount: 0, note: 'PA: ${r['error']}');
      serverCoins.value = r['coins'] as int;
      final amount = r['amount'] as int;
      return (
        amount: amount,
        note: amount == 0 ? tr('وصلت الحد اليومي 1000', 'Daily limit of 1000 reached') : ''
      );
    } on PostgrestException catch (e) {
      why = 'PA ${e.code}: ${e.message}';
    } catch (_) {
      why = tr('لا يوجد اتصال بالسيرفر', 'No connection to the server');
    }
  }
  return (amount: 0, note: why);
}

String _uuid() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

const _gold = Color(0xFFFFB62E), _navy = Color(0xFF0E2046);
TextStyle _t(double s, [Color c = Colors.white]) =>
    TextStyle(fontSize: s, color: c, fontWeight: FontWeight.w900);

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountState();
}

class _AccountState extends State<AccountScreen> {
  List<Map<String, dynamic>> wheel = [];
  final pending = <String, String>{}; // same id is resent after a lost connection
  double turns = 0;
  bool busy = false;
  String message = '';
  late final sub = _db.auth.onAuthStateChange.listen((_) => load(), onError: (_) {
    if (mounted) setState(() => message = 'لم يتم تسجيل الدخول، حاول مرة أخرى');
  });

  @override
  void initState() {
    super.initState();
    sub;
    load();
  }

  @override
  void dispose() {
    sub.cancel();
    super.dispose();
  }

  Future<void> load() async {
    await refreshCoins();
    if (_db.auth.currentUser != null) {
      try {
        wheel = await _db.from('prizes').select('id, coins').eq('game_id', 'wheel').order('id');
      } catch (_) {
        message = 'تعذر الاتصال بالسيرفر';
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> google() async {
    if (!await signInGoogle() && mounted) setState(() => message = 'تعذر فتح Google');
  }

  Future<void> play(String game) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final r = await _db.rpc('play',
          params: {'p_game': game, 'p_request': pending.putIfAbsent(game, _uuid)});
      pending.remove(game);
      if (!mounted) return;
      if (r['ok'] != true) {
        message = switch (r['error']) {
          'not_enough_coins' => 'رصيدك لا يكفي',
          'too_many_requests' => 'انتظر دقيقة ثم حاول',
          _ => 'تعذر تنفيذ الطلب',
        };
      } else {
        final i = wheel.indexWhere((p) => p['id'] == r['prize_id']);
        if (game == 'wheel' && i >= 0) {
          // five full turns, then stop with the won slice under the pointer
          setState(() => turns = turns.ceilToDouble() + 5 + 1 - (i + 0.5) / wheel.length);
          await Future.delayed(const Duration(seconds: 4));
        }
        if (!mounted) return;
        message = 'ربحت ${r['won']} PA';
        serverCoins.value = r['coins'] as int;
      }
    } catch (_) {
      message = 'انقطع الاتصال، اضغط مرة أخرى';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget button(String text, Color color, VoidCallback? tap) => Padding(
      padding: const EdgeInsets.all(6),
      child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: color, minimumSize: const Size(260, 52)),
          onPressed: tap,
          child: Text(text, style: _t(18))));

  @override
  Widget build(BuildContext context) {
    final signedIn = _db.auth.currentUser != null;
    return Scaffold(
      backgroundColor: _navy,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Stack(children: [
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (signedIn && wheel.isNotEmpty) ...[
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.arrow_drop_down, color: _gold, size: 48),
                      AnimatedRotation(
                        turns: turns,
                        duration: const Duration(seconds: 4),
                        curve: Curves.easeOutCubic,
                        child: CustomPaint(
                            size: const Size(260, 260),
                            painter: _Wheel([for (final p in wheel) p['coins'] as int])),
                      ),
                    ]),
                    const SizedBox(width: 40),
                  ],
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    if (!signedIn) ...[
                      Text('سجّل الدخول', style: _t(28)),
                      button('المتابعة بحساب Google', const Color(0xFF1E6FE8), google),
                    ] else ...[
                      ValueListenableBuilder(
                          valueListenable: serverCoins,
                          builder: (_, c, __) => Text('رصيدك ${c ?? '...'} PA', style: _t(28, _gold))),
                      button('لف العجلة (مجانية يومياً، ثم 100)', const Color(0xFF399B79),
                          busy ? null : () => play('wheel')),
                      button('افتح صندوق الحظ (250)', const Color(0xFF8A4FD8),
                          busy ? null : () => play('box')),
                      if (_db.auth.currentUser!.isAnonymous)
                        button('الدخول بـGoogle (رصيد الضيف لا ينتقل)', const Color(0xFF1E6FE8), google)
                      else
                        TextButton(
                            onPressed: busy ? null : () => _db.auth.signOut(),
                            child: Text('تسجيل الخروج', style: _t(15))),
                    ],
                    const SizedBox(height: 8),
                    Text(message, style: _t(20, _gold)),
                  ]),
                ]),
              ),
            ),
            IconButton.filled(
                onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back)),
          ]),
        ),
      ),
    );
  }
}

class _Wheel extends CustomPainter {
  const _Wheel(this.values);
  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2, step = 2 * pi / values.length;
    canvas.translate(r, r);
    for (var i = 0; i < values.length; i++) {
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), -pi / 2 + i * step, step, true,
          Paint()..color = Colors.primaries[i * 3 % Colors.primaries.length]);
      final label = TextPainter(
          text: TextSpan(text: '${values[i]}', style: _t(20)),
          textDirection: TextDirection.ltr)
        ..layout();
      canvas.save();
      canvas.rotate((i + 0.5) * step);
      label.paint(canvas, Offset(-label.width / 2, -r * 0.75));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Wheel old) => old.values.join() != values.join();
}
