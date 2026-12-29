import 'account.dart';
import 'match.dart';
import 'room.dart';
import 'dart:async';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'profile.dart';
import 'xp.dart';
import 'progress.dart';
import 'ranks.dart' as ranks;
import 'music.dart';
import 'settings.dart';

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
      if (v.length == 8) {
        final nav = Navigator.of(context);
        nav.pop();
        nav.push(_roomRoute(RoomScreen(v)));
      }
      return;
    }
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(_roomRoute(const _Lobby('FREE FOR ALL', 6, 6, _botCode, bots: 4)));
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
                  Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('انضم لغرفة', 'JOIN ROOM'), style: _s(58))))),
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
                                hintText: tr('رمز الغرفة', 'ROOM CODE'),
                                hintStyle: _s(48, const Color(0xFF8EA4D8))))))),
            const SizedBox(height: 30),
            const _Radar(),
            const SizedBox(height: 12),
            Text(
                _code.length == 8
                    ? tr('الربط بين الهواتف قريباً', 'Linking phones is coming soon')
                    : tr('جارٍ البحث عن هواتف قريبة\u{2026}', 'LOOKING FOR NEARBY PHONES\u{2026}'),
                style: _s(30, const Color(0xFFD5E2FF))),
            const Spacer(),
            Container(height: 8, color: const Color(0xFF2DFFB0)),
          ])));
}

// title is the dialog title, size is the chosen button text such as "3 ..." or "2 .. 2"
// CREATE ROOM: straight to the 2 or 3 players picture
void openCreate(BuildContext context) =>
    Navigator.push(context, _roomRoute(RoomScreen(_newCode(), host: true)));

void openLobby(BuildContext context, String title, String size) {
  final numbers = [for (final m in RegExp(r'\d+').allMatches(size)) int.parse(m[0]!)];
  final count = numbers.fold(0, (a, b) => a + b);
  final teams = title == 'TEAMS';
  Navigator.pop(context);
  Navigator.push(
      context,
      _roomRoute(!teams
          ? RoomScreen(_newCode(), host: true, size: min(count, 3))
          : _Lobby(teams ? 'TEAMS' : 'FREE FOR ALL', count, teams ? numbers.first : count, _newCode())));
}

// a cut picture: its body fills w x h and the glow spills around it
Widget _art(String name, double w, double h, double bodyW, double bodyH) {
  final x = 30 * w / bodyW, y = 30 * h / bodyH;
  return Stack(clipBehavior: Clip.none, children: [
    Positioned(
        left: -x,
        top: -y,
        width: w + 2 * x,
        height: h + 2 * y,
        child: Image.asset('assets/ui/$name.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
  ]);
}

// the back button grows while the finger is on it
class _Back extends StatefulWidget {
  const _Back();
  @override
  State<_Back> createState() => _BackState();
}

class _BackState extends State<_Back> {
  bool _held = false;
  void _hold(bool v) => setState(() => _held = v);

  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _hold(true),
      onTapUp: (_) => _hold(false),
      onTapCancel: () => _hold(false),
      onTap: () => Navigator.pop(context),
      child: AnimatedScale(
          scale: _held ? 1.15 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: SizedBox(width: 156, height: 84, child: _art('back', 156, 84, 556, 301))));
}

// picture order of the cards: purple, blue, pink, green, orange, cyan
const _tints = [
  Color(0xFFA94DFF),
  Color(0xFF1E9BFF),
  Color(0xFFFF2FB3),
  Color(0xFF35E84A),
  Color(0xFFFF9A1F),
  Color(0xFF2FE6FF),
];

// slow floating light dots and a glowing logo share one clock
class _Ambient extends StatefulWidget {
  const _Ambient();
  @override
  State<_Ambient> createState() => _AmbientState();
}

class _AmbientState extends State<_Ambient> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 16))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(
          child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Dust(_c))),
        Positioned(
            left: 686,
            top: 30,
            width: 300,
            height: 100,
            child: AnimatedBuilder(
                animation: _c,
                child: Image.asset('assets/logo.png', fit: BoxFit.contain),
                builder: (_, logo) => DecoratedBox(
                    decoration: BoxDecoration(boxShadow: [
                      BoxShadow(
                          color: const Color(0xFF9B4DFF).withValues(alpha: .25 + .2 * sin(_c.value * 2 * pi * 6)),
                          blurRadius: 45)
                    ]),
                    child: logo))),
      ])));
}

