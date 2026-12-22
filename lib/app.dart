import 'dart:ui' as ui;
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'main.dart' show Game;
import 'progress.dart';
import 'ranks.dart';
import 'perf.dart';

const playerName = 'hzam12l';
const neon = Color(0xFF399B79);
const dark = Color(0xFFF5FCF8);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await progress.load();
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.light, colorSchemeSeed: neon, iconTheme: const IconThemeData(color: Color(0xFF245C49)), textTheme: ThemeData.light().textTheme.apply(bodyColor: const Color(0xFF245C49), displayColor: const Color(0xFF245C49))),
      home: const Menu(), builder: (_, child) => PerfMeter(child: child!)));
}

class Menu extends StatefulWidget {
  const Menu({super.key});
  @override
  State<Menu> createState() => _MenuState();
}

class _MenuState extends State<Menu> with SingleTickerProviderStateMixin {
  late final AnimationController time =
      AnimationController(vsync: this, duration: const Duration(seconds: 24))
        ..repeat();

  @override
  void dispose() {
    time.dispose();
    super.dispose();
  }

  Future<void> open(Widget page) async {
    time.stop();
    await Navigator.push(
        context,
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => page,
          transitionsBuilder: (_, a, __, child) =>
              FadeTransition(opacity: a, child: child),
        ));
    if (mounted) time.repeat();
  }

  void panel(String title, Widget body) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: dark,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: neon, width: 2)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                body,
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('إغلاق')),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void soon(String title) => panel(title, const Text('قريبا'));

  void faq() => panel(
        'الأسئلة الشائعة',
        const Column(children: [
          ExpansionTile(
            title: Text('هل اللعبة تتجسس علينا'),
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                    'لا نحن لا نتجسس على مستخدمينا. لا تستخدم اللعبة الكاميرا إلا عند تشغيل ميزات الواقع المعزز وبعد منح الإذن اللازم. ولا تعمل الكاميرا في الخلفية دون علم المستخدم.'),
              )
            ],
          ),
          ExpansionTile(
            title: Text('هل اللعبة ثقيلة الحجم وتحتاج متطلبات عالية'),
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                    'لا صممت اللعبة لتعمل على الأجهزة الضعيفة والمتوسطة أيضا دون الحاجة إلى مواصفات عالية مع توفير إعدادات رسومات تناسب قدرات جهازك.'),
              )
            ],
          ),
        ...extraFaq, ]),
      );

  void settings() => panel(
        'الإعدادات',
        Column(children: [
          for (final name in [
            'جودة الرسومات',
            'حساسية التصويب',
            'الصوت',
            'الكاميرا'
          ])
            ListTile(title: Text(name), trailing: const Text('قريبا')),
          ListTile(title: const Text('الأسئلة الشائعة'), onTap: faq),
        ]),
      );

  double extra(BuildContext context) {
    final s = MediaQuery.sizeOf(context);
    return max(0.0, 941 * s.width / s.height - 1672);
  }

  double shift(double x) {
    final s = MediaQuery.sizeOf(context);
    final p = MediaQuery.paddingOf(context);
    if (x < 370) return p.left * 941 / s.height;
    if (x < 1000) return extra(context) / 2;
    return extra(context) - p.right * 941 / s.height;
  }

  Widget at(double x, double y, double w, double h, Widget child) =>
      Positioned(left: x + shift(x), top: y, width: w, height: h, child: child);

  Widget tile(IconData icon, String text, VoidCallback onTap) => Neon(
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 46),
          label(text, 21),
        ]),
      );

  Widget row(Widget icon, String text, double size, VoidCallback onTap,
          {bool strong = false}) =>
      Neon(
        strong: strong,
        onTap: onTap,
        child: Row(textDirection: TextDirection.ltr, children: [
          const SizedBox(width: 28),
          SizedBox(width: 100, child: Center(child: icon)),
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown, child: label(text, size))),
          const SizedBox(width: 20),
        ]),
      );

  Widget label(String text, double size) => Text(text,
      textDirection: TextDirection.rtl,
      style: TextStyle(
          fontSize: size, fontWeight: FontWeight.w800, color: Color(0xFF245C49)));

  Widget profile() => Neon(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(textDirection: TextDirection.ltr, children: [
            Container(
              width: 90,
              decoration: BoxDecoration(
                  border: Border.all(color: Color(0xFFBDEBD8)),
                  borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.person, size: 70),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  textDirection: TextDirection.ltr,
                  children: [
                    const Text(playerName,
                        style: TextStyle(
                            fontSize: 26, fontWeight: FontWeight.bold)),
                    label('المستوى 1', 19),
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(
                        value: 0.72,
                        minHeight: 9,
                        color: neon,
                        backgroundColor: Color(0xFFBDEBD8)),
                  ]),
            ),
            const SizedBox(width: 12),
            Image.asset('assets/rank.png', width: 74),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE9F8F1),
      body: Stack(fit: StackFit.expand, children: [
        RepaintBoundary(child: CustomPaint(painter: Backdrop(time))),
        FittedBox(
          child: SizedBox(
            width: 1672 + extra(context),
            height: 941,
            child: Stack(children: [
              at(370, 140, 930, 310, const Logo()),
              at(28, 23, 147, 97,
                  tile(Icons.settings, 'الإعدادات', settings)),
              at(196, 23, 148, 97,
                  tile(Icons.bar_chart, 'الإحصائيات', () => soon('الإحصائيات'))),
              at(366, 23, 147, 97,
                  tile(Icons.card_giftcard, 'المكافآت', () => open(const RanksPage(medals: true)))),
              at(1231, 21, 416, 110, ProfileCard(onTap: () => open(const RanksPage()))),
              at(
                  38,
                  462,
                  486,
                  132,
                  row(const Icon(Icons.play_arrow_rounded, size: 110),
                      'بدء اللعبة', 44, () => open(const Arena()),
                      strong: true)),
              at(
                  34,
                  607,
                  447,
                  86,
                  row(Image.asset('assets/robot.png', width: 76, color: const Color(0xFF245C49)), 'ضد الدرون', 29,
                      () => soon('ضد الدرون'))),
              at(
                  34,
                  698,
                  447,
                  86,
                  row(const Icon(Icons.groups, size: 70), 'ضد أصدقائك', 29,
                      () => soon('ضد أصدقائك'))),
              at(
                  27,
                  833,
                  281,
                  78,
                  row(const Icon(Icons.help_outline, size: 50),
                      'الأسئلة الشائعة', 21, faq)),
              at(1443, 484, 201, 92,
                  tile(Icons.emoji_events, 'النتائج', () => soon('النتائج'))),
              at(
                  1443,
                  587,
                  201,
                  91,
                  tile(
                      Icons.smart_display,
                      'المقطع التعليمي',
                      () => panel(
                          'طريقة اللعب',
                          const Text(
                              'إطلاق: لإطلاق النار\nتلقيم: لتعبئة الذخيرة\nضوء: لتشغيل ضوء الكاميرا')))),
              at(
                  1443,
                  681,
                  201,
                  91,
                  Neon(
                    onTap: () => panel('اختيار السلاح',
                        const Text('الفرد\nالسلاح\nالشوتجن\n\nالاختيار قريبا')),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CustomPaint(
                              size: Size(90, 40), painter: Rifle()),
                          label('اختيار السلاح', 21),
                        ]),
                  )),
              at(
                  1304,
                  790,
                  342,
                  92,
                  row(const Icon(Icons.tune, size: 60), 'تخصيص أزرار التحكم',
                      21, () => soon('تخصيص أزرار التحكم'))),
              at(
                  500,
                  862,
                  672,
                  40,
                  const Center(
                      child: Text('───   PLAY  •  SHOOT  •  WIN   ───',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              fontSize: 22,
                              letterSpacing: 4,
                              fontStyle: FontStyle.italic,
                              color: Color(0xFF399B79))))),
            ]),
          ),
        ),
      ]),
    );
  }
}

