import 'online.dart';
import 'dart:math' show sin, cos, pi;
import 'package:material_ui/material_ui.dart';
import 'progress.dart';
import 'menu_live.dart';
import 'lobby.dart';
import 'settings.dart';

const _gold = Color(0xFFFFB62E), _teal = Color(0xFF27D9C3), _blue = Color(0xFF1E9BFF);

TextStyle _t(double s, [Color c = Colors.white]) => TextStyle(
    fontSize: s, color: c, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, decoration: TextDecoration.none);

void _go(BuildContext c, Widget page) => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => page));

void _say(BuildContext c, String title, Widget body) => showDialog<void>(
    context: c,
    builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF0E2046),
        title: Text(title, style: _t(22)),
        content: SingleChildScrollView(child: DefaultTextStyle(style: _t(16), child: body)),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('إغلاق'))]));

void _soon(BuildContext c, String title) => _say(c, title, const Text('قريباً'));

// still picture of a blue city: painted once, costs nothing per frame
class _City extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF1746A8), Color(0xFF7FC0FF), Color(0xFF233A6B), Color(0xFF0B1533)],
              stops: [0, .55, .66, 1]).createShader(Offset.zero & s));
    final base = s.height * .64, w = s.width / 30;
    for (var i = 0; i < 30; i++) {
      final h = s.height * (.1 + ((i * 37) % 23) / 75);
      c.drawRect(Rect.fromLTWH(i * w + 3, base - h, w - 6, h), Paint()..color = const Color(0xFF24498F));
      c.drawRect(Rect.fromLTWH(i * w + w / 2 - 1, base - h - 18, 2, 18), Paint()..color = const Color(0xFF9FD4FF));
      for (var y = base - h + 8; y < base - 8; y += 14) {
        c.drawRect(Rect.fromLTWH(i * w + 9, y, w - 18, 3), Paint()..color = const Color(0x558FD0FF));
      }
    }
  }

  @override
  bool shouldRepaint(_City o) => false;
}

// every screen: city, top bar, and a 1280x720 area scaled to any device
class _Screen extends StatelessWidget {
  const _Screen(this.tab, this.children);
  final String tab;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    Widget nav(String name, IconData icon, VoidCallback tap) => GestureDetector(
        onTap: tap,
        behavior: HitTestBehavior.opaque,
        child: Container(
            width: 140,
            decoration: BoxDecoration(
                color: tab == name ? const Color(0x662E8BFF) : null,
                border: Border(bottom: BorderSide(width: 5, color: tab == name ? _blue : Colors.transparent))),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.white, size: 34),
              Text(name, style: _t(18))
            ])));
    void home() => Navigator.popUntil(context, (r) => r.isFirst);
    void rewards() {
      if (tab != 'REWARDS') _go(context, const _Rewards());
    }

    return Scaffold(
        body: CustomPaint(
            painter: _City(),
            child: SafeArea(
                child: Center(
                    child: FittedBox(
                        child: SizedBox(
                            width: 1280,
                            height: 720,
                            child: Stack(children: [
                              Positioned(left: 0, top: 0, width: 1280, height: 90, child: ColoredBox(
                                  color: const Color(0xEE0B1B3F),
                                  child: Row(children: [
                                    const SizedBox(width: 16),
                                    Image.asset('assets/logo.png', width: 250, height: 76, fit: BoxFit.contain),
                                    const SizedBox(width: 120),
                                    nav('HOME', Icons.home, home),
                                    nav('ARMORY', Icons.construction, () => _go(context, const Armory())),
                                    nav('RANKINGS', Icons.emoji_events, () => _soon(context, 'RANKINGS')),
                                    nav('REWARDS', Icons.card_giftcard, rewards),
                                    const Spacer(),
                                    ListenableBuilder(
                                        listenable: progress,
                                        builder: (_, __) => Text('LV ${progress.rank + 1}  •  ${progress.xp} XP', style: _t(20, _gold))),
                                    IconButton(
                                        onPressed: () => openSettings(context),
                                        icon: const Icon(Icons.settings, color: Colors.white, size: 40)),
                                    const SizedBox(width: 10),
                                  ]))),
                              ...children,
                              if (Navigator.canPop(context))
                                Positioned(left: 16, top: 104, child: IconButton.filled(
                                    onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back))),
                            ])))))));
  }
}

// the reference picture itself, with touch areas in its own pixels
class Home extends StatelessWidget {
  const Home({super.key, required this.solo});
  final WidgetBuilder solo;

