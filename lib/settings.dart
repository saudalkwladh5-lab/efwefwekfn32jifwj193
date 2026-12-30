import 'dart:async';
import 'dart:math';
import 'dart:ui' show PathMetric;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'controls.dart';
import 'languages.dart';

class Settings extends ChangeNotifier {
  static const defaultMusic = .5, defaultQuality = 'عالية', defaultLanguage = 'العربية';
  double music = defaultMusic;
  String quality = defaultQuality;
  String language = defaultLanguage;
  bool get rtl => const ['العربية', 'اردو', 'فارسی'].contains(language);
  String tr(String ar, String en) {
    if (language == 'العربية') return ar;
    final i = textKeys.indexOf(en);
    return i < 0 ? en : translations[language]?[i] ?? en;
  }

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      music = p.getDouble('music') ?? defaultMusic;
      quality = p.getString('quality') ?? defaultQuality;
      language = p.getString('language') ?? defaultLanguage;
      notifyListeners();
    } catch (_) {
      // nothing saved yet or storage blocked: keep the defaults
    }
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('music', music);
    await p.setString('quality', quality);
    await p.setString('language', language);
  }

  void set({double? music, String? quality, String? language}) {
    this.language = language ?? this.language;
    this.music = music ?? this.music;
    this.quality = quality ?? this.quality;
    notifyListeners();
  }
}

final settings = Settings();

// Arabic when Arabic is chosen, the chosen language or English otherwise
String tr(String ar, String en) => settings.tr(ar, en);

// a popup over the menu, so the music keeps playing while it is adjusted
void openSettings(BuildContext context) => showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (_, __, ___) => const _SettingsScreen(),
    transitionBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: const Interval(0, .6)),
        child: ScaleTransition(
            scale: Tween(begin: .82, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
            child: child)));

const _style = TextStyle(
    color: Colors.white, fontWeight: FontWeight.w800, decoration: TextDecoration.none, height: 1.2);

Widget _ar(String text, double size, [Alignment alignment = Alignment.center]) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 450),
    layoutBuilder: (current, old) => Stack(fit: StackFit.expand, children: [...old, if (current != null) current]),
    child: FittedBox(
        key: ValueKey(text),
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(text,
            textDirection: settings.rtl ? TextDirection.rtl : TextDirection.ltr,
            style: _style.copyWith(fontSize: size))));

// the X of the picture turns a quarter before it acts
class _Spin extends StatefulWidget {
  const _Spin(this.image, this.onTap);
  final String image;
  final VoidCallback onTap;
  @override
  State<_Spin> createState() => _SpinState();
}

class _SpinState extends State<_Spin> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));

  Future<void> _go() async {
    if (_c.isAnimating) return;
    await _c.forward(from: 0);
    if (mounted) widget.onTap();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _go,
      child: Center(
          child: RotationTransition(
              turns: Tween(begin: 0.0, end: .25).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
              child: Image.asset('assets/ui/${widget.image}.png', width: 68, height: 68))));
}

Widget _at(double l, double t, double w, double h, Widget child) =>
    Positioned(left: l, top: t, width: w, height: h, child: child);

// a row or button that flashes when touched
class _Flash extends StatefulWidget {
  const _Flash({required this.child});
  final Widget child;
  @override
  State<_Flash> createState() => _FlashState();
}

class _FlashState extends State<_Flash> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450), value: 1);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _c.forward(from: 0),
      child: Stack(fit: StackFit.expand, children: [
        widget.child,
        IgnorePointer(
            child: AnimatedBuilder(
                animation: _c,
                builder: (_, __) => DecoratedBox(
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        color: const Color(0xFF9FE8FF).withValues(alpha: .35 * (1 - _c.value)),
                        border: Border.all(color: Colors.white.withValues(alpha: 1 - _c.value), width: 3))))),
      ]));
}

Widget _row(double l, double t, double w, double h, VoidCallback f) => _at(l, t, w, h,
    _Flash(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: f, child: const SizedBox.expand())));