class Arena extends StatelessWidget {
  const Arena({super.key});

  @override
  Widget build(BuildContext context) => Stack(children: [
        const Game(),
        Positioned(
          left: 110,
          top: 28,
          child: Material(
            type: MaterialType.transparency,
            child: IconButton.filledTonal(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.home)),
          ),
        ),
      ]);
}

class Neon extends StatefulWidget {
  const Neon({super.key, required this.child, this.onTap, this.strong = false});
  final Widget child;
  final VoidCallback? onTap;
  final bool strong;
  @override
  State<Neon> createState() => _NeonState();
}

class _NeonState extends State<Neon> {
  bool over = false, down = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: widget.onTap == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => over = true),
        onExit: (_) => setState(() => over = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => down = true),
          onTapUp: (_) => setState(() => down = false),
          onTapCancel: () => setState(() => down = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: down ? 0.95 : 1,
            duration: const Duration(milliseconds: 90),
            child: CustomPaint(
              painter: Frame(over || down, widget.strong),
              child: SizedBox.expand(child: widget.child),
            ),
          ),
        ),
      );
}

class Frame extends CustomPainter {
  Frame(this.lit, this.strong);
  final bool lit, strong;

  @override
  void paint(Canvas canvas, Size s) {
    const c = 16.0;
    final path = Path()
      ..addPolygon([
        const Offset(c, 0),
        Offset(s.width - c, 0),
        Offset(s.width, c),
        Offset(s.width, s.height - c),
        Offset(s.width - c, s.height),
        Offset(c, s.height),
        Offset(0, s.height - c),
        const Offset(0, c),
      ], true);
    final glow = (strong ? 0.22 : 0.09) + (lit ? 0.14 : 0);
    for (final w in [18.0, 11.0, 6.0]) {
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..color = neon.withValues(alpha: glow));
    }
    canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                strong ? const Color(0xF0BDEBD8) : const Color(0xF2FFFFFF),
                const Color(0xF2F5FCF8),
              ]).createShader(Offset.zero & s));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strong ? 4 : 2.5
          ..color = lit || strong ? const Color(0xFF79D5B1) : neon);
  }

  @override
  bool shouldRepaint(Frame old) => old.lit != lit || old.strong != strong;
}

