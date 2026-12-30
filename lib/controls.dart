import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings.dart';
import 'weapon.dart';

// Where the match buttons are and how big, as the player set them.

// the usual place of each button: from the right edge and from the top
const controlHomes = {
  'fire': Offset(56, 232),
  'aim': Offset(158, 262),
  'ammo': Offset(18, 88),
};

// the aim button starts on the left side, the others on the right
Offset homeOf(String name, Size screen) {
  final home = controlHomes[name]!;
  return name == 'aim' ? Offset(screen.width - 112, 232) : home;
}

// a new name for the aim button, so an old saved place does not move it back
String _key(String name) => name == 'aim' ? 'control_aim_left' : 'control_$name';

// how far it was moved (parts of the screen's width and height) and its size
typedef Spot = ({double dx, double dy, double scale});
const Spot _usual = (dx: 0, dy: 0, scale: 1);

class Controls extends ChangeNotifier {
  final Map<String, Spot> _spots = {};
  bool _loaded = false;

  Spot of(String name) => _spots[name] ?? _usual;

  void set(String name, Spot spot) {
    _spots[name] = spot;
    notifyListeners();
  }

  void reset() {
    _spots.clear();
    notifyListeners();
  }

  Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      for (final name in controlHomes.keys) {
        final v = p.getStringList(_key(name))?.map(double.tryParse).toList();
        if (v != null && v.length == 3 && !v.contains(null)) {
          _spots[name] = (dx: v[0]!, dy: v[1]!, scale: v[2]!);
        }
      }
      _loaded = true;
      notifyListeners();
    } catch (_) {
      // storage blocked: the usual places
    }
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    for (final name in controlHomes.keys) {
      final s = of(name);
      await p.setStringList(_key(name), ['${s.dx}', '${s.dy}', '${s.scale}']);
    }
    _loaded = true;
  }
}

final controls = Controls();

// drag a button to move it; touch it and use the slider to make it bigger or smaller
class ControlsEditor extends StatefulWidget {
  const ControlsEditor({super.key});
  @override
  State<ControlsEditor> createState() => _ControlsEditorState();
}

class _ControlsEditorState extends State<ControlsEditor> {
  String picked = 'fire';
  bool saved = false;

  Map<String, Spot>? before;

  @override
  void initState() {
    super.initState();
    controls.load().then((_) => before = Map.of(controls._spots));
  }

  // leaving without saving goes back to how it was
  @override
  void dispose() {
    final old = before;
    if (!saved && old != null) {
      controls._spots
        ..clear()
        ..addAll(old);
    }
    super.dispose();
  }

  void drag(String name, Offset by, Size screen) {
    final home = homeOf(name, screen);
    final s = controls.of(name);
    // it stays on the screen
    final right = (home.dx - (s.dx * screen.width + by.dx)).clamp(0.0, screen.width - 60);
    final top = (home.dy + s.dy * screen.height + by.dy).clamp(0.0, screen.height - 50);
    controls.set(name, (
      dx: (home.dx - right) / screen.width,
      dy: (top - home.dy) / screen.height,
      scale: s.scale
    ));
  }

  Widget button(Size screen, String name, Widget look) {
    final home = homeOf(name, screen);
    final s = controls.of(name);
    final inner = Transform.scale(
        scale: s.scale,
        child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => picked = name),
            onPanStart: (_) => setState(() => picked = name),
            // the finger moves on the screen, the button is measured before its size changes
            onPanUpdate: (d) => drag(name, d.delta * s.scale, screen),
            child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                    border: Border.all(
                        color: picked == name ? const Color(0xFFFFD500) : Colors.transparent,
                        width: 2)),
                child: IgnorePointer(child: look))));
    return Positioned(
        right: home.dx - s.dx * screen.width,
        top: home.dy + s.dy * screen.height,
        child: inner);
  }

  Widget choice(String label, Color color, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white),
          onPressed: onTap,
          child: Text(label)));

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Scaffold(
        backgroundColor: const Color(0xFF10173A),
        body: ListenableBuilder(
            listenable: controls,
            builder: (_, __) => Stack(fit: StackFit.expand, children: [
                  Positioned(
                      left: 16,
                      bottom: 12,
                      width: screen.width * .55,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                            tr('اسحب الزر لتغيّر مكانه، والمسه ثم حرّك الشريط لتغيّر حجمه',
                                'Drag a button to move it; touch it, then slide to resize'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 14)),
                        Slider(
                            min: .6,
                            max: 1.8,
                            value: controls.of(picked).scale.clamp(.6, 1.8),
                            onChanged: (v) {
                              final s = controls.of(picked);
                              controls.set(picked, (dx: s.dx, dy: s.dy, scale: v));
                            }),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          choice(tr('حفظ', 'Save'), const Color(0xFF1457E8), () async {
                            await controls.save();
                            saved = true;
                            if (context.mounted) Navigator.pop(context);
                          }),
                          choice(tr('الوضع الأصلي', 'Reset'), const Color(0xFF7A2FB0),
                              controls.reset),
                          choice(tr('خروج', 'Exit'), const Color(0xFF555B78),
                              () => Navigator.pop(context)),
                        ]),
                      ])),
                  button(screen, 'ammo', ammoPreview()),
                  button(screen, 'aim', aimButton(() {}, false)),
                  button(screen, 'fire', firePreview()),
                ])));
  }
}
