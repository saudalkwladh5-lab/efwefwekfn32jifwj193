import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'profile.dart';
import 'progress.dart';

const _cyan = Color(0xFF27D9FF), _purple = Color(0xFF9B4DFF), _gold = Color(0xFFFFB62E);

TextStyle _s(double size, [Color color = Colors.white]) => TextStyle(
    fontSize: size, color: color, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, decoration: TextDecoration.none);

// every page is drawn on 1672x941 and scaled to the phone
Widget _page(Widget child) => Scaffold(
    backgroundColor: const Color(0xFF070E26),
    resizeToAvoidBottomInset: false,
    body: Stack(children: [
      Positioned.fill(child: Image.asset('assets/lobby_neon.jpg', fit: BoxFit.cover)),
      SafeArea(child: Center(child: FittedBox(child: SizedBox(width: 1672, height: 941, child: child)))),
    ]));

const _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
// the private code that opens the practice room with bots
const _botCode = 'UE69V9VT';

String _newCode() {
  final r = Random.secure();
  return List.generate(8, (_) => _codeChars[r.nextInt(_codeChars.length)]).join();
}

class _Upper extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final t = now.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

// a panel that grows over the current screen and moves clear of the keyboard
void _overlay(BuildContext context, Widget Function(BuildContext) panel, {bool mustStay = false}) =>
    showGeneralDialog<void>(
        context: context,
        barrierDismissible: !mustStay,
        barrierLabel: 'close',
        barrierColor: const Color(0x99030818),
        transitionDuration: const Duration(milliseconds: 320),
        transitionBuilder: (_, a, __, child) => FadeTransition(
            opacity: a,
            child: ScaleTransition(
                scale: Tween(begin: .85, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
                child: child)),
        pageBuilder: (d, _, __) {
          final screen = MediaQuery.sizeOf(d);
          final k = min(screen.width / 1672, screen.height / 941);
          return PopScope(
              canPop: !mustStay,
              child: Padding(
                  padding: MediaQuery.viewInsetsOf(d),
                  child: SafeArea(
                      child: Center(
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                  width: 920 * k,
                                  height: 650 * k,
                                  child: FittedBox(
                                      child: SizedBox(
                                          width: 920,
                                          height: 650,
                                          child: Center(
                                              child: Material(type: MaterialType.transparency, child: panel(d))))))))))); 
        });

// a box with two cut corners
class _Cut extends CustomClipper<Path> {
  const _Cut([this.c = 26]);
  final double c;
  @override
  Path getClip(Size s) => Path()
    ..moveTo(c, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height - c)
    ..lineTo(s.width - c, s.height)
    ..lineTo(0, s.height)
    ..lineTo(0, c)
    ..close();
  @override
  bool shouldReclip(_Cut old) => old.c != c;
}

Widget _frame(Widget child, {Color edge = _cyan, Color fill = const Color(0xCC0B1740), double cut = 26}) => ClipPath(
    clipper: _Cut(cut),
    child: ColoredBox(
        color: edge,
        child: Padding(
            padding: const EdgeInsets.all(3),
            child: ClipPath(clipper: _Cut(cut), child: ColoredBox(color: fill, child: child)))));

Widget _button(Widget child, VoidCallback tap, {double w = 90, double h = 80}) => GestureDetector(
    onTap: tap,
    child: SizedBox(width: w, height: h, child: _frame(Center(child: child), cut: 16)));

// rings that spread from a pin while searching
class _Radar extends StatefulWidget {
  const _Radar();
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: 220,
      height: 220,
      child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Stack(alignment: Alignment.center, children: [
                for (var i = 0; i < 3; i++)
                  Container(
                      width: 60 + 160 * ((_c.value + i / 3) % 1),
                      height: 60 + 160 * ((_c.value + i / 3) % 1),
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(width: 3, color: _cyan.withValues(alpha: 1 - (_c.value + i / 3) % 1)))),
                const Icon(Icons.location_on_outlined, size: 76, color: Color(0xFF7CFFE6)),
              ])));
}

void openJoin(BuildContext context) => _overlay(context, (_) => const _Join());

class _Join extends StatefulWidget {
  const _Join();
  @override
  State<_Join> createState() => _JoinState();
}