// the gear on the main menu turns once, then the settings open
class GearButton extends StatefulWidget {
  const GearButton({super.key});
  @override
  State<GearButton> createState() => _GearButtonState();
}

class _GearButtonState extends State<GearButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  Future<void> _go() async {
    if (_c.isAnimating) return;
    await _c.forward(from: 0);
    if (mounted) openSettings(context);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _go,
      child: Center(
          child: RotationTransition(
              turns: CurvedAnimation(parent: _c, curve: Curves.easeInOut),
              child: Image.asset('assets/ui/gear.png', width: 48, height: 48))));
}

// the outline of the questions panel, in the pixels of its picture
const _faqEdge = [
  Offset(72, 140), Offset(128, 83), Offset(428, 86), Offset(478, 32), Offset(1196, 32), Offset(1248, 86), //
  Offset(1442, 90), Offset(1502, 150), Offset(1566, 150), Offset(1600, 185), Offset(1600, 840),
  Offset(1545, 894), Offset(130, 894), Offset(72, 838),
];

enum _Page { main, faq }

class _SettingsScreen extends StatefulWidget {
  const _SettingsScreen();
  @override
  State<_SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<_SettingsScreen> with TickerProviderStateMixin {
  late final AnimationController _light =
      AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat();
  // what was saved, to go back to when closing without saving
  // 1 while the language window is open
  late final AnimationController _picker =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);
  String _query = '';
  double _music = settings.music;
  String _quality = settings.quality;
  String _language = settings.language;
  _Page _page = _Page.main;
  String? _list; // 'quality' or 'language'
  String? _note;
  int _noteNumber = 0;
  bool _saved = false;
  Timer? _noteTimer;
  bool _dragging = false;

  @override
  void dispose() {
    _noteTimer?.cancel();
    _light.dispose();
    _picker.dispose();
    super.dispose();
  }

  // the window shrinks into the language box, then greets in the new language
  Future<void> _closeLanguages([String? chosen]) async {
    if (_picker.isAnimating) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (chosen != null) {
      HapticFeedback.lightImpact();
      settings.set(language: chosen);
    }
    await _picker.reverse(from: 1);
    if (!mounted) return;
    setState(() => _list = null);
    if (chosen != null) _say(greetings[chosen] ?? '');
  }

  void _close() {
    settings.set(music: _music, quality: _quality, language: _language);
    Navigator.pop(context);
  }

  void _say(String text, {bool saved = false}) {
    _noteTimer?.cancel();
    setState(() {
      _note = text;
      _saved = saved;
      _noteNumber++;
    });
    _noteTimer = Timer(const Duration(milliseconds: 2200), () => setState(() => _note = null));
  }

  void _drag(bool on, [double? x]) {
    if (x != null) _slide(x);
    setState(() => _dragging = on);
  }

  Future<void> _save() async {
    try {
      await settings.save();
      _music = settings.music;
      _quality = settings.quality;
      _language = settings.language;
      if (mounted) _say(settings.tr('تم الحفظ', 'Saved'), saved: true);
    } catch (_) {
      if (mounted) _say(settings.tr('تعذر الحفظ', 'Could not save'));
    }
  }

  void _slide(double x) => settings.set(music: ((x - 26) / 650).clamp(0.0, 1.0));