class _Dust extends CustomPainter {
  _Dust(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint();
    for (var i = 0; i < 36; i++) {
      final x = (i * 211.0) % s.width + 18 * sin(t.value * 2 * pi * 2 + i);
      // whole numbers of trips per loop, so no dot jumps
      final y = s.height * (1 - ((i * 0.137 + t.value * (1 + i % 3)) % 1));
      final color = i.isEven ? const Color(0xFFD27BFF) : const Color(0xFF52D9FF);
      final r = 2.0 + i % 3;
      canvas.drawCircle(Offset(x, y), r * 2.6, paint..color = color.withValues(alpha: .18));
      canvas.drawCircle(Offset(x, y), r, paint..color = color.withValues(alpha: .85));
    }
  }

  @override
  bool shouldRepaint(_Dust old) => false;
}

// a short flash in the card's color when its player arrives
Widget _flash(int delay, Color color, Widget card) => Stack(clipBehavior: Clip.none, children: [
      card,
      Positioned.fill(
          child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: delay + 700),
                  curve: Interval(delay / (delay + 700), 1),
                  builder: (_, v, __) {
                    final a = v <= 0 ? 0.0 : sin(v * pi).clamp(0.0, 1.0);
                    return DecoratedBox(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: color.withValues(alpha: .45 * a),
                            boxShadow: [BoxShadow(color: color.withValues(alpha: a), blurRadius: 50, spreadRadius: 6)]));
                  }))),
    ]);

// the room opens behind a bar of light that crosses the screen
Route<void> _roomRoute(Widget room) => PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (_, __, ___) => Quiet(child: room),
    transitionsBuilder: (context, a, _, child) {
      final width = MediaQuery.sizeOf(context).width;
      return Stack(children: [
        FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(.25, .75)), child: child),
        AnimatedBuilder(
            animation: a,
            builder: (_, __) => a.isCompleted || a.isDismissed
                ? const SizedBox.shrink()
                : Positioned(
                    top: 0,
                    bottom: 0,
                    left: -220 + (width + 440) * Curves.easeInOut.transform(a.value) - 110,
                    width: 220,
                    child: const IgnorePointer(
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [
                      Color(0x009B4DFF),
                      Color(0xCC9B4DFF),
                      Color(0xFFFFFFFF),
                      Color(0xCC27D9FF),
                      Color(0x0027D9FF),
                    ])))))),
      ]);
    });

// repeats from 0 to 1 and rebuilds only what it draws
class _Loop extends StatefulWidget {
  const _Loop(this.ms, this.builder, {this.child});
  final int ms;
  final Widget? child;
  final Widget Function(double t, Widget? child) builder;
  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(milliseconds: widget.ms))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: AnimatedBuilder(animation: _c, child: widget.child, builder: (_, c) => widget.builder(_c.value, c)));
}

// a ring of light turning on the floor under the player's own card
class _Ring extends CustomPainter {
  _Ring(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final oval = Offset.zero & s;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(
        oval,
        paint
          ..strokeWidth = 3
          ..color = color.withValues(alpha: .45));
    for (final half in const [0.0, pi]) {
      final start = t * 2 * pi + half;
      canvas.drawArc(
          oval,
          start,
          1.1,
          false,
          paint
            ..strokeWidth = 12
            ..color = color.withValues(alpha: .35));
      canvas.drawArc(
          oval,
          start,
          1.1,
          false,
          paint
            ..strokeWidth = 4
            ..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.t != t || old.color != color;
}

// the small crown of the room owner
class _Crown extends CustomPainter {
  const _Crown();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shape = Path()
      ..moveTo(w * .1, h)
      ..lineTo(0, h * .2)
      ..lineTo(w * .28, h * .55)
      ..lineTo(w * .5, 0)
      ..lineTo(w * .72, h * .55)
      ..lineTo(w, h * .2)
      ..lineTo(w * .9, h)
      ..close();
    canvas.drawPath(shape, Paint()..color = _gold);
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFFFF1A8));
  }

  @override
  bool shouldRepaint(_Crown old) => false;
}

// a soft sound when a card arrives
class _Chime extends StatefulWidget {
  const _Chime(this.delay, this.child);
  final int delay;
  final Widget child;
  @override
  State<_Chime> createState() => _ChimeState();
}