class _JoinState extends State<_Join> {
  String _code = '';

  void _type(String v) {
    if (v != _botCode) {
      setState(() => _code = v);
      return;
    }
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(MaterialPageRoute<void>(builder: (_) => const _Lobby('FREE FOR ALL', 6, 6, _botCode, bots: 4)));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: 860,
      height: 620,
      child: _frame(
          fill: const Color(0xF2131A4A),
          edge: _purple,
          cut: 40,
          Column(children: [
            Container(
                height: 120,
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2457E6), _purple])),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(children: [
                  const SizedBox(width: 90),
                  Expanded(child: Center(child: Text('JOIN ROOM', style: _s(58)))),
                  _button(const Icon(Icons.close, color: Colors.white, size: 50), () => Navigator.pop(context)),
                ])),
            const SizedBox(height: 40),
            SizedBox(
                width: 720,
                height: 116,
                child: _frame(
                    fill: const Color(0xFF081233),
                    Center(
                        child: TextField(
                            textAlign: TextAlign.center,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            enableSuggestions: false,
                            maxLength: 8,
                            inputFormatters: [_Upper()],
                            style: _s(54),
                            onChanged: _type,
                            decoration: InputDecoration(
                                border: InputBorder.none,
                                counterText: '',
                                hintText: 'ROOM CODE',
                                hintStyle: _s(48, const Color(0xFF8EA4D8))))))),
            const SizedBox(height: 30),
            const _Radar(),
            const SizedBox(height: 12),
            Text(_code.length == 8 ? '\u{627}\u{644}\u{631}\u{628}\u{637} \u{628}\u{64A}\u{646} \u{627}\u{644}\u{647}\u{648}\u{627}\u{62A}\u{641} \u{642}\u{631}\u{64A}\u{628}\u{627}\u{64B}' : 'LOOKING FOR NEARBY PHONES\u{2026}',
                style: _s(30, const Color(0xFFD5E2FF))),
            const Spacer(),
            Container(height: 8, color: const Color(0xFF2DFFB0)),
          ])));
}

// title is the dialog title, size is the chosen button text such as "3 ..." or "2 .. 2"
void openLobby(BuildContext context, String title, String size) {
  final numbers = [for (final m in RegExp(r'\d+').allMatches(size)) int.parse(m[0]!)];
  final count = numbers.fold(0, (a, b) => a + b);
  final teams = title == 'TEAMS';
  Navigator.pop(context);
  Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => _Lobby(
              teams ? 'TEAMS' : 'FREE FOR ALL', count, teams ? numbers.first : count,
              _newCode())));
}

// one color per player, as in the reference picture
const _colors = [
  Color(0xFFA94DFF),
  Color(0xFF1E9BFF),
  Color(0xFFFF2FB3),
  Color(0xFF35E84A),
  Color(0xFFFF9A1F),
  Color(0xFF2FE6FF),
];

// neon card: glow, dark body, glossy stripes, colored top and a reflection on the floor
class _Neon extends CustomPainter {
  _Neon(this.color, {required this.header, required this.mirror});
  final Color color;
  final bool header, mirror;