  Widget _edge(List<Offset> points) =>
      IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _Light(_light, points))));

  Widget _main() => SizedBox(
      width: 1672,
      height: 941,
      child: Stack(children: [
        Positioned.fill(child: Image.asset('assets/ui/settings.jpg', fit: BoxFit.fill)),
        // music: empty track, the filled bar cut to the value, then the knob
        _at(
            356,
            332,
            650,
            37,
            DecoratedBox(
                decoration: BoxDecoration(
                    color: const Color(0xFF02102E),
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(color: const Color(0xFF1E5AAE), width: 3)))),
        _at(
            356,
            332,
            650 * settings.music,
            37,
            DecoratedBox(
                decoration: BoxDecoration(
                    color: const Color(0xFF3299F5), borderRadius: BorderRadius.circular(19)))),
        _at(
            356 + 650 * settings.music - 39,
            311,
            78,
            78,
            AnimatedScale(
                scale: _dragging ? 1.35 : 1,
                duration: const Duration(milliseconds: 120),
                child: const DecoratedBox(
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.fromBorderSide(
                            BorderSide(color: Color(0xFF2489EC), width: 14)))))),
        _at(
              356 + 650 * settings.music - 65,
              232,
              130,
              62,
              IgnorePointer(
                  child: Opacity(
                      opacity: _dragging ? 1 : 0,
                      child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: const Color(0xF2021A48),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF3299F5), width: 2),
                          boxShadow: const [BoxShadow(color: Color(0x993299F5), blurRadius: 16)]),
                      child: Center(child: Text('${(settings.music * 100).round()}%', style: _style.copyWith(fontSize: 34))))))),
        _at(
            330,
            300,
            696,
            84,
            GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _drag(true, d.localPosition.dx),
                onTapUp: (_) => _drag(false),
                onTapCancel: () => _drag(false),
                onHorizontalDragStart: (d) => _drag(true, d.localPosition.dx),
                onHorizontalDragUpdate: (d) => _slide(d.localPosition.dx),
                onHorizontalDragEnd: (_) => _drag(false),
                onHorizontalDragCancel: () => _drag(false))),
        _at(166, 302, 1346, 98, const _Flash(child: SizedBox.expand())),
        // the licence of the weapon model asks for this line
        _at(
            336,
            884,
            1000,
            40,
            const Center(
                child: Text('"animated pistol" by DJMaesen, CC BY 4.0, modified',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: Colors.white70, fontSize: 24, decoration: TextDecoration.none)))),
        _at(333, 438, 300, 50, _ar(_qualityName(settings.quality), 44)),
        _at(333, 543, 300, 50, _ar(settings.language, 44)),
        ..._words(),
        _row(166, 182, 1346, 104, () => Navigator.push(
            context, MaterialPageRoute<void>(builder: (_) => const ControlsEditor()))),
        _row(166, 418, 590, 88, () => setState(() => _list = 'quality')),
        _row(166, 524, 590, 88, () {
          _picker.value = 1;
          setState(() {
            _query = '';
            _list = 'language';
          });
        }),
        _row(166, 638, 1346, 89, () {
          // wait a moment so the flash is seen
          Future.delayed(const Duration(milliseconds: 180), () {
            if (mounted) setState(() => _page = _Page.faq);
          });
        }),
        _row(233, 754, 540, 110, () {
          settings.set(
              music: Settings.defaultMusic, quality: Settings.defaultQuality, language: Settings.defaultLanguage);
          _say(settings.tr('أعيد التعيين، اضغط حفظ التغييرات', 'Reset done, press Save'));
        }),
        _row(899, 754, 539, 110, _save),
        _at(1430, 39, 169, 92, _Spin('x_white', _close)),
        if (_list == 'quality') ..._choices(),
        if (_list == 'language')
          Positioned.fill(
              child: FadeTransition(
                  opacity: _picker,
                  child: ScaleTransition(
                      // the middle of the language box
                      alignment: const Alignment(-.456, .197),
                      scale: CurvedAnimation(parent: _picker, curve: Curves.easeInOut),
                      child: Stack(children: _languages())))),
      ]));

  List<Widget> _choices() {
    const items = ['منخفضة', 'متوسطة', 'عالية'];
    const k = 597 / 700, top = 380.0;
    return [
      Positioned.fill(
          child: GestureDetector(
              onTap: () => setState(() => _list = null), child: const ColoredBox(color: Color(0x88000000)))),
      _at(142, top, 733 * k, 486 * k, Image.asset('assets/ui/list.png', fit: BoxFit.fill)),
      for (var i = 0; i < items.length; i++)
        _at(
            142 + 58 * k,
            top + (125 + 101.5 * i) * k,
            617 * k,
            84 * k,
            GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  settings.set(quality: items[i]);
                  setState(() => _list = null);
                },
                child: Center(child: _ar(_qualityName(items[i]), 36)))),
    ];
  }

  // a faint turning globe, a search bar, then the languages that match
  List<Widget> _languages() {
    final wanted = _query.trim().toLowerCase();
    final found = [
      for (final n in allLanguages)
        if (n.toLowerCase().contains(wanted) || (englishNames[n] ?? '').toLowerCase().contains(wanted)) n
    ];
    return [
      Positioned.fill(
          child: GestureDetector(onTap: _closeLanguages, child: const ColoredBox(color: Color(0xE6000000)))),
      Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _Globe(_light))))),
      _at(
          436,
          26,
          800,
          104,
          TextField(
              onChanged: (v) => setState(() => _query = v),
              textAlign: TextAlign.center,
              style: _style.copyWith(fontSize: 38),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xF2021A48),
                  prefixIcon: const Icon(Icons.search, color: Colors.white, size: 44),
                  hintText: '🌐  Search / ابحث',
                  hintStyle: _style.copyWith(fontSize: 34, color: Colors.white54),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: const BorderSide(color: Color(0xFF3299F5), width: 3)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: const BorderSide(color: Color(0xFF5AB0FF), width: 4))))),
      for (var i = 0; i < found.length; i++)
        Positioned(
            key: ValueKey(found[i]),
            left: 106 + 210.0 * (i % 7),
            top: 156 + 126.0 * (i ~/ 7),
            width: 200,
            height: 112,
            child: _Press(onTap: () => _closeLanguages(found[i]), child: _tile(found[i]))),
      if (found.isEmpty) _at(436, 340, 800, 260, IgnorePointer(child: _NoResults(settings.tr('لا توجد نتائج', 'No results')))),
    ];
  }

  // the letters that match the search are colored
  Widget _marked(String name) {
    final style = _style.copyWith(fontSize: 36);
    final wanted = _query.trim().toLowerCase();
    final at = wanted.isEmpty ? -1 : name.toLowerCase().indexOf(wanted);
    final end = at + wanted.length;
    if (at < 0 || end > name.length) return Text(name, style: style);
    return Text.rich(TextSpan(style: style, children: [
      TextSpan(text: name.substring(0, at)),
      TextSpan(text: name.substring(at, end), style: const TextStyle(color: Color(0xFFFFD23F))),
      TextSpan(text: name.substring(end)),
    ]));
  }

  Widget _tile(String name) {
    Widget box(double pulse) {
      final chosen = settings.language == name;
      return DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                  colors: chosen
                      ? [
                          Color.lerp(const Color(0xFF1457B8), const Color(0xFF3299F5), pulse)!,
                          Color.lerp(const Color(0xFF3299F5), const Color(0xFF1457B8), pulse)!,
                        ]
                      : const [Color(0xFF021A48), Color(0xFF062A66)]),
              border: Border.all(color: const Color(0xFF3299F5), width: 3),
              boxShadow: [BoxShadow(color: const Color(0xCC2489EC), blurRadius: chosen ? 14 + 26 * pulse : 14)]),
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(flags[name] ?? '', style: _style.copyWith(fontSize: 38)),
                        const SizedBox(width: 10),
                        _marked(name),
                      ])))));
    }

    if (settings.language != name) return box(0);
    // two beats in every turn of the edge light
    return AnimatedBuilder(animation: _light, builder: (_, __) => box((1 - cos(_light.value * 8 * pi)) / 2));
  }

  // stored in Arabic, shown in the chosen language
  String _qualityName(String q) => settings.tr(q, const {'منخفضة': 'Low', 'متوسطة': 'Medium', 'عالية': 'High'}[q] ?? q);

  // the words erased from the picture, written back in the chosen language
  List<Widget> _words() {
    Widget word(double l, double t, double w, double h, String ar, String en, double size,
            [Alignment a = Alignment.center]) =>
        _at(l, t, w, h, IgnorePointer(child: _ar(settings.tr(ar, en), size, a)));
    const right = Alignment.centerRight;
    return [
      word(660, 58, 360, 76, 'الإعدادات', 'SETTINGS', 60),
      word(318, 193, 322, 48, 'إعدادات التحكم', 'Controls', 40, right),
      word(318, 241, 318, 36, 'تخصيص طريقة التحكم', 'Change how you play', 28, right),
      word(1060, 327, 325, 52, 'الموسيقى', 'Music', 42, right),
      word(950, 437, 433, 52, 'جودة الرسوميات', 'Graphics quality', 42, right),
      word(1060, 542, 325, 52, 'اللغة', 'Language', 42, right),
      word(540, 657, 422, 52, 'الأسئلة الشائعة', 'FAQ', 42, right),
      word(288, 783, 320, 52, 'إعادة تعيين', 'Reset', 42),
      word(975, 783, 325, 52, 'حفظ التغييرات', 'Save changes', 42),
    ];
  }

  static const _faq = [
    (
      'هل اللعبة تتجسس علينا ؟',
      'لا نحن لا نتجسس على مستخدمينا مثل باقي التطبيقات',
      'Does the game spy on us?',
      'No, we do not spy on our users like other apps do'
    ),
    (
      'هل اللعبة ثقيلة على جهازي ؟',
      'لا اللعبة صممت بحيث توافق الاجهزة القديمة والحديثة',
      'Is the game heavy for my device?',
      'No, it is designed for both old and new devices'
    ),
    (
      'هل يمكنني العب مع اصدقائي بدون انترنت ؟',
      'نعم اللعبة لا تحتاج الانترنت',
      'Can I play with friends without internet?',
      'Yes, the game does not need the internet'
    ),
  ];

  // question and answer slide in pair after pair
  Widget _pair(int i) {
    const tops = [186.0, 412.0, 634.0], heights = [208.0, 205.0, 209.0];
    const questions = [210.0, 436.0, 658.0], answers = [312.0, 536.0, 761.0];
    final (ar, arAnswer, en, enAnswer) = _faq[i];
    return Positioned.fill(
        child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 1000),
            curve: Interval(.15 + .22 * i, .55 + .22 * i, curve: Curves.easeOutCubic),
            builder: (_, v, child) =>
                Opacity(opacity: v, child: Transform.translate(offset: Offset(120 * (1 - v), 0), child: child)),
            child: Stack(children: [
              _at(150, tops[i], 1372, heights[i], Image.asset('assets/ui/faq${i + 1}.jpg', fit: BoxFit.fill)),
              _at(290, questions[i], 1150, 56, _ar(settings.tr(ar, en), 42)),
              _at(220, answers[i], 1270, 50, _ar(settings.tr(arAnswer, enAnswer), 34)),
            ])));
  }

  Widget _faqPage() => SizedBox(
      width: 1672,
      height: 941,
      child: Stack(children: [
        Positioned.fill(child: Image.asset('assets/ui/faq.jpg', fit: BoxFit.fill)),
        _at(560, 46, 552, 74, _ar(settings.tr('الأسئلة الشائعة', 'FAQ'), 54)),
        for (var i = 0; i < 3; i++) _pair(i),
        Positioned.fill(child: _edge(_faqEdge)),
        _at(1447, 22, 166, 104, _Spin('x2', () => setState(() => _page = _Page.main))),
      ]));

  @override
  Widget build(BuildContext context) => SafeArea(
      child: Material(
          type: MaterialType.transparency,
          child: Center(
              child: FittedBox(
                  child: SizedBox(
                      width: 1672,
                      height: 941,
                      child: ListenableBuilder(
                          listenable: settings,
                          builder: (_, __) => Stack(children: [
                                Positioned.fill(child: _page == _Page.main ? _main() : _faqPage()),
                                if (_note != null) _at(486, 858, 700, 76, _toast(_note!, _noteNumber, _saved)),
                              ])))))));
}