class _ChimeState extends State<_Chime> {
  Timer? _timer;
  AudioPlayer? _player;

  @override
  void initState() {
    super.initState();
    _timer = Timer(Duration(milliseconds: widget.delay), () {
      final player = _player = AudioPlayer();
      player.play(AssetSource('sfx/arrive.wav'), volume: .35).catchError((Object _) {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

// big glowing 3, 2, 1 before the match
void _countdown(BuildContext context) => showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    pageBuilder: (_, __, ___) => const _Count());

class _Count extends StatefulWidget {
  const _Count();
  @override
  State<_Count> createState() => _CountState();
}

class _CountState extends State<_Count> with SingleTickerProviderStateMixin {
  static const _steps = ['3', '2', '1', 'GO!'];
  static const _glows = [Color(0xFFFF2FB3), Color(0xFF9B4DFF), Color(0xFF27D9FF), Color(0xFF35E84A)];
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4800));
  final _player = AudioPlayer();
  int _step = -1;

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
    _c.forward().then((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  // one sound with every new number
  void _tick() {
    final now = min(3, (_c.value * 4.8).floor());
    if (now == _step) return;
    _step = now;
    HapticFeedback.mediumImpact();
    _player
        .stop()
        .then((_) => _player.play(AssetSource('sfx/arrive.wav'), volume: .6))
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _c.dispose();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final time = _c.value * 4.8;
        final i = min(3, time.floor());
        final v = (time - i).clamp(0.0, 1.0);
        final glow = _glows[i];
        // after GO! the dark opens like a gate of light
        final gate = Curves.easeInCubic.transform(((time - 4) / .8).clamp(0.0, 1.0));
        return Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _Gate(gate))),
          if (time < 4)
            Center(
                child: Opacity(
                    opacity: v < .75 ? 1 : (1 - v) * 4,
                    child: Transform.scale(
                        scale: 1.7 - .7 * Curves.easeOutBack.transform((v * 2.5).clamp(0.0, 1.0)),
                        child: Text(_steps[i],
                            style: _s(MediaQuery.sizeOf(context).height * .45).copyWith(shadows: [
                              Shadow(color: glow, blurRadius: 30),
                              Shadow(color: glow, blurRadius: 80),
                            ]))))),
        ]);
      });
}

class _Gate extends CustomPainter {
  _Gate(this.open);
  final double open;

  @override
  void paint(Canvas canvas, Size s) {
    final center = s.center(Offset.zero);
    final radius = open * sqrt(s.width * s.width + s.height * s.height) / 2;
    canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & s)
          ..addOval(Rect.fromCircle(center: center, radius: radius)),
        Paint()..color = const Color(0xCC030818));
    if (open <= 0) return;
    for (final (width, color) in const [
      (60.0, Color(0x339B4DFF)),
      (30.0, Color(0x669B4DFF)),
      (14.0, Color(0xCC27D9FF)),
      (4.0, Colors.white),
    ]) {
      canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = color);
    }
  }

  @override
  bool shouldRepaint(_Gate old) => old.open != open;
}

class _Lobby extends StatelessWidget {
  const _Lobby(this.mode, this.count, this.firstTeam, this.code, {this.bots = 0});
  final String mode, code;
  final int count, firstTeam, bots;

  static const _bots = [('VIPER', 1), ('GHOST', 2), ('NOVA', 3), ('REAPER', 4)];

