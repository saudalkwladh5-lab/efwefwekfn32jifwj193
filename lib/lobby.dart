import 'dart:math';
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
      Positioned.fill(child: Image.asset('assets/lobby.jpg', fit: BoxFit.cover)),
      SafeArea(child: Center(child: FittedBox(child: SizedBox(width: 1672, height: 941, child: child)))),
    ]));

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

void openJoin(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const _Join()));

class _Join extends StatefulWidget {
  const _Join();
  @override
  State<_Join> createState() => _JoinState();
}

class _JoinState extends State<_Join> {
  bool _sent = false;

  @override
  Widget build(BuildContext context) => _page(Center(
      child: SizedBox(
          width: 900,
          height: 660,
          child: _frame(
              fill: const Color(0xE6131A4A),
              edge: _purple,
              cut: 40,
              Column(children: [
                Container(
                    height: 130,
                    decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2457E6), _purple])),
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(children: [
                      const SizedBox(width: 90),
                      Expanded(child: Center(child: Text('JOIN ROOM', style: _s(62)))),
                      _button(const Icon(Icons.close, color: Colors.white, size: 50), () => Navigator.pop(context)),
                    ])),
                const SizedBox(height: 50),
                SizedBox(
                    width: 760,
                    height: 120,
                    child: _frame(
                        fill: const Color(0xFF081233),
                        Center(
                            child: TextField(
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                maxLength: 4,
                                style: _s(54),
                                onChanged: (v) => setState(() => _sent = v.length == 4),
                                onSubmitted: (_) => setState(() => _sent = true),
                                decoration: InputDecoration(
                                    border: InputBorder.none,
                                    counterText: '',
                                    hintText: 'ROOM CODE',
                                    hintStyle: _s(48, const Color(0xFF8EA4D8))))))),
                const SizedBox(height: 40),
                const _Radar(),
                const SizedBox(height: 16),
                Text(_sent ? '\u{627}\u{644}\u{631}\u{628}\u{637} \u{628}\u{64A}\u{646} \u{627}\u{644}\u{647}\u{648}\u{627}\u{62A}\u{641} \u{642}\u{631}\u{64A}\u{628}\u{627}\u{64B}' : 'LOOKING FOR NEARBY PHONES\u{2026}',
                    style: _s(30, const Color(0xFFD5E2FF))),
                const Spacer(),
                Container(height: 8, color: const Color(0xFF2DFFB0)),
              ])))));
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
              1000 + Random().nextInt(9000))));
}

class _Lobby extends StatelessWidget {
  const _Lobby(this.mode, this.count, this.firstTeam, this.code);
  final String mode;
  final int count, firstTeam, code;

  Widget _card(int i, double w, double h) {
    final edge = i < firstTeam ? _cyan : _purple;
    final number = '${i + 1}'.padLeft(2, '0');
    if (i > 0) {
      return SizedBox(
          width: w,
          height: h,
          child: _frame(
              edge: edge.withValues(alpha: .45),
              fill: const Color(0x55102060),
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(number, style: _s(w * .28, edge.withValues(alpha: .35))),
                Text('WAITING\u{2026}', style: _s(w * .08, Colors.white38)),
              ])));
    }
    return SizedBox(
        width: w,
        height: h,
        child: _frame(
            edge: edge,
            ListenableBuilder(
                listenable: profile,
                builder: (_, __) => Column(children: [
                      Expanded(
                          flex: 3,
                          child: Stack(alignment: Alignment.center, children: [
                            Positioned.fill(child: Image.asset('assets/lobby.jpg', fit: BoxFit.cover)),
                            Transform(
                                transform: Matrix4.skewX(-.3),
                                alignment: Alignment.center,
                                child: Container(width: w * .62, color: edge)),
                            FittedBox(child: Text(number, style: _s(92))),
                          ])),
                      Container(
                          height: h * .13,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          color: const Color(0xFF0A1236),
                          child: Row(children: [
                            Expanded(
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(profile.name, style: _s(32)))),
                            Image.asset('assets/rank.png', height: h * .09),
                          ])),
                      Expanded(
                          flex: 4,
                          child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Image.asset('assets/weapons/w${profile.weapon + 1}.png'))),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(weaponNames[profile.weapon], style: _s(w * .075, const Color(0xFFFF8FB0))),
                            Text('HOST', style: _s(w * .075, _gold)),
                          ])),
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    final columns = count <= 6 ? count : (count / 2).ceil();
    final rows = count <= 6 ? 1 : 2;
    final w = min(360.0, (1600 - 20.0 * (columns - 1)) / columns);
    final h = rows == 1 ? min(620.0, w * 1.8) : 370.0;
    return _page(Stack(children: [
      Positioned(
          left: 36,
          top: 30,
          child: Row(children: [
            _button(const Icon(Icons.chevron_left, color: Colors.white, size: 58), () => Navigator.pop(context)),
            const SizedBox(width: 24),
            SizedBox(
                width: 230,
                height: 80,
                child: _frame(
                    cut: 16,
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.ios_share, color: _cyan, size: 36),
                      const SizedBox(width: 16),
                      Text('$code', style: _s(38)),
                    ]))),
          ])),
      Positioned(
          right: 44,
          top: 52,
          child: Row(children: [
            const Icon(Icons.circle, color: Color(0xFF4DFFA0), size: 22),
            const SizedBox(width: 14),
            Text('$mode  \u{2022}  1/$count', style: _s(32)),
          ])),
      Positioned.fill(
          top: 130,
          child: Center(
              child: SizedBox(
                  width: columns * w + 20 * (columns - 1),
                  child: Wrap(spacing: 20, runSpacing: 20, children: [
                    for (var i = 0; i < count; i++) _card(i, w, h),
                  ])))),
    ]));
  }
}

void askName(BuildContext context) {
  var text = '';
  showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) {
        void save() {
          if (text.trim().isEmpty) return;
          profile.setName(text.trim());
          Navigator.pop(d);
        }

        return PopScope(
            canPop: false,
            child: AlertDialog(
                scrollable: true,
                backgroundColor: const Color(0xFF0E2046),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18), side: const BorderSide(color: _cyan, width: 2)),
                title: Text('\u{627}\u{643}\u{62A}\u{628} \u{627}\u{633}\u{645}\u{643}', textAlign: TextAlign.center, style: _s(24)),
                content: TextField(
                    autofocus: true,
                    maxLength: 12,
                    textAlign: TextAlign.center,
                    style: _s(24),
                    onChanged: (v) => text = v,
                    onSubmitted: (_) => save()),
                actions: [FilledButton(onPressed: save, child: const Text('\u{627}\u{628}\u{62F}\u{623}'))]));
      });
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
