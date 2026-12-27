import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'health_bar.dart';
import 'target_test.dart';

// the publishable key is meant to be inside the app. Never put a secret key here.
Future<void> initOnline() => Supabase.initialize(
    url: 'https://ggzsozswelaulowkbtje.supabase.co',
    anonKey: 'sb_publishable_ZO38tg_knLpAuAyNT9K0Hg_sfqt31nu');

SupabaseClient get _db => Supabase.instance.client;

String _uuid() {
  final r = Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// real rooms; the test button stands in for the camera until the next stage
class OnlineRooms extends StatefulWidget {
  const OnlineRooms({super.key});
  @override
  State<OnlineRooms> createState() => _OnlineState();
}

class _OnlineState extends State<OnlineRooms> {
  final name = TextEditingController(), entry = TextEditingController();
  String? code;
  List players = [];
  bool host = false, asking = false;
  String message = '';
  Timer? timer;

  @override
  void dispose() {
    timer?.cancel();
    if (code != null) _db.rpc('leave_room', params: {'p_code': code}).then((_) {}, onError: (_) {});
    name.dispose();
    entry.dispose();
    super.dispose();
  }

  Future<dynamic> call(String f, Map<String, dynamic> p) async {
    try {
      if (_db.auth.currentUser == null) await _db.auth.signInAnonymously();
      final r = await _db.rpc(f, params: p).timeout(const Duration(seconds: 8));
      if (r is Map && r['error'] != null) {
        say(const {
          'no_room': 'لا توجد غرفة بهذا الرمز',
          'full': 'الغرفة ممتلئة',
          'same_team': 'هذا من فريقك',
          'you_are_out': 'أنت مهزوم',
          'target_out': 'اللاعب مهزوم',
          'target_offline': 'اللاعب غير متصل',
        }[r['error']] ?? 'تعذر الطلب: ${r['error']}');
        return null;
      }
      return r ?? true;
    } catch (e) {
      say('خطأ في الاتصال: $e');
      return null;
    }
  }

  void say(String text) {
    if (mounted) setState(() => message = text);
  }

  Future<void> enter(String f, Map<String, dynamic> p) async {
    final r = await call(f, p);
    if (r == null || !mounted) return;
    setState(() {
      code = r['code'];
      message = '';
    });
    // a light check once a second is enough for health, even on old phones
    timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
    refresh();
  }

  Future<void> refresh() async {
    if (asking || code == null) return;
    asking = true;
    final r = await call('room_state', {'p_code': code});
    asking = false;
    if (r != null && mounted) {
      setState(() {
        players = r['players'];
        host = r['host'] == true;
      });
    }
  }

  Future<void> shoot(String target) async {
    if (await call('hit', {'p_code': code, 'p_target': target, 'p_shot': _uuid()}) != null) {
      say('إصابة');
      refresh();
    }
  }

  Widget button(String text, VoidCallback tap) => Padding(
      padding: const EdgeInsets.all(4), child: FilledButton(onPressed: tap, child: Text(text)));

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF0E2046),
      body: SafeArea(
          child: Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white, fontSize: 18),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Align(
                alignment: Alignment.centerRight,
                child: IconButton.filled(
                    onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back))),
            button('تجربة الإصابة على أي شخص',
                () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TargetTest()))),
            if (code == null) ...[
              TextField(
                  controller: name,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(hintText: 'اسمك', hintStyle: TextStyle(color: Colors.white54))),
              TextField(
                  controller: entry,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(hintText: 'رمز الغرفة', hintStyle: TextStyle(color: Colors.white54))),
              Wrap(children: [
                button('انضمام', () => enter('join_room', {'p_code': entry.text.trim(), 'p_name': name.text})),
                button('إنشاء غرفة فرق', () => enter('create_room', {'p_mode': 'teams', 'p_size': 12, 'p_name': name.text})),
                button('إنشاء الكل ضد الكل', () => enter('create_room', {'p_mode': 'ffa', 'p_size': 6, 'p_name': name.text})),
              ]),
            ] else ...[
              SelectableText('رمز الغرفة: $code', style: const TextStyle(color: Colors.white, fontSize: 26)),
              for (final p in players)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('${p['name']}  فريق ${p['team']}${p['me'] ? ' (أنت)' : ''}${p['online'] ? '' : ' (غير متصل)'}'),
                    HpBar(p['hp'], maxHp: 100),
                    if (p['hp'] == 0) const Text('مهزوم'),
                    if (!p['me']) button('إصابة تجريبية', () => shoot(p['id'])),
                  ]),
                ),
              if (host) button('إعادة الصحة للجميع', () async {
                await call('restart_room', {'p_code': code});
                refresh();
              }),
            ],
            Text(message, style: const TextStyle(color: Color(0xFFFFB62E), fontSize: 18)),
          ]),
        ),
      )));
}
