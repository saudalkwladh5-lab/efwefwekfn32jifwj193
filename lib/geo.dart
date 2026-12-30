import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'profile.dart';
import 'progress.dart';
import 'settings.dart';
import 'xp.dart';

const _gold = Color(0xFFFFC23C), _cyan = Color(0xFF32E1FF), _purple = Color(0xFFB95AFF);
const _tints = [_cyan, Color(0xFFD7874B), Color(0xFFC8D4E4), _gold, Color(0xFF6EEBD7), Color(0xFF78AAFF), Color(0xFFFF556E), _purple];

TextStyle _t(double s, [Color c = Colors.white]) => TextStyle(
    fontSize: s, color: c, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, decoration: TextDecoration.none);

Widget _at(double l, double t, double w, double h, Widget child) =>
    Positioned(left: l, top: t, width: w, height: h, child: child);
Widget _text(String s, double size, [Color c = Colors.white]) =>
    Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(s, style: _t(size, c))));
String _rank(int i) => tr(rankNames[i].split(' ').first, rankNames[i].split(' ').last);

Path _ngon(Offset c, double r, int n, [double a = -pi / 2]) => Path()
  ..addPolygon([for (var i = 0; i < n; i++) c + Offset.fromDirection(a + i * 2 * pi / n, r)], true);
Path _shield(Offset c, double w, double h) => Path()
  ..addPolygon([
    c + Offset(-w, -h * .75), c + Offset(0, -h), c + Offset(w, -h * .75),
    c + Offset(w * .88, h * .4), c + Offset(0, h), c + Offset(-w * .88, h * .4)
  ], true);
Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..strokeWidth = w
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round;

class _Paint extends CustomPainter {
  _Paint(this.draw);
  final void Function(Canvas, Size) draw;
  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);
  @override
  bool shouldRepaint(_Paint old) => true;
}