  // the card picture itself, with number, name and weapon placed on it
  Widget _player(int number, String name, int gun, int skin, double w, double h, {required int rank, bool host = false}) => SizedBox(
      width: w,
      height: h,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: _art('card${skin + 1}', w, h, 322, 504)),
        Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: h * .28,
            child: Center(child: Text('$number', style: _s(h * .17)))),
        // avatar in a frame of the rank's color
        Positioned(
            left: w * .05,
            top: h * .17,
            width: h * .1,
            height: h * .1,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xE60A0A2A),
                    border: Border.all(color: ranks.colors[rank], width: 4),
                    boxShadow: [BoxShadow(color: ranks.colors[rank], blurRadius: 10)]),
                child: Icon(Icons.person, color: Colors.white, size: h * .065))),
        Positioned(right: w * .04, top: h * .012, child: ranks.badge(rank, h * .09)),
        Positioned(
            left: 12,
            right: 12,
            top: h * .285,
            height: h * .115,
            child: Center(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (host) ...[
                        CustomPaint(size: Size(h * .08, h * .058), painter: const _Crown()),
                        const SizedBox(width: 8),
                      ],
                      Text(name, style: _s(h * .072, host ? _gold : Colors.white)),
                    ])))),
        Positioned(
            left: 16,
            right: 16,
            top: h * .44,
            bottom: h * .12,
            child: _Loop(
                2600,
                (t, gunImage) =>
                    Transform.translate(offset: Offset(0, h * .025 * sin(t * 2 * pi + number)), child: gunImage),
                child: Image.asset('assets/weapons/w${gun % 2 + 1}.png', fit: BoxFit.contain))),
      ]));

  Widget _waiting(int skin, double w, double h) => SizedBox(
      width: w,
      height: h,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: _art('card${skin + 1}', w, h, 322, 504)),
        Positioned(
            left: 0,
            right: 0,
            top: h * .44,
            bottom: h * .08,
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(children: [
                  Icon(Icons.hourglass_top, color: Colors.white, size: w * .3),
                  const SizedBox(height: 10),
                  _Loop(
                      1600,
                      (t, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(tr('بانتظار', 'WAITING'), style: _s(w * .11)),
                            for (var d = 1; d <= 3; d++)
                              Opacity(opacity: (t * 4).floor() >= d ? 1 : 0, child: Text('.', style: _s(w * .11))),
                          ])),
                ]))),
      ]));

  int _skin(int i) => mode == 'TEAMS' ? (i < firstTeam ? 1 : 2) : i % 6;

  Widget _card(int i, double w, double h) {
    final skin = _skin(i);
    if (i == 0) {
      return Stack(clipBehavior: Clip.none, children: [
        Positioned(
            left: -16,
            right: -16,
            bottom: -40,
            height: 58,
            child: _Loop(3000, (t, _) => CustomPaint(painter: _Ring(t, _tints[skin])))),
        ListenableBuilder(
            listenable: Listenable.merge([profile, progress]),
            builder: (_, __) =>
                _player(1, profile.name, profile.weapon, skin, w, h, rank: progress.rank, host: true)),
      ]);
    }
    if (i <= bots) {
      final (name, gun) = _bots[i - 1];
      return _player(i + 1, name, gun, skin, w, h, rank: gun);
    }
    return _waiting(skin, w, h);
  }

  // each card arrives a little after the one before it
  Widget _slide(int i, Widget child) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + 180 * i),
      curve: Interval(180 * i / (450 + 180 * i), 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 140 * (1 - v)), child: c)),
      child: child);

  // a team card: the picture without crown, then the player or "waiting"
  Widget _teamCard(int i, double w, double h) {
    final blue = i < firstTeam;
    return SizedBox(
        width: w,
        height: h,
        child: Stack(children: [
          Positioned.fill(
              child: Image.asset('assets/ui/team_${blue ? 'blue' : 'purple'}.png',
                  fit: BoxFit.fill, filterQuality: FilterQuality.medium)),
          Positioned(
              left: w * .13,
              right: w * .13,
              top: h * .12,
              bottom: h * .18,
              child: i == 0
                  ? ListenableBuilder(
                      listenable: Listenable.merge([profile, progress]),
                      builder: (_, __) => Column(children: [
                            SizedBox(height: h * .15, child: FittedBox(child: ranks.badge(progress.rank, 40))),
                            SizedBox(
                                height: h * .13,
                                child: FittedBox(child: Text(profile.name, style: _s(30, _gold)))),
                            Expanded(child: Image.asset('assets/weapons/w${profile.weapon + 1}.png')),
                          ]))
                  : Center(
                      child: FittedBox(
                          child: _Loop(
                              1600,
                              (t, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text(tr('بانتظار', 'WAITING'), style: _s(34)),
                                    for (var d = 1; d <= 2; d++)
                                      Opacity(opacity: (t * 3).floor() >= d ? 1 : 0, child: Text('.', style: _s(34))),
                                  ]))))),
        ]));
  }

  Widget _team(int from, int size) {
    final columns = size <= 3 ? size : (size == 4 ? 2 : 3);
    final rows = (size / columns).ceil();
    final w = min(300.0, min((730 - 16.0 * (columns - 1)) / columns, (640 - 16.0 * (rows - 1)) / rows * 400 / 495));
    return Center(
        child: SizedBox(
            width: columns * w + 16 * (columns - 1) + 1,
            child: Wrap(alignment: WrapAlignment.center, spacing: 16, runSpacing: 16, children: [
              for (var i = from; i < from + size; i++) _Chime(120 * i + 250, _slide(i, _teamCard(i, w, w * 495 / 400))),
            ])));
  }

  List<Widget> _versus() => [
        Positioned(left: 30, top: 150, width: 750, height: 660, child: _team(0, firstTeam)),
        Positioned(
            left: 786,
            top: 420,
            width: 100,
            height: 110,
            child: FittedBox(
                child: Text('VS',
                    style: _s(70).copyWith(shadows: const [
                      Shadow(color: _cyan, blurRadius: 24),
                      Shadow(color: _purple, blurRadius: 40),
                    ])))),
        Positioned(left: 892, top: 150, width: 750, height: 660, child: _team(firstTeam, count - firstTeam)),
      ];

  @override
  Widget build(BuildContext context) {
    final rows = count <= 6 || mode == 'TEAMS' ? 1 : 2;
    final columns = rows == 1 ? count : (count / 2).ceil();
    final w = rows == 1 ? min(300.0, (1600 - 24.0 * (columns - 1)) / columns) : 200.0;
    final h = rows == 1 ? w * 504 / 322 : 200.0 * 504 / 322;
    return _page(Stack(children: [
      const Positioned.fill(child: _Ambient()),
      // temporary: try the match alone, remove before publishing
      Positioned(
          left: 1010,
          bottom: rows == 1 ? 26 : 4,
          width: 300,
          height: rows == 1 ? 88 : 60,
          child: GestureDetector(
              onTap: () => Navigator.push(
                  context, MaterialPageRoute<void>(builder: (_) => const TestMatch())),
              child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      color: const Color(0xEE0B6B45),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFF2DFFB0), width: 3)),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(tr('دخول تجريبي', 'TEST ALONE'), style: _s(rows == 1 ? 40 : 30)))))),
      Positioned(
          left: 686,
          bottom: rows == 1 ? 26 : 4,
          width: 300,
          height: rows == 1 ? 88 : 60,
          child: GestureDetector(
              onTap: () => _countdown(context),
              child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _cyan, width: 3),
                      gradient: const LinearGradient(colors: [Color(0xFF9B4DFF), Color(0xFF1E5BFF)]),
                      boxShadow: const [BoxShadow(color: Color(0xAA9B4DFF), blurRadius: 30)]),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(tr('ابدأ', 'START'), style: _s(rows == 1 ? 46 : 34)))))),
      Positioned(
          left: 44,
          top: 40,
          child: Row(children: [
            const _Back(),
            const SizedBox(width: 30),
            SizedBox(
                width: 360,
                height: 84,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(child: _art('code', 360, 84, 1268, 296)),
                  Center(child: Text(code, style: _s(40))),
                ])),
          ])),
      Positioned(
          right: 56,
          top: 62,
          child: Row(children: [
            const Icon(Icons.circle, color: Color(0xFFD27BFF), size: 26),
            const SizedBox(width: 16),
            Text(
                '${mode == 'TEAMS' ? tr('الفرق', 'TEAMS') : tr('الكل ضد الكل', 'FREE FOR ALL')}  \u{2022}  ${bots + 1}/$count',
                style: _s(36)),
          ])),
      if (mode == 'TEAMS') ..._versus() else Positioned.fill(
          top: rows == 1 ? 90 : 150,
          child: Center(
              child: SizedBox(
                  width: columns * w + 24 * (columns - 1),
                  child: Wrap(alignment: WrapAlignment.center, spacing: 24, runSpacing: 30, children: [
                    for (var i = 0; i < count; i++)
                      _Chime(
                          180 * i + 250,
                          _slide(i,
                              i <= bots ? _flash(450 + 180 * i, _tints[_skin(i)], _card(i, w, h)) : _card(i, w, h))),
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
                    Flexible(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(tr('أضف اسمك', 'ADD USERNAME'), style: _s(58, const Color(0xFFBFEAFF))))),
                  ])),
              const SizedBox(height: 22),
              Text(tr('اكتب اسم المستخدم:', 'Enter your username:'), style: _s(38)),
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
                                    hintText: tr('اسم المستخدم\u{2026}', 'Username\u{2026}'),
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
                                    Text(tr('إضافة', 'ADD'), style: _s(48)),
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
              _choice(36, 0, Icons.person_add_alt_1, tr('انضم لغرفة', 'JOIN ROOM'), const [Color(0xFF26357A), Color(0xFF3B2A86)], widget.join),
              _choice(292, .35, Icons.add, tr('إنشاء غرفة', 'CREATE ROOM'), const [Color(0xFF1E9BFF), Color(0xFF1457E8)], widget.create),
            ])),
      ]);
}

