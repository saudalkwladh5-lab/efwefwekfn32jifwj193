import 'package:material_ui/material_ui.dart';
import 'progress.dart';
import 'menu_live.dart';
import 'lobby.dart';
import 'settings.dart';
import 'music.dart';
import 'account.dart';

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
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('إغلاق', 'Close')))]));

void _soon(BuildContext c, String title) => _say(c, title, Text(tr('قريباً', 'Coming soon')));

const _medalEn = ['First match', 'First win', 'With friends', '10 wins', '50 matches', 'Pro', 'PHANTOM'];
const _needEn = ['Finish a match', 'Win a match', 'Play a match with friends', 'Win 10 times',
  'Finish 50 matches', 'Win 50 times', 'Reach Phantom rank'];
// rank names are stored as "Arabic English"
String _rank(int i) => tr(rankNames[i].split(' ').first, rankNames[i].split(' ').last);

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
    Widget nav(String name, String label, IconData icon, VoidCallback tap) => GestureDetector(
        onTap: tap,
        behavior: HitTestBehavior.opaque,
        child: Container(
            width: 140,
            decoration: BoxDecoration(
                color: tab == name ? const Color(0x662E8BFF) : null,
                border: Border(bottom: BorderSide(width: 5, color: tab == name ? _blue : Colors.transparent))),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.white, size: 34),
              FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: _t(18)))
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
                                    nav('HOME', tr('الرئيسية', 'HOME'), Icons.home, home),
                                    nav('ARMORY', tr('الأسلحة', 'ARMORY'), Icons.construction, () => _go(context, const Armory())),
                                    nav('RANKINGS', tr('الترتيب', 'RANKINGS'), Icons.emoji_events, () => _soon(context, tr('الترتيب', 'RANKINGS'))),
                                    nav('REWARDS', tr('الجوائز', 'REWARDS'), Icons.card_giftcard, rewards),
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
                            listenable: Listenable.merge([progress, settings]),
                            builder: (_, __) => Stack(children: [
                                  const Positioned.fill(child: MenuLive()),
                                  at(1364, 30, 1546, 95, GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _go(context, const AccountScreen()),
                                      child: const CoinPill())),
                                  value(1380, 810, 1636, 877, const Color(0xFF182748), SizedBox(width: 250, child: Column(children: [
                                    Text('${tr('المستوى', 'Level')} ${progress.rank + 1}  •  ${progress.xp} XP', style: _t(22)),
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(value: progress.toNext, minHeight: 18, color: _teal),
                                  ]))),
                                  tap(710, 0, 865, 117, () => _go(context, const Armory())),
                                  tap(875, 0, 1025, 117, () => _soon(context, tr('الترتيب', 'RANKINGS'))),
                                  tap(1045, 0, 1200, 117, rewards),
                                  tap(0, 772, 532, 898, rewards),
                                  at(1573, 27, 1642, 95, const GearButton()),
                                  tap(20, 245, 545, 693, () => _go(context, Quiet(child: Builder(builder: solo)))),
                                  at(520, 261, 1101, 730, FfaMenu(
                                      join: () => openJoin(context),
                                      create: () => _rooms(context, tr('إنشاء غرفة', 'CREATE ROOM'), {
                                            tr('الكل ضد الكل', 'FREE FOR ALL'): [
                                              tr('1 ضد 1', '1 vs 1'),
                                              for (var i = 3; i <= 6; i++) tr('$i لاعبين', '$i players')
                                            ]
                                          }))),
                                  tap(1137, 262, 1620, 704, () => openTeams(context)),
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
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: settings,
      builder: (_, __) => _Screen('REWARDS', [
        Positioned(left: 90, right: 90, top: 115, bottom: 20, child: ListenableBuilder(
            listenable: progress,
            builder: (_, __) => ListView(children: [
                  Text('${_rank(progress.rank)}   •   ${tr('المستوى', 'Level')} ${progress.rank + 1}   •   ${progress.xp} XP', style: _t(32, _gold)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: progress.toNext, minHeight: 16, color: _teal),
                  Text('${tr('المباريات', 'Matches')} ${progress.matches}   •   ${tr('الانتصارات', 'Wins')} ${progress.wins}', style: _t(20)),
                  const SizedBox(height: 14),
                  Text(tr('الميداليات', 'Medals'), style: _t(26)),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (var i = 0; i < medalNames.length; i++)
                      Chip(
                          avatar: Icon(progress.medals.contains(i) ? Icons.military_tech : Icons.lock),
                          label: Text('${tr(medalNames[i], _medalEn[i])}: ${tr(medalNeeds[i], _needEn[i])}')),
                  ]),
                  const SizedBox(height: 14),
                  Text(tr('الرتب', 'Ranks'), style: _t(26)),
                  for (var i = 0; i < rankNames.length; i++)
                    Text('${i <= progress.rank ? '★' : '☆'}  ${_rank(i)}  —  ${rankXp[i]} XP',
                        style: _t(20, i <= progress.rank ? _gold : Colors.white70)),
                ]))),
      ]));
}