/// Top bar, moving background and a 1280x720 area. [t] goes from 0 to 1.
class _Shell extends StatefulWidget {
  const _Shell(this.tab, this.color, this.builder);
  final String tab;
  final Color color;
  final List<Widget> Function(double t) builder;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _open(String name) {
    if (name == widget.tab) return;
    if (name == 'HOME') {
      Navigator.popUntil(context, (r) => r.isFirst);
    } else if (name == 'RANKINGS') {
      showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(content: Text(tr('قريباً', 'Coming soon'))));
    } else {
      Navigator.pushReplacement(context,
          MaterialPageRoute<void>(builder: (_) => name == 'ARMORY' ? const Armory() : const Rewards()));
    }
  }

  Widget _nav(int i, String name, String label) => _at(
      370.0 + i * 150,
      0,
      150,
      90,
      GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _open(name),
          child: Container(
              color: name == widget.tab ? widget.color.withValues(alpha: .35) : null,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(width: 46, height: 42, child: CustomPaint(painter: _Paint((c, s) => _icon(c, name)))),
                Text(label, style: _t(16)),
              ]))));

  // house, crossed swords, cup, gift: drawn on 46x42
  void _icon(Canvas c, String name) {
    final white = _fill(Colors.white), pen = _line(Colors.white, 4);
    void line(double a, double b, double x, double y) => c.drawLine(Offset(a, b), Offset(x, y), pen);
    if (name == 'HOME') {
      c.drawPath(Path()..addPolygon(const [Offset(3, 20), Offset(23, 2), Offset(43, 20), Offset(37, 20),
        Offset(37, 39), Offset(27, 39), Offset(27, 27), Offset(19, 27), Offset(19, 39), Offset(9, 39), Offset(9, 20)], true), white);
    } else if (name == 'ARMORY') {
      line(6, 4, 38, 36);
      line(40, 4, 8, 36);
      line(28, 39, 41, 26);
      line(5, 26, 18, 39);
    } else if (name == 'RANKINGS') {
      c.drawPath(Path()..addPolygon(const [Offset(11, 3), Offset(35, 3), Offset(31, 20), Offset(23, 26), Offset(15, 20)], true), white);
      c.drawOval(const Rect.fromLTRB(3, 6, 43, 18), _line(Colors.white, 3));
      line(23, 25, 23, 37);
      line(11, 38, 35, 38);
    } else {
      c.drawRect(const Rect.fromLTRB(4, 12, 21, 20), white);
      c.drawRect(const Rect.fromLTRB(25, 12, 42, 20), white);
      c.drawRect(const Rect.fromLTRB(7, 23, 21, 40), white);
      c.drawRect(const Rect.fromLTRB(25, 23, 39, 40), white);
      c.drawCircle(const Offset(16, 7), 5, _line(Colors.white, 3));
      c.drawCircle(const Offset(30, 7), 5, _line(Colors.white, 3));
    }
  }

  void _background(Canvas c, double t) {
    for (var i = 0; i < 6; i++) {
      final o = Offset(120.0 + i * 220, 180.0 + (i % 3) * 210);
      c.drawPath(_ngon(o, 70.0 + i % 3 * 30, 3 + i % 4, t * 2 * pi * (i.isEven ? 1 : -1)),
          _line(widget.color.withValues(alpha: .18), 2));
    }
    for (var i = 0; i < 30; i++) {
      final y = 720 - (i * 97 + t * 1440) % 720;
      c.drawPath(_ngon(Offset((i * 173 % 1280).toDouble(), y), 3.0 + i % 3, 4),
          _fill(widget.color.withValues(alpha: .6)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF070C20),
      body: SafeArea(
          child: Center(
              child: FittedBox(
                  child: SizedBox(
                      width: 1280,
                      height: 720,
                      child: AnimatedBuilder(
                          animation: Listenable.merge([_c, profile, progress, settings, xp]),
                          builder: (context, _) => Stack(textDirection: TextDirection.ltr, children: [
                                Positioned.fill(child: CustomPaint(painter: _Paint((c, s) => _background(c, _c.value)))),
                                _at(0, 0, 1280, 90, const ColoredBox(color: Color(0xF0091430))),
                                _at(24, 0, 300, 90, _text('PHANTOM AR', 32)),
                                _nav(0, 'HOME', tr('الرئيسية', 'HOME')),
                                _nav(1, 'ARMORY', tr('الأسلحة', 'ARMORY')),
                                _nav(2, 'RANKINGS', tr('الترتيب', 'RANKINGS')),
                                _nav(3, 'REWARDS', tr('الجوائز', 'REWARDS')),
                                _at(975, 0, 220, 90, _text('LV ${progress.rank + 1}  •  ${progress.xp} XP', 20, _gold)),
                                _at(1205, 15, 60, 60, IconButton(
                                    onPressed: () => openSettings(context),
                                    icon: const Icon(Icons.settings, color: Colors.white, size: 36))),
                                ...widget.builder(_c.value),
                              ])))))));
}

class Armory extends StatefulWidget {
  const Armory({super.key});
  @override
  State<Armory> createState() => _ArmoryState();
}

class _ArmoryState extends State<Armory> {
  late int _shown = profile.weapon;

  Widget _gun(int i) => Image.asset(i == 0 ? 'assets/weapons/armory1.png' : 'assets/ui/room_w2.png', fit: BoxFit.contain);

  @override
  Widget build(BuildContext context) {
    final color = _shown == 0 ? _cyan : const Color(0xFFFF6A2A);
    final locked = _shown == 1 && !xp.scarUnlocked;
    return _Shell('ARMORY', color, (t) => [
          _at(40, 110, 860, 590, CustomPaint(painter: _Paint((c, s) {
            // the stand: flat hexagons with a light going round them
            c.save();
            c.translate(430, 420);
            c.scale(1, .28);
            for (final r in [360.0, 290.0, 220.0]) {
              c.drawPath(_ngon(Offset.zero, r, 6, 0), _fill(color.withValues(alpha: .08)));
              c.drawPath(_ngon(Offset.zero, r, 6, 0), _line(color, 5));
            }
            c.drawCircle(Offset.fromDirection(t * 4 * pi, 325), 16, _fill(Colors.white));
            c.restore();
            for (var i = 0; i < 3; i++) {
              c.drawArc(Rect.fromCircle(center: const Offset(430, 250), radius: 210.0 + i * 28),
                  t * 2 * pi * (i + 1), 1.6, false, _line(color.withValues(alpha: .5), 4));
            }
          }))),
          _at(150, 190 + sin(t * 8 * pi) * 9, 640, 320, Opacity(opacity: locked ? .35 : 1, child: _gun(_shown))),
          if (locked) _at(420, 290, 100, 100, const Icon(Icons.lock, color: Colors.white, size: 90)),
          _at(60, 610, 820, 50, _text(weaponNames[_shown], 44)),
          _at(60, 660, 820, 40, _text(
              locked ? '${xp.total} / $scarXp XP' : profile.weapon == _shown ? 'EQUIPPED' : 'UNLOCKED',
              26, locked ? _gold : color)),
          for (var i = 0; i < weaponNames.length; i++)
            _at(920, 160.0 + i * 240, 320, 210, GestureDetector(
                onTap: () {
                  setState(() => _shown = i);
                  profile.pick(i); // ignored while the SCAR is locked
                },
                child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: ShapeDecoration(
                        color: const Color(0xCC0E1840),
                        shape: BeveledRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                            side: BorderSide(color: _shown == i ? color : Colors.white24, width: _shown == i ? 4 : 2))),
                    child: Column(children: [
                      Expanded(child: _gun(i)),
                      Text(weaponNames[i], style: _t(24)),
                    ])))),
        ]);
  }
}

class Rewards extends StatelessWidget {
  const Rewards({super.key});

  static const _medalEn = ['First match', 'First win', 'With friends', '10 wins', '50 matches', 'Pro', 'PHANTOM'];