  Path _shape(Size s) {
    final c = s.width * .09;
    return Path()
      ..moveTo(c, 0)
      ..lineTo(s.width - c, 0)
      ..lineTo(s.width, c)
      ..lineTo(s.width, s.height - c)
      ..lineTo(s.width - c, s.height)
      ..lineTo(c, s.height)
      ..lineTo(0, s.height - c)
      ..lineTo(0, c)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final shape = _shape(s), w = s.width, h = s.height;
    if (mirror) {
      final floor = Rect.fromLTWH(w * .04, h + 8, w * .92, 150);
      canvas.drawRect(
          floor,
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withValues(alpha: .55), color.withValues(alpha: 0)]).createShader(floor));
    }
    for (final (width, alpha) in const [(30.0, .08), (20.0, .14), (12.0, .28)]) {
      canvas.drawPath(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = color.withValues(alpha: alpha));
    }
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(color, const Color(0xFF06061E), .72)!,
                const Color(0xF2090620),
                Color.lerp(color, const Color(0xFF06061E), .55)!,
              ]).createShader(Offset.zero & s));
    Path slant(double x, double top, double bottom, double width) => Path()
      ..moveTo(x, bottom)
      ..lineTo(x + (bottom - top) * .8, top)
      ..lineTo(x + (bottom - top) * .8 + width, top)
      ..lineTo(x + width, bottom)
      ..close();
    canvas.drawPath(slant(w * .38, h * .66, h, w * .14), Paint()..color = color.withValues(alpha: .45));
    canvas.drawPath(slant(w * .62, h * .7, h, w * .05), Paint()..color = color.withValues(alpha: .8));
    canvas.drawPath(slant(w * .05, 0, h * .5, w * .1), Paint()..color = Colors.white.withValues(alpha: .07));
    if (header) {
      final top = Rect.fromLTWH(0, 0, w, h * .31);
      canvas.drawRect(
          top,
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, Color.lerp(color, const Color(0xFF12063A), .55)!]).createShader(top));
      canvas.drawPath(slant(w * .06, 0, h * .31, w * .16), Paint()..color = Colors.white.withValues(alpha: .2));
      canvas.drawPath(slant(w * .7, 0, h * .31, w * .06), Paint()..color = Colors.white.withValues(alpha: .28));
    }
    canvas.restore();
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = color);
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.white.withValues(alpha: .85));
  }

  @override
  bool shouldRepaint(_Neon old) => old.color != color || old.header != header || old.mirror != mirror;
}

class _Lobby extends StatelessWidget {
  const _Lobby(this.mode, this.count, this.firstTeam, this.code, {this.bots = 0});
  final String mode, code;
  final int count, firstTeam, bots;

  static const _bots = [('VIPER', 1), ('GHOST', 2), ('NOVA', 3), ('REAPER', 4)];

  Widget _player(int number, String name, int gun, Color color, double w, double h, bool mirror) => SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
          painter: _Neon(color, header: true, mirror: mirror),
          child: Column(children: [
            SizedBox(height: h * .31, child: Center(child: FittedBox(child: Text('$number', style: _s(h * .2))))),
            Container(
                height: h * .13,
                width: w,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                color: const Color(0xD9080522),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: _s(h * .075)))),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                    child: Image.asset('assets/weapons/w${gun + 1}.png', fit: BoxFit.contain))),
            SizedBox(height: h * .1),
          ])));

  Widget _waiting(Color color, double w, double h, bool mirror) => SizedBox(
      width: w,
      height: h,
      child: CustomPaint(
          painter: _Neon(color, header: false, mirror: mirror),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Stack(alignment: Alignment.center, children: [
              Icon(Icons.hexagon_outlined, color: color, size: w * .46),
              Icon(Icons.hourglass_top, color: Colors.white, size: w * .18),
            ]),
            const SizedBox(height: 10),
            Text('WAITING', style: _s(w * .1)),
          ])));

  Widget _card(int i, double w, double h, bool mirror) {
    final color = mode == 'TEAMS' ? _colors[i < firstTeam ? 1 : 2] : _colors[i % _colors.length];
    if (i == 0) {
      return ListenableBuilder(
          listenable: profile,
          builder: (_, __) => _player(1, profile.name, profile.weapon, color, w, h, mirror));
    }
    if (i <= bots) {
      final (name, gun) = _bots[i - 1];
      return _player(i + 1, name, gun, color, w, h, mirror);
    }
    return _waiting(color, w, h, mirror);
  }

  // each card arrives a little after the one before it
  Widget _slide(int i, Widget child) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + 180 * i),
      curve: Interval(180 * i / (450 + 180 * i), 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 140 * (1 - v)), child: c)),
      child: child);

  @override
  Widget build(BuildContext context) {
    final rows = count <= 6 ? 1 : 2;
    final columns = rows == 1 ? count : (count / 2).ceil();
    final w = rows == 1 ? min(310.0, (1600 - 26.0 * (columns - 1)) / columns) : 232.0;
    final h = rows == 1 ? min(520.0, w * 1.75) : 340.0;
    return _page(Stack(children: [
      Positioned(
          left: 44,
          top: 40,
          child: Row(children: [
            _button(const Icon(Icons.chevron_left, color: Colors.white, size: 60), () => Navigator.pop(context),
                w: 92, h: 84),
            const SizedBox(width: 26),
            SizedBox(
                width: 340,
                height: 84,
                child: _frame(
                    edge: _colors[0],
                    cut: 22,
                    Center(child: Text(code, style: _s(40))))),
          ])),
      Positioned(
          right: 56,
          top: 62,
          child: Row(children: [
            const Icon(Icons.circle, color: Color(0xFFD27BFF), size: 26),
            const SizedBox(width: 16),
            Text('$mode  \u{2022}  ${bots + 1}/$count', style: _s(36)),
          ])),
      Positioned.fill(
          top: rows == 1 ? 90 : 150,
          child: Center(
              child: SizedBox(
                  width: columns * w + 26 * (columns - 1),
                  child: Wrap(alignment: WrapAlignment.center, spacing: 26, runSpacing: 30, children: [
                    for (var i = 0; i < count; i++) _slide(i, _card(i, w, h, rows == 1)),
                  ])))),
    ]));
  }
}

