import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// true when version a is older than version b, like 1.2.0 and 1.10.0
bool older(String a, String b) {
  List<int> parts(String v) =>
      [for (final p in '${v.split('+').first}.0.0'.split('.').take(3)) int.tryParse(p.trim()) ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] < y[i];
  }
  return false;
}

/// sits above the whole game and shows the update window when needed
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;
  @override
  State<UpdateGate> createState() => _UpdateState();
}

class _UpdateState extends State<UpdateGate> {
  Map<String, dynamic>? release;
  bool forced = false, later = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check() async {
    try {
      final mine = (await PackageInfo.fromPlatform()).version;
      final saved = await SharedPreferences.getInstance();
      Map<String, dynamic>? r;
      try {
        r = await Supabase.instance.client
            .from('app_release')
            .select()
            .eq('platform', Theme.of(context).platform == TargetPlatform.iOS ? 'ios' : 'android')
            .maybeSingle()
            .timeout(const Duration(seconds: 8));
        if (r != null) await saved.setString('min_version', r['min_version']);
      } catch (_) {
        // offline: a forced update seen before stays forced
      }
      final minimum = r?['min_version'] ?? saved.getString('min_version') ?? '0';
      final must = older(mine, minimum);
      if (mounted && (must || (r != null && older(mine, r['latest_version'])))) {
        setState(() {
          forced = must;
          release = r ?? {};
        });
      }
    } catch (_) {}
  }

  Future<void> update() async {
    final url = Uri.tryParse(release?['download_url'] ?? '');
    var opened = false;
    if (url != null && url.scheme == 'https') {
      try {
        opened = await launchUrl(url, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (mounted) setState(() => error = opened ? '' : 'تعذر فتح الرابط، تأكد من الإنترنت ثم حاول');
    if (release?['download_url'] == null) check();
  }

  TextStyle style(double size, [Color color = Colors.white]) => TextStyle(
      fontSize: size, color: color, fontWeight: FontWeight.w800, decoration: TextDecoration.none);

  @override
  Widget build(BuildContext context) {
    final r = release;
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      if (r != null && (forced || !later)) ...[
        const ModalBarrier(color: Color(0xE6050A1F), dismissible: false),
        Material(
          type: MaterialType.transparency,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Center(
              child: Container(
                width: 440,
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF0E2046), Color(0xFF2A1660)]),
                    border: Border.all(color: const Color(0xFF1E9BFF), width: 2),
                    borderRadius: BorderRadius.circular(18)),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Image.asset('assets/logo.png', height: 60),
                    Text('يتوفر تحديث جديد!', style: style(24)),
                    if (r['latest_version'] != null)
                      Text('الإصدار ${r['latest_version']}، بتاريخ ${r['release_date']}',
                          style: style(14, const Color(0xFFB9A8FF))),
                    const SizedBox(height: 8),
                    Text(r['description'] ?? 'اتصل بالإنترنت ثم اضغط تحديث الآن',
                        textAlign: TextAlign.center, style: style(15)),
                    if (forced) Text('هذا التحديث إجباري', style: style(14, const Color(0xFFFFB62E))),
                    const SizedBox(height: 12),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF6A3CE0), minimumSize: const Size(220, 48)),
                        onPressed: update,
                        child: Text('تحديث الآن', style: style(17))),
                    if (!forced)
                      TextButton(
                          onPressed: () => setState(() => later = true),
                          child: Text('لاحقاً', style: style(15))),
                    if (error.isNotEmpty) Text(error, style: style(13, const Color(0xFFFFB62E))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}