  @override
  Widget build(BuildContext context) => _Shell('REWARDS', _purple, (t) {
        final rank = progress.rank;
        final beat = sin(t * 8 * pi);
        return [
          // winged shield with the level
          _at(40, 110, 300, 250, CustomPaint(painter: _Paint((c, s) {
            const o = Offset(150, 120);
            for (final d in [1.0, -1.0]) {
              for (var j = 0; j < 3; j++) {
                final y = o.dy - 40 + j * 28, x = o.dx + d * 55, tip = o.dx + d * (140 - j * 18);
                c.drawPath(Path()..addPolygon([Offset(x, y), Offset(tip, y - 22 - beat * 7),
                  Offset(tip - d * 12, y - 2 - beat * 7), Offset(x, y + 17)], true), _fill(j.isEven ? _cyan : _purple));
              }
            }
            c.drawPath(_shield(o, 62, 90), _fill(const Color(0xFF1E285A)));
            c.drawPath(_shield(o, 62, 90), _line(_gold, 5));
            c.drawPath(_shield(o, 47, 70), _line(Colors.white38, 2));
          }))),
          _at(140, 190, 100, 80, _text('${rank + 1}', 58, _gold)),
          _at(40, 360, 300, 46, _text(_rank(rank), 36)),
          _at(60, 415, 260, 16, LinearProgressIndicator(value: progress.toNext, color: _cyan, backgroundColor: Colors.white12)),
          _at(40, 438, 300, 30, _text('${progress.xp} XP', 20, _cyan)),
          _at(40, 545, 300, 30, _text('${tr('المباريات', 'Matches')}  ${progress.matches}', 22)),
          _at(40, 585, 300, 30, _text('${tr('الانتصارات', 'Wins')}  ${progress.wins}', 22)),
          // medals: a different shape for each one
          for (var i = 0; i < medalNames.length; i++) ...[
            _at(i < 4 ? 430.0 + i * 215 : 538.0 + (i - 4) * 215, i < 4 ? 110 : 275, 120, 120,
                CustomPaint(painter: _Paint((c, s) {
              final on = progress.medals.contains(i);
              final color = _tints[i].withValues(alpha: on ? 1 : .45);
              final sides = [3, 4, 5, 6, 8, 10, 12][i];
              const o = Offset(60, 60);
              c.drawPath(_ngon(o, 54, sides), _fill(color.withValues(alpha: on ? .35 : .12)));
              c.drawPath(_ngon(o, 54, sides), _line(color, on ? 5 : 3));
              c.drawPath(_ngon(o, 28, 3 + i % 4, t * 2 * pi), _line(color, 4));
              c.drawPath(_ngon(o, 28, 3 + i % 4, -t * 2 * pi), _line(color, 2));
            }))),
            _at(i < 4 ? 390.0 + i * 215 : 498.0 + (i - 4) * 215, i < 4 ? 232 : 397, 200, 30,
                _text(tr(medalNames[i], _medalEn[i]), 18, progress.medals.contains(i) ? Colors.white : Colors.white60)),
          ],
          // ranks: a track of shields
          _at(372, 455, 884, 240, CustomPaint(painter: _Paint((c, s) {
            c.drawRect(Offset.zero & s, _fill(const Color(0x99101A42)));
            c.drawRect(Offset.zero & s, _line(_gold, 2));
            final fill = min(770.0, (rank + progress.toNext) * 110);
            c.drawLine(const Offset(56, 115), const Offset(826, 115), _line(Colors.white24, 8));
            c.drawLine(const Offset(56, 115), Offset(56 + fill, 115), _line(_cyan, 8));
            for (var i = 0; i < rankNames.length; i++) {
              final o = Offset(56.0 + i * 110, 115);
              final color = _tints[i];
              if (i >= 4) {
                for (final d in [1.0, -1.0]) {
                  c.drawPath(Path()..addPolygon([o + Offset(d * 30, -22), o + Offset(d * 48, -38),
                    o + Offset(d * 40, -4), o + Offset(d * 29, 6)], true), _fill(color));
                }
              }
              if (i >= 6) {
                c.drawPath(Path()..addPolygon([o + const Offset(-16, -44), o + const Offset(-18, -62),
                  o + const Offset(-7, -52), o + const Offset(0, -66), o + const Offset(7, -52),
                  o + const Offset(18, -62), o + const Offset(16, -44)], true), _fill(color));
              }
              c.drawPath(_shield(o, 30, 42), _fill(const Color(0xFF0E1634)));
              c.drawPath(_shield(o, 30, 42), _fill(color.withValues(alpha: i <= rank ? .45 : .18)));
              c.drawPath(_shield(o, 30, 42), _line(color, i == rank ? 5 + beat : 3));
              for (var j = 0; j <= min(i, 3); j++) {
                final y = o.dy - 8 + j * 9 - min(i, 3) * 4;
                c.drawPath(Path()..addPolygon([Offset(o.dx - 12, y + 6), Offset(o.dx, y - 3), Offset(o.dx + 12, y + 6)], false), _line(color, 3));
              }
            }
          }))),
          _at(392, 465, 200, 34, Align(alignment: Alignment.centerLeft, child: Text(tr('الرتب', 'Ranks'), style: _t(26)))),
          for (var i = 0; i < rankNames.length; i++) ...[
            _at(375.0 + i * 110, 622, 106, 26, _text(_rank(i), 18, i <= rank ? Colors.white : Colors.white60)),
            _at(375.0 + i * 110, 650, 106, 24, _text('${rankXp[i]} XP', 15, _tints[i])),
          ],
        ];
      });
}