void askName(BuildContext context) => _overlay(context, (_) => const _NameBox(), mustStay: true);

class _NameBox extends StatefulWidget {
  const _NameBox();
  @override
  State<_NameBox> createState() => _NameBoxState();
}

class _NameBoxState extends State<_NameBox> {
  String _name = '';
  bool _held = false;

  void _save() {
    if (_name.trim().isEmpty) return;
    profile.setName(_name.trim());
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _name.trim().isNotEmpty;
    return Container(
        width: 880,
        height: 500,
        decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x992E7BFF), blurRadius: 60)]),
        child: _frame(
            edge: const Color(0xFF3FA2FF),
            fill: const Color(0xF70B1A55),
            cut: 44,
            Column(children: [
              Container(
                  height: 120,
                  margin: const EdgeInsets.symmetric(horizontal: 30),
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Color(0xFF1B3FB0), Color(0xFF5B2BD6)]),
                      border: Border(bottom: BorderSide(color: _cyan, width: 3))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.person_add_alt_1, color: Colors.white, size: 84),
                    const SizedBox(width: 40),
                    Text('ADD USERNAME', style: _s(58, const Color(0xFFBFEAFF))),
                  ])),
              const SizedBox(height: 22),
              Text('Enter your username:', style: _s(38)),
              const SizedBox(height: 18),
              SizedBox(
                  width: 750,
                  height: 96,
                  child: _frame(
                      edge: const Color(0xFF3FA2FF),
                      fill: const Color(0xFF081448),
                      cut: 14,
                      Row(children: [
                        const SizedBox(width: 30),
                        const Icon(Icons.person, color: Colors.white, size: 56),
                        const SizedBox(width: 24),
                        Expanded(
                            child: TextField(
                                maxLength: 12,
                                autocorrect: false,
                                style: _s(40),
                                onChanged: (v) => setState(() => _name = v),
                                onSubmitted: (_) => _save(),
                                decoration: InputDecoration(
                                    border: InputBorder.none,
                                    counterText: '',
                                    hintText: 'Username\u{2026}',
                                    hintStyle: _s(40, const Color(0xFF8EA4D8))))),
                      ]))),
              const SizedBox(height: 28),
              Listener(
                  onPointerDown: (_) => setState(() => _held = true),
                  onPointerUp: (_) => setState(() => _held = false),
                  onPointerCancel: (_) => setState(() => _held = false),
                  child: GestureDetector(
                      onTap: _save,
                      child: AnimatedScale(
                          scale: _held ? 1.09 : 1,
                          duration: const Duration(milliseconds: 130),
                          curve: Curves.easeOut,
                          child: AnimatedOpacity(
                              opacity: ready ? 1 : .55,
                              duration: const Duration(milliseconds: 200),
                              child: Container(
                                  width: 480,
                                  height: 92,
                                  decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: _cyan, width: 3),
                                      gradient: const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [Color(0xFF2E8BFF), Color(0xFF0B3FD6)]),
                                      boxShadow: const [BoxShadow(color: Color(0xCC1E9BFF), blurRadius: 24)]),
                                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    const Icon(Icons.check_rounded, color: Colors.white, size: 66),
                                    const SizedBox(width: 24),
                                    Text('ADD', style: _s(48)),
                                  ])))))),
            ])));
  }
}