  @override
  Widget build(BuildContext context) {
    Widget at(double l, double t, double r, double b, Widget child) =>
        Positioned(left: l, top: t, width: r - l, height: b - t, child: child);
    Widget tap(double l, double t, double r, double b, VoidCallback f) =>
        at(l, t, r, b, GestureDetector(behavior: HitTestBehavior.opaque, onTap: f));
    Widget value(double l, double t, double r, double b, Color bg, Widget child) =>
        at(l, t, r, b, ColoredBox(color: bg, child: FittedBox(fit: BoxFit.scaleDown, child: child)));
    void rewards() => _go(context, const _Rewards());

    return Scaffold(
        backgroundColor: const Color(0xFF0B1533),
        resizeToAvoidBottomInset: false,
        body: SafeArea(
            child: Center(
                child: FittedBox(
                    child: SizedBox(
                        width: 1672,
                        height: 941,
                        child: ListenableBuilder(
                            listenable: progress,
                            builder: (_, __) => Stack(children: [
                                  const Positioned.fill(child: MenuLive()),
                                  at(1364, 30, 1546, 95, const CoinPill()),
                                  value(1380, 810, 1636, 877, const Color(0xFF182748), SizedBox(width: 250, child: Column(children: [
                                    Text('Level ${progress.rank + 1}  •  ${progress.xp} XP', style: _t(22)),
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(value: progress.toNext, minHeight: 18, color: _teal),
                                  ]))),
                                  tap(710, 0, 865, 117, () => _go(context, const Armory())),
                                  tap(875, 0, 1025, 117, () => _soon(context, 'RANKINGS')),
                                  tap(1045, 0, 1200, 117, rewards),
                                  tap(0, 772, 532, 898, rewards),
                                  at(600, 130, 1070, 205, FilledButton(
                                      onPressed: () => _go(context, const OnlineRooms()),
                                      child: const Text('ONLINE (BETA)'))),
                                  at(1573, 27, 1642, 95, const GearButton()),
                                  tap(20, 245, 545, 693, () => _go(context, Builder(builder: solo))),
                                  at(520, 261, 1101, 730, FfaMenu(
                                      join: () => openJoin(context),
                                      create: () => _rooms(context, 'CREATE ROOM',
                                      {'FREE FOR ALL': ['1 ضد 1', for (var i = 3; i <= 6; i++) '$i لاعبين']}))),
                                  tap(1137, 262, 1620, 704, () => _go(context, const _TeamsScreen())),
                                ]))))))) ;
  }
}

// there is no network play yet, so choosing a size only says so
void _rooms(BuildContext context, String title, Map<String, List<String>> groups) => _say(
    context,
    title,
    SizedBox(width: 520, child: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final g in groups.entries) ...[
        Padding(padding: const EdgeInsets.all(8), child: Text(g.key, style: _t(19, _teal))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in g.value)
            FilledButton(onPressed: () => openLobby(context, title, s), child: Text(s)),
        ]),
      ]
    ])));

class _Rewards extends StatelessWidget {
  const _Rewards();

  @override
  Widget build(BuildContext context) => _Screen('REWARDS', [
        Positioned(left: 90, right: 90, top: 115, bottom: 20, child: ListenableBuilder(
            listenable: progress,
            builder: (_, __) => ListView(children: [
                  Text('${rankNames[progress.rank]}   •   Level ${progress.rank + 1}   •   ${progress.xp} XP', style: _t(32, _gold)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: progress.toNext, minHeight: 16, color: _teal),
                  Text('المباريات ${progress.matches}   •   الانتصارات ${progress.wins}', style: _t(20)),
                  const SizedBox(height: 14),
                  Text('الميداليات', style: _t(26)),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (var i = 0; i < medalNames.length; i++)
                      Chip(
                          avatar: Icon(progress.medals.contains(i) ? Icons.military_tech : Icons.lock),
                          label: Text('${medalNames[i]}: ${medalNeeds[i]}')),
                  ]),
                  const SizedBox(height: 14),
                  Text('الرتب', style: _t(26)),
                  for (var i = 0; i < rankNames.length; i++)
                    Text('${i <= progress.rank ? '★' : '☆'}  ${rankNames[i]}  —  ${rankXp[i]} XP',
                        style: _t(20, i <= progress.rank ? _gold : Colors.white70)),
                ]))),
      ]);
}