class Logo extends StatefulWidget {
  const Logo({super.key});
  @override
  State<Logo> createState() => _LogoState();
}

class _LogoState extends State<Logo> with SingleTickerProviderStateMixin {
  late final AnimationController time =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))
        ..repeat();

  @override
  void dispose() {
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: time,
        child: Image.asset('assets/logo.png', fit: BoxFit.fill),
        builder: (_, child) {
          final x = -1.6 + 3.2 * min(1.0, time.value * 4);
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (r) => LinearGradient(
              begin: Alignment(x - 0.2, -0.3),
              end: Alignment(x + 0.2, 0.3),
              colors: const [
                Color(0x00FFFFFF),
                Color(0xCCFFFFFF),
                Color(0x00FFFFFF),
              ],
            ).createShader(r),
            child: child,
          );
        },
      );
}

class Rifle extends CustomPainter {
  const Rifle();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Color(0xFF245C49);
    canvas.translate(45, 20);
    canvas.rotate(-0.22);
    canvas.translate(-45, -20);
    canvas.drawPath(
        Path()
          ..addPolygon(const [
            Offset(0, 16), Offset(22, 12), Offset(64, 12), Offset(64, 15),
            Offset(90, 15), Offset(90, 20), Offset(62, 20), Offset(60, 24),
            Offset(50, 24), Offset(54, 38), Offset(45, 38), Offset(40, 24),
            Offset(32, 24), Offset(28, 34), Offset(21, 34), Offset(23, 23),
            Offset(0, 30),
          ], true),
        p);
    canvas.drawRect(const Rect.fromLTWH(30, 6, 24, 4), p);
  }

  @override
  bool shouldRepaint(Rifle old) => false;
}

class Backdrop extends CustomPainter {
  Backdrop(this.time) : super(repaint: time);
  final Animation<double> time;
  static const mint = Color(0xFF79D5B1);
  static final layers = <ui.Image>[];
  static bool building = false;