// the message rises from the bottom; saving also shows a glowing check
Widget _toast(String text, int number, bool saved) => TweenAnimationBuilder<double>(
    key: ValueKey(number),
    tween: Tween(begin: 1, end: 0),
    duration: const Duration(milliseconds: 380),
    curve: Curves.easeOutCubic,
    builder: (_, v, child) => Transform.translate(offset: Offset(0, 140 * v), child: child),
    child: DecoratedBox(
        decoration: BoxDecoration(
            color: const Color(0xF2021A48),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF3299F5), width: 2),
            boxShadow: const [BoxShadow(color: Color(0x993299F5), blurRadius: 22)]),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(child: _ar(text, 32)),
          if (saved) ...const [
            SizedBox(width: 16),
            Icon(Icons.check_circle, color: Color(0xFF4DFF9A), size: 52, shadows: [
              Shadow(color: Color(0xFF4DFF9A), blurRadius: 24),
            ]),
          ],
        ])));

// grows for a moment when touched, then acts
class _Press extends StatefulWidget {
  const _Press({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;
  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _held = false;

  Future<void> _go() async {
    setState(() => _held = true);
    await Future<void>.delayed(const Duration(milliseconds: 130));
    if (!mounted) return;
    setState(() => _held = false);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _held = true),
      onTapCancel: () => setState(() => _held = false),
      onTap: _go,
      child: AnimatedScale(scale: _held ? 1.14 : 1, duration: const Duration(milliseconds: 100), child: widget.child));
}

// the icon shakes, rests, then shakes again
class _NoResults extends StatefulWidget {
  const _NoResults(this.text);
  final String text;
  @override
  State<_NoResults> createState() => _NoResultsState();
}

class _NoResultsState extends State<_NoResults> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        AnimatedBuilder(
            animation: _c,
            child: const Icon(Icons.search_off, color: Color(0xFF5AB0FF), size: 150),
            builder: (_, icon) {
              final k = (_c.value / .45).clamp(0.0, 1.0);
              return Transform.translate(offset: Offset(28 * sin(k * 6 * pi) * (1 - k), 0), child: icon);
            }),
        SizedBox(height: 80, child: _ar(widget.text, 54)),
      ]);
}

