import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'music.dart';
import 'settings.dart';

// The end of a match: the victory or the defeat picture, the real numbers written
// into it, a pulsing light on the title and a living CONTINUE button.
const _size = Size(1672, 941);
const _button = Rect.fromLTRB(578, 806, 1100, 910);

Path _hexagon(Rect r) => Path()
  ..moveTo(r.left + 42, r.top)
  ..lineTo(r.right - 42, r.top)
  ..lineTo(r.right, r.center.dy)
  ..lineTo(r.right - 42, r.bottom)
  ..lineTo(r.left + 42, r.bottom)
  ..lineTo(r.left, r.center.dy)
  ..close();

class ResultsScreen extends StatefulWidget {
  const ResultsScreen(
      {super.key, required this.won, required this.damage, this.coins = 0, this.note = '', required this.onContinue});
  final bool won;
  final int damage, coins;
  final String note; // why no PA was added
  final VoidCallback onContinue;
  @override
  State<ResultsScreen> createState() => _ResultsState();
}

class _ResultsState extends State<ResultsScreen> with TickerProviderStateMixin {
  late final pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))
        ..repeat(reverse: true);
  late final sweep =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  bool down = false, over = false, gone = false;

  final player = AudioPlayer();
  late final Future<void> started;

  // the victory song repeats while this window is open; the defeat sound plays once
  Future<void> start() async {
    try {
      await player.setReleaseMode(widget.won ? ReleaseMode.loop : ReleaseMode.stop);
      await player.play(AssetSource('sfx/${widget.won ? 'victory' : 'defeat'}.mp3'),
          volume: settings.music);
    } catch (e) {
      debugPrint('sound: $e');
    }
  }

  // the sound leaves gently, over a second and a half, after the window has closed
  static Future<void> fadeOut(AudioPlayer player, double from) async {
    try {
      for (var i = 29; i >= 0; i--) {
        await player.setVolume(from * i / 30);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    } catch (_) {
    } finally {
      await player.dispose();
      musicHold.value--; // the menu music may return now
    }
  }

  @override
  void initState() {
    super.initState();
    musicHold.value++;
    started = start();
  }

  String get picture => 'assets/results/${widget.won ? 'victory' : 'defeat'}.png';

  @override
  void dispose() {
    final level = settings.music;
    started.then((_) => fadeOut(player, level));
    pulse.dispose();
    sweep.dispose();
    super.dispose();
  }

  void leave() {
    if (gone) return; // one press only
    gone = true;
    HapticFeedback.mediumImpact();
    widget.onContinue();
  }

  Widget number(double x, double y, String text, double size) => Positioned(
      left: x - 200,
      top: y - 50,
      width: 400,
      height: 100,
      child: Center(
          child: Text(text,
              textDirection: TextDirection.ltr,
              maxLines: 1,
              style: TextStyle(
                  fontFamily: 'Barlow',
                  fontSize: size,
                  height: 1,
                  color: Colors.white,
                  decoration: TextDecoration.none))));

  @override
  Widget build(BuildContext context) {
    final won = widget.won;
    return ColoredBox(
        color: const Color(0xFF00194E),
        child: Center(
            child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox.fromSize(
                    size: _size,
                    child: Stack(children: [
                      Positioned.fill(child: Image.asset(picture, fit: BoxFit.fill)),
                      // the light breathing on VICTORY or DEFEAT
                      Positioned.fromRect(
                          rect: won
                              ? const Rect.fromLTRB(530, 80, 1195, 290)
                              : const Rect.fromLTRB(540, 95, 1145, 292),
                          child: FadeTransition(
                              opacity: Tween<double>(begin: .1, end: .9).animate(
                                  CurvedAnimation(parent: pulse, curve: Curves.easeInOut)),
                              child: Image.asset(
                                  'assets/results/glow_${won ? 'victory' : 'defeat'}.png',
                                  fit: BoxFit.fill))),
                      number(won ? 930 : 940, won ? 431 : 430, '+ ${widget.damage}', 72),
                      number(won ? 933 : 942, won ? 526 : 525, '+ ${widget.coins}', 72),
                      if (widget.note.isNotEmpty)
                        Positioned(
                            left: 1200,
                            top: 470,
                            width: 440,
                            height: 120,
                            child: Center(
                                child: Text(widget.note,
                                    textAlign: TextAlign.center,
                                    textDirection:
                                        settings.rtl ? TextDirection.rtl : TextDirection.ltr,
                                    style: const TextStyle(
                                        color: Color(0xFFFFD36A),
                                        fontSize: 30,
                                        fontWeight: FontWeight.w800,
                                        decoration: TextDecoration.none)))),
                      number(won ? 843 : 840, 707, '${widget.damage}', 48),
                      // the button of the picture itself, pressed and lit
                      Positioned.fill(
                          child: AnimatedScale(
                              scale: down ? .95 : (over ? 1.03 : 1),
                              alignment: Alignment(_button.center.dx / _size.width * 2 - 1,
                                  _button.center.dy / _size.height * 2 - 1),
                              duration: const Duration(milliseconds: 90),
                              child: IgnorePointer(
                                  child: RepaintBoundary(
                                      child: Stack(fit: StackFit.expand, children: [
                                ClipPath(
                                    clipper: const _Hex(),
                                    child: Image.asset(picture, fit: BoxFit.fill)),
                                CustomPaint(painter: _Light(pulse, sweep)),
                              ]))))),
                      Positioned.fromRect(
                          rect: _button,
                          child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              onEnter: (_) => setState(() => over = true),
                              onExit: (_) => setState(() => over = false),
                              child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTapDown: (_) => setState(() => down = true),
                                  onTapCancel: () => setState(() => down = false),
                                  onTapUp: (_) => setState(() => down = false),
                                  onTap: leave))),
                    ])))));
  }
}

class _Hex extends CustomClipper<Path> {
  const _Hex();
  @override
  Path getClip(Size size) => _hexagon(_button);
  @override
  bool shouldReclip(_Hex old) => false;
}

class _Light extends CustomPainter {
  _Light(this.pulse, this.sweep) : super(repaint: Listenable.merge([pulse, sweep]));
  final Animation<double> pulse, sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _hexagon(_button), t = Curves.easeInOut.transform(pulse.value);
    // breathing neon around the edge
    canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8 + 8 * t
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFF1E8CFF).withValues(alpha: .25 + .5 * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    canvas.save();
    canvas.clipPath(shape);
    // a gentle brightness
    canvas.drawRect(
        _button,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFF2060C0).withValues(alpha: .16 * t));
    // a band of light crossing now and then
    final x = _button.left - 160 + (_button.width + 320) * (sweep.value * 1.6).clamp(0.0, 1.0);
    final band = Rect.fromLTWH(x - 60, _button.top - 30, 120, _button.height + 60);
    canvas.translate(band.center.dx, band.center.dy);
    canvas.rotate(.35);
    canvas.translate(-band.center.dx, -band.center.dy);
    canvas.drawRect(
        band,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = const LinearGradient(
                  colors: [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)])
              .createShader(band));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Light old) => false;
}
