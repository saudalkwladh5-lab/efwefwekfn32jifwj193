import 'package:material_ui/material_ui.dart';
import 'progress.dart';
import 'menu_live.dart';
import 'lobby.dart';
import 'geo.dart';
import 'settings.dart';
import 'music.dart';
import 'account.dart';

const _gold = Color(0xFFFFB62E), _teal = Color(0xFF27D9C3);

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
    void rewards() => _go(context, const Rewards());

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
                                      create: () => openCreate(context))),
                                  tap(1137, 262, 1620, 704, () => openTeams(context)),
                                ]))))))) ;
  }
}