// Dedicated animated team-size selection screen. Keeps the existing lobby flow.
class _TeamsScreen extends StatefulWidget {
  const _TeamsScreen();
  @override
  State<_TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<_TeamsScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 5200))..repeat();
  int _selected = 2;

  @override
  void dispose() { _motion.dispose(); super.dispose(); }

  Future<void> _enter(int count) async {
    setState(() => _selected = count);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 780),
      pageBuilder: (_, __, ___) => _TeamLaunch(count),
      transitionsBuilder: (_, animation, __, child) => FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(animation: animation, builder: (_, child) => Stack(children: [
          child!,
          Positioned.fill(child: IgnorePointer(child: CustomPaint(
            painter: _LightSweep(animation.value),))),
        ])),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final rtl = settings.rtl;
    return Scaffold(backgroundColor: const Color(0xFF050D25), body: SafeArea(
      child: Center(child: FittedBox(child: SizedBox(width: 1280, height: 720,
        child: AnimatedBuilder(animation: _motion, builder: (_, __) => Stack(children: [
          const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF071A39), Color(0xFF10113D), Color(0xFF070B20)])))),
          Positioned.fill(child: CustomPaint(painter: _AquaWaves(_motion.value))),
          Positioned(left: 30, top: 22, child: IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: const Color(0x5532DFFF)),
            onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back, color: Colors.white, size: 30))),
          Positioned(left: 0, right: 0, top: 78, child: Column(children: [
            Text(settings.tr('اختر حجم الفريق', 'SELECT TEAM SIZE'), textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              style: _t(43, const Color(0xFF8AF5FF))),
            const SizedBox(height: 10),
            Text(settings.tr('اختر عدد اللاعبين لكل فريق', 'CHOOSE PLAYERS PER TEAM'),
              style: _t(19, Colors.white70)),
          ])),
          Positioned(left: 100, right: 100, top: 220, bottom: 130,
            child: Row(textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final n in [2,3,4,5,6]) Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: _TeamSizeCard(count: n, selected: _selected == n,
                  pulse: _motion.value, onTap: () => _enter(n)),)),
            ])),
          Positioned(left: 0, right: 0, bottom: 36, child: Center(child: Text(
            settings.tr('الأزرق ضد البنفسجي', 'BLUE TEAM VS PURPLE TEAM'),
            style: _t(18, const Color(0xFFB8C9FF))))),
        ]))))),
    ));
  }
}

class _TeamSizeCard extends StatelessWidget {
  const _TeamSizeCard({required this.count, required this.selected, required this.pulse, required this.onTap});
  final int count; final bool selected; final double pulse; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final glow = selected ? 18.0 + 10.0 * (0.5 + 0.5 * sin(pulse * pi * 2)) : 2.0;
    return GestureDetector(onTap: onTap, child: AnimatedContainer(
      duration: const Duration(milliseconds: 240), height: selected ? 260 : 232,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: selected ? [const Color(0xFF164F78), const Color(0xFF25205D)] : [const Color(0xCC10264A), const Color(0xCC171638)]),
        border: Border.all(color: selected ? const Color(0xFF72F6FF) : const Color(0x886D7FFF), width: selected ? 3 : 1.5),
        boxShadow: [BoxShadow(color: (selected ? const Color(0xFF29DFFF) : const Color(0xFF755BFF)).withValues(alpha: selected ? .65 : .16), blurRadius: glow, spreadRadius: selected ? 2 : 0)]),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$count', style: _t(72, selected ? const Color(0xFF9FFFFF) : Colors.white)),
        Text('VS', style: _t(17, const Color(0xFFB7A9FF))),
        Text('$count', style: _t(72, selected ? const Color(0xFFDCB9FF) : Colors.white)),
        const SizedBox(height: 12),
        Text(settings.tr('لاعبين', 'PLAYERS'), style: _t(15, Colors.white70)),
      ]),
    ));
  }
}

class _AquaWaves extends CustomPainter {
  _AquaWaves(this.phase); final double phase;
  @override
  void paint(Canvas canvas, Size size) {
    for (var layer = 0; layer < 5; layer++) {
      final path = Path()..moveTo(0, size.height * (.28 + layer * .12));
      for (var x = 0.0; x <= size.width; x += 12) {
        final y = size.height * (.28 + layer * .12) +
          sin(x / (105 + layer * 19) + phase * pi * 2 + layer) * (12 + layer * 3) +
          cos(x / 190 - phase * pi * 2) * 8;
        path.lineTo(x, y);
      }
      canvas.drawPath(path, Paint()..color = const Color(0xFF31E8FF).withValues(alpha: .10 - layer * .012)
        ..style = PaintingStyle.stroke..strokeWidth = layer == 0 ? 3 : 1.4);
    }
  }
  @override bool shouldRepaint(_AquaWaves old) => old.phase != phase;
}

class _LightSweep extends CustomPainter {
  _LightSweep(this.progress); final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width * progress;
    canvas.drawRect(Rect.fromLTWH(x - size.width * .22, 0, size.width * .18, size.height),
      Paint()..shader = const LinearGradient(colors: [Colors.transparent, Color(0xAA55EFFF), Color(0x885E53FF), Colors.transparent]).createShader(Rect.fromLTWH(x - size.width * .22, 0, size.width * .18, size.height)));
  }
  @override bool shouldRepaint(_LightSweep old) => old.progress != progress;
}

class _TeamLaunch extends StatefulWidget {
  const _TeamLaunch(this.count); final int count;
  @override State<_TeamLaunch> createState() => _TeamLaunchState();
}
class _TeamLaunchState extends State<_TeamLaunch> {
  @override void initState() { super.initState(); Future<void>.delayed(const Duration(milliseconds: 520), () {
    if (mounted) openLobby(context, 'TEAMS', '${widget.count} ضد ${widget.count}');
  }); }
  @override Widget build(BuildContext context) => const Scaffold(backgroundColor: Color(0xFF07132D),
    body: Center(child: CircularProgressIndicator(color: Color(0xFF64EEFF))));
}