// wire globe whose lines turn slowly
class _Globe extends CustomPainter {
  _Globe(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    const r = 430.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0x553FB0FF);
    canvas.drawCircle(c, r, paint);
    // moving by exactly one gap per loop hides the restart
    for (var i = 0; i < 8; i++) {
      final a = (i + t.value) * pi / 8;
      canvas.drawOval(Rect.fromCenter(center: c, width: 2 * r * cos(a).abs(), height: 2 * r), paint);
    }
    for (var i = -2; i <= 2; i++) {
      final lat = i * pi / 6;
      canvas.drawOval(
          Rect.fromCenter(center: c.translate(0, r * sin(lat)), width: 2 * r * cos(lat), height: r * .16 * cos(lat)),
          paint);
    }
  }

  @override
  bool shouldRepaint(_Globe old) => false;
}

// a purple to blue light that travels around the panel's edge
class _Light extends CustomPainter {
  _Light(this.t, this.points) : super(repaint: t);
  final Animation<double> t;
  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size s) {
    final PathMetric line = (Path()..addPolygon(points, true)).computeMetrics().first;
    const pieces = 16, length = 22.0;
    for (var i = 0; i < pieces; i++) {
      final k = i / (pieces - 1);
      final start = (t.value * line.length + i * length) % line.length;
      final part = line.extractPath(start, min(start + length, line.length));
      final color = Color.lerp(const Color(0xFF5AB0FF), const Color(0xFF3299F5), k)!;
      final strength = sin(pi * (i + 1) / (pieces + 1));
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
          part,
          paint
            ..strokeWidth = 18
            ..color = color.withValues(alpha: .3 * strength));
      canvas.drawPath(
          part,
          paint
            ..strokeWidth = 5
            ..color = Color.lerp(color, Colors.white, .6)!.withValues(alpha: strength));
    }
  }

  @override
  bool shouldRepaint(_Light old) => old.points != points;
}
