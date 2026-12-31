import 'package:material_ui/material_ui.dart';
import 'lobby.dart';
import 'settings.dart';

TextStyle _t(double s, [Color c = Colors.white]) => TextStyle(
    fontFamily: 'Barlow',
    fontSize: s,
    color: c,
    fontWeight: FontWeight.w800,
    fontStyle: FontStyle.italic,
    decoration: TextDecoration.none);

// Drawn on 1672x941 and scaled, like the other pages
class ChooseMode extends StatelessWidget {
  const ChooseMode({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF070E26),
      body: Stack(children: [
        Positioned.fill(child: Image.asset('assets/lobby_neon.jpg', fit: BoxFit.cover)),
        SafeArea(
            child: Center(
                child: FittedBox(
                    child: SizedBox(
                        width: 1672,
                        height: 941,
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(80, 40, 80, 60),
                            child: Column(children: [
                              Row(children: [
                                IconButton(
                                    iconSize: 56,
                                    color: Colors.white,
                                    onPressed: () => Navigator.pop(context),
                                    icon: const Icon(Icons.arrow_back_ios_new)),
                                const SizedBox(width: 20),
                                Text(tr('اختر النمط', 'CHOOSE MODE'), style: _t(72)),
                              ]),
                              const SizedBox(height: 40),
                              const Expanded(child: _Cards()),
                            ])))))),
      ]));
}

class _Cards extends StatefulWidget {
  const _Cards();
  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  bool _ffa = false;

  Widget _card(int flex, List<Color> colors, Color line, Widget child, VoidCallback tap) => Expanded(
      flex: flex,
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: GestureDetector(
              onTap: tap,
              child: ClipPath(
                  clipper: const _Slant(),
                  child: Container(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
                          border: Border(bottom: BorderSide(color: line, width: 10))),
                      padding: const EdgeInsets.fromLTRB(40, 24, 40, 30),
                      child: child)))));

  Widget _mode(Widget art, String name) => Column(children: [
        Expanded(child: Center(child: art)),
        FittedBox(child: Text(name, style: _t(64))),
      ]);

  Widget _pair(String a, String b) => Row(children: [
        Expanded(child: Image.asset('assets/menu/$a.png')),
        Expanded(child: Image.asset('assets/menu/$b.png')),
      ]);

  Widget _action(String text, Color color, VoidCallback tap) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: SizedBox(
          width: double.infinity,
          height: 100,
          child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: color, shape: const BeveledRectangleBorder(
                  borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(20), bottomRight: Radius.circular(20)))),
              onPressed: tap,
              child: Text(text, style: _t(44)))));

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _card(
            10,
            const [Color(0xFFF2701D), Color(0xFF4A1D22)],
            const Color(0xFFFFAB3D),
            _mode(Image.asset('assets/menu/drone.png'), tr('فردي', 'SOLO')),
            () => ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(tr('قريباً', 'Coming soon'))))),
        _card(
            _ffa ? 15 : 10,
            const [Color(0xFFEA5169), Color(0xFF45202C)],
            const Color(0xFF32D17C),
            _ffa
                ? Column(children: [
                    Expanded(child: _pair('gun_a', 'gun_b')),
                    Text(tr('الكل ضد الكل', 'FREE FOR ALL'), style: _t(64)),
                    _action(tr('إنشاء غرفة', 'CREATE ROOM'), const Color(0xFF1F9D55), () => openCreate(context)),
                    _action(tr('انضم لغرفة', 'JOIN ROOM'), const Color(0xFF1B2C50), () => openJoin(context)),
                  ])
                : _mode(_pair('gun_a', 'gun_b'), tr('الكل ضد الكل', 'FREE FOR ALL')),
            () => setState(() => _ffa = !_ffa)),
        _card(
            10,
            const [Color(0xFF51477F), Color(0xFF1D1B36)],
            const Color(0xFFB79CFF),
            _mode(_pair('fox_blue', 'fox_purple'), tr('فرق', 'TEAMS')),
            () => openTeams(context)),
      ]);
}

class _Slant extends CustomClipper<Path> {
  const _Slant();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(28, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width - 28, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_Slant old) => false;
}