class Armory extends StatelessWidget {
  const Armory({super.key});

  @override
  Widget build(BuildContext context) => _page(ListenableBuilder(
      listenable: Listenable.merge([profile, progress, settings, xp]),
      builder: (_, __) => Stack(children: [
            const Positioned(left: 44, top: 36, child: _Back()),
            Positioned(left: 0, right: 0, top: 42, child: Center(child: Text(tr('الأسلحة', 'ARMORY'), style: _s(60)))),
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
                                      child: Stack(alignment: Alignment.center, children: [
                                    Opacity(
                                        opacity: i == 1 && !xp.scarUnlocked ? .3 : 1,
                                        child: Image.asset(i == 0
                                            ? 'assets/weapons/armory1.png'
                                            : 'assets/weapons/w2.png')),
                                    if (i == 1 && !xp.scarUnlocked)
                                      const Icon(Icons.lock, color: Colors.white, size: 90),
                                  ])),
                                  Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                        Text(weaponNames[i], style: _s(34)),
                                        Text(
                                            i == 1 && !xp.scarUnlocked
                                                ? '${xp.total} / $scarXp XP'
                                                : 'UNLOCKED',
                                            textDirection: TextDirection.ltr,
                                            style: _s(26, i == 1 && !xp.scarUnlocked ? _gold : _cyan)),
                                        if (profile.weapon == i)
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
                listenable: Listenable.merge([profile, serverCoins]),
                builder: (_, __) => FittedBox(
                    fit: BoxFit.scaleDown, child: Text('${serverCoins.value ?? profile.coins}', style: _s(34))))),
      ]));
}