  static void puff(Canvas canvas, Offset c, double rx, double ry, double alpha) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(rx, ry);
    canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(colors: [
            neon.withValues(alpha: alpha),
            neon.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)));
    canvas.restore();
  }

  static void ribbon(Canvas canvas, List<double> p) {
    void line(double shift, double width, double blur, Color color) {
      canvas.drawPath(
          Path()
            ..moveTo(p[0], p[1] + shift)
            ..cubicTo(p[2], p[3] + shift * 2, p[4], p[5] - shift, p[6],
                p[7] + shift * 0.4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = color
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    }

    line(0, 80, 30, neon.withValues(alpha: 0.28));
    line(8, 30, 12, neon.withValues(alpha: 0.38));
    for (var k = -3; k <= 3; k++) {
      line(k * 9.0, 4, 3, mint.withValues(alpha: k == 0 ? 0.85 : 0.28));
    }
  }

  static void sky(Canvas canvas) {
    puff(canvas, const Offset(836, 300), 620, 430, 0.30);
    puff(canvas, const Offset(120, 380), 420, 260, 0.22);
    puff(canvas, const Offset(1560, 360), 420, 280, 0.22);
    ribbon(canvas, [-40, 210, 420, 330, 420, 770, 900, 740]);
    ribbon(canvas, [-40, 330, 300, 420, 560, 560, 820, 790]);
  }

  static void right(Canvas canvas) {
    ribbon(canvas, [1712, 300, 1350, 600, 900, 520, 420, 800]);
    ribbon(canvas, [1712, 420, 1450, 640, 1150, 640, 880, 790]);
  }

  static void smoke(Canvas canvas) {
    for (var i = 0; i < 18; i++) {
      final side = (i < 6 || i > 11) ? 1.0 : 0.6;
      final o = Offset(i * 100.0, 770);
      puff(canvas, o, 130, 55 + (i % 4) * 22 * side, 0.34);
      if (i % 3 == 0) puff(canvas, o.translate(0, -40), 60, 80 * side, 0.30);
    }
  }

  static void floor(Canvas canvas) {
    const r = Rect.fromLTRB(-60, 790, 1732, 941);
    canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFBDEBD8), Color(0xFFF5FCF8)]).createShader(r));
    puff(canvas, const Offset(836, 793), 800, 14, 0.95);
    for (var i = 0; i < 26; i++) {
      puff(canvas, Offset((i * 0.618 % 1) * 1672, 835 + (i % 4) * 12),
          8 + (i % 3) * 7, 45 + (i % 5) * 9, 0.35);
    }
    for (var i = 0; i < 7; i++) {
      puff(canvas, Offset((i * 271 % 1672).toDouble(), 815 + i * 18), 260, 3,
          0.55);
    }
  }

  // blurred layers are rendered once, at half size
  static Future<void> build() async {
    for (final draw in [sky, right, smoke, floor]) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(0.5)
        ..translate(60, 0);
      draw(canvas);
      final picture = recorder.endRecording();
      layers.add(await picture.toImage(896, 471));
      picture.dispose();
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    if (perfNoBackground) return;
    if (!building) {
      building = true;
      build();
    }
    final a = time.value * 2 * pi;
    canvas.save();
    canvas.scale(s.width / 1672, s.height / 941);
    if (layers.length == 4) {
      final move = [
        Offset(sin(a * 2) * 40, cos(a * 3) * 18),
        Offset(-sin(a * 2) * 40, sin(a * 3) * 18),
        Offset(sin(a * 3) * 50, cos(a * 4) * 10),
        Offset.zero,
      ];
      final paint = Paint()..filterQuality = FilterQuality.low;
      for (var i = 0; i < 4; i++) {
        canvas.drawImageRect(
            layers[i],
            const Rect.fromLTWH(0, 0, 896, 471),
            const Rect.fromLTWH(-60, 0, 1792, 942).shift(move[i]),
            paint);
      }
    }
    for (var i = 0; i < 20; i++) {
      final o = Offset((i * 0.381 % 1) * 1672 + sin(a + i) * 14,
          ((i * 0.237 - time.value) % 1) * 800);
      final r = 6.0 + (i % 4) * 4;
      final turn = a * (1 + i % 3) + i;
      canvas.drawPath(
          Path()
            ..addPolygon([
              for (var k = 0; k < 3; k++)
                o +
                    Offset(cos(turn + k * 2.1), sin(turn + k * 2.1)) *
                        (k == 0 ? r * 1.7 : r)
            ], true),
          Paint()..color = mint.withValues(alpha: 0.65));
    }
    canvas.restore();

    // start button pulse, without blur
    final k = min(s.width / 1672, s.height / 941);
    canvas.translate(
        MediaQueryData.fromView(
                WidgetsBinding.instance.platformDispatcher.views.first)
            .padding
            .left,
        (s.height - 941 * k) / 2);
    canvas.scale(k);
    final wave = (1 - cos(a * 6)) / 2;
    for (final w in [44.0, 28.0, 14.0]) {
      canvas.drawRect(
          const Rect.fromLTWH(46, 470, 470, 116),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * (0.6 + 0.4 * wave)
            ..color = mint.withValues(alpha: 0.10 + 0.14 * wave));
    }
  }

  @override
  bool shouldRepaint(Backdrop old) => false;
}