// tapping the free-for-all card shows its two choices one after the other
class FfaMenu extends StatefulWidget {
  const FfaMenu({super.key, required this.join, required this.create});
  final VoidCallback join, create;
  @override
  State<FfaMenu> createState() => _FfaMenuState();
}

class _FfaMenuState extends State<FfaMenu> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  bool _open = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _c.forward() : _c.reverse();
  }

  Widget _choice(double left, double from, IconData icon, String text, List<Color> colors, VoidCallback tap) {
    final a = CurvedAnimation(parent: _c, curve: Interval(from, from + .6, curve: Curves.easeOutCubic));
    return Positioned(
        left: left,
        top: 383,
        width: 234,
        height: 66,
        child: FadeTransition(
            opacity: a,
            child: SlideTransition(
                position: Tween(begin: const Offset(0, .7), end: Offset.zero).animate(a),
                child: GestureDetector(
                    onTap: tap,
                    child: Container(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            gradient: LinearGradient(colors: colors),
                            border: Border.all(color: _cyan, width: 3),
                            boxShadow: [BoxShadow(color: colors.first.withValues(alpha: .8), blurRadius: 20)]),
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(icon, color: Colors.white, size: 34),
                                  const SizedBox(width: 8),
                                  Text(text, style: _s(27)),
                                ]))))))));
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _toggle)),
        IgnorePointer(
            ignoring: !_open,
            child: Stack(children: [
              _choice(36, 0, Icons.person_add_alt_1, 'JOIN ROOM', const [Color(0xFF26357A), Color(0xFF3B2A86)], widget.join),
              _choice(292, .35, Icons.add, 'CREATE ROOM', const [Color(0xFF1E9BFF), Color(0xFF1457E8)], widget.create),
            ])),
      ]);
}

class Armory extends StatelessWidget {
  const Armory({super.key});

  @override
  Widget build(BuildContext context) => _page(ListenableBuilder(
      listenable: Listenable.merge([profile, progress]),
      builder: (_, __) => Stack(children: [
            Positioned(
                left: 36,
                top: 30,
                child: _button(const Icon(Icons.chevron_left, color: Colors.white, size: 58), () => Navigator.pop(context))),
            Positioned(left: 0, right: 0, top: 42, child: Center(child: Text('ARMORY', style: _s(60)))),
            Positioned.fill(
                top: 150,
                child: Center(
                    child: Wrap(alignment: WrapAlignment.center, spacing: 24, runSpacing: 24, children: [
                  for (var i = 0; i < weaponNames.length; i++)
                    GestureDetector(
                        onTap: () => profile.pick(i),
                        child: SizedBox(
                            width: 500,
                            height: 350,
                            child: _frame(
                                edge: profile.weapon == i ? _gold : _cyan.withValues(alpha: .5),
                                Column(children: [
                                  Expanded(
                                      child: Opacity(
                                          opacity: profile.unlocked(i) ? 1 : .25,
                                          child: Image.asset('assets/weapons/w${i + 1}.png'))),
                                  Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                        Text(weaponNames[i], style: _s(34)),
                                        if (!profile.unlocked(i))
                                          Row(children: [
                                            const Icon(Icons.lock, color: Colors.white70, size: 30),
                                            Text(' LV ${i + 1}', style: _s(28, Colors.white70)),
                                          ])
                                        else if (profile.weapon == i)
                                          const Icon(Icons.check_circle, color: _gold, size: 40),
                                      ])),
                                ])))),
                ]))),
          ])));
}

// the PA coin counter at the top of the home screen
class CoinPill extends StatelessWidget {
  const CoinPill({super.key});

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
          color: const Color(0xFF0A1C42),
          borderRadius: BorderRadius.circular(33),
          border: Border.all(color: const Color(0xFF5C7BC4), width: 3)),
      child: Row(children: [
        Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Color(0xFFFFF1A8), _gold, Color(0xFFB86A00)]),
                boxShadow: [BoxShadow(color: Color(0x99FFB62E), blurRadius: 12)]),
            child: Text('PA', style: _s(23, const Color(0xFF3A1D6E)))),
        Expanded(
            child: ListenableBuilder(
                listenable: profile,
                builder: (_, __) => FittedBox(
                    fit: BoxFit.scaleDown, child: Text('${profile.coins}', style: _s(34))))),
      ]));
}