// the small TEAMS window: it covers only the middle of the screen
void openTeams(BuildContext context) => _overlay(context, (_) => const _Teams());

class _Teams extends StatefulWidget {
  const _Teams();
  @override
  State<_Teams> createState() => _TeamsState();
}

class _TeamsState extends State<_Teams> {
  bool _boss = false;

  Widget _tab(String text, bool boss) => Expanded(
      child: GestureDetector(
          onTap: () => setState(() => _boss = boss),
          child: Container(
              height: 54,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: _boss == boss ? const Color(0x8827D9FF) : const Color(0x2227D9FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _cyan, width: 2)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: _s(28))))));

  Widget _option(int n) {
    final other = _boss ? 1 : n;
    return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => openLobby(context, 'TEAMS', '$n-$other'),
            child: SizedBox(
                height: 74,
                child: _frame(
                    cut: 18,
                    Row(children: [
                      const SizedBox(width: 30),
                      const Icon(Icons.groups, color: Colors.white, size: 52),
                      const SizedBox(width: 22),
                      Container(width: 4, height: 44, color: _cyan),
                      Expanded(child: Center(child: Text(tr('$n ضد $other', '$n vs $other'), style: _s(44)))),
                      const Icon(Icons.chevron_right, color: Colors.white, size: 56),
                      const SizedBox(width: 18),
                    ])))));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      width: 780,
      height: 630,
      child: _frame(
          fill: const Color(0xF2061338),
          cut: 36,
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Column(children: [
                SizedBox(
                    height: 100,
                    child: Row(children: [
                      const SizedBox(width: 70),
                      Expanded(child: Center(child: Text(tr('الفرق', 'TEAMS'), style: _s(54)))),
                      _button(const Icon(Icons.close, color: Colors.white, size: 44), () => Navigator.pop(context),
                          w: 70, h: 62),
                    ])),
                Row(children: [
                  _tab(tr('فريق ضد فريق', 'TEAM BATTLE'), false),
                  _tab(tr('الجميع ضد البطل', 'ALL VS BOSS'), true),
                ]),
                for (var n = 2; n <= 6; n++) _option(n),
              ]))));
}
