import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'app.dart' show Neon, neon;
import 'progress.dart';

const colors = [Color(0xFF9E9E9E), Color(0xFFCD7F32), Color(0xFFD5DCE6),
  Color(0xFFFFC83D), Color(0xFF6FE3D6), Color(0xFF5AB8FF),
  Color(0xFFFF4D8D), Color(0xFF79D5B1)];
const icons = [Icons.flag, Icons.emoji_events, Icons.groups,
  Icons.military_tech, Icons.sports_score, Icons.workspace_premium,
  Icons.auto_awesome];

Widget badge(int i, double size) => i == 7
    ? Image.asset('assets/rank.png', width: size, height: size)
    : CustomPaint(size: Size.square(size), painter: Badge(i));

class Badge extends CustomPainter {
  Badge(this.i);
  final int i;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shield = Path()
      ..addPolygon([Offset(w * .5, 0), Offset(w * .95, h * .2),
        Offset(w * .85, h * .72), Offset(w * .5, h),
        Offset(w * .15, h * .72), Offset(w * .05, h * .2)], true);
    canvas.drawPath(
        shield,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [colors[i], const Color(0xFF245C49)])
              .createShader(Offset.zero & s));
    canvas.drawPath(shield,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = colors[i]);
    final points = i + 3;
    canvas.drawPath(
        Path()
          ..addPolygon([
            for (var k = 0; k < points * 2; k++)
              Offset(w / 2, h * .46) +
                  Offset(sin(k * pi / points), -cos(k * pi / points)) *
                      (k.isEven ? w * .28 : w * .13)
          ], true),
        Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(Badge old) => old.i != i;
}

class ProfileCard extends StatelessWidget {
  const ProfileCard({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Neon(
        onTap: onTap,
        child: ListenableBuilder(
          listenable: progress,
          builder: (_, __) => Padding(
            padding: const EdgeInsets.all(12),
            child: Row(textDirection: TextDirection.ltr, children: [
              const Icon(Icons.person, size: 70),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('hzam12l',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
                      Text(rankNames[progress.rank],
                          style: TextStyle(
                              fontSize: 17, color: colors[progress.rank])),
                      LinearProgressIndicator(
                          value: progress.toNext,
                          minHeight: 8,
                          color: neon,
                          backgroundColor: Color(0xFFBDEBD8)),
                    ]),
              ),
              const SizedBox(width: 12),
              badge(progress.rank, 70),
            ]),
          ),
        ),
      );
}

class RanksPage extends StatelessWidget {
  const RanksPage({super.key, this.medals = false});
  final bool medals;

  Widget card(Widget icon, String title, String info, bool on) => Container(
        margin: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? neon : Color(0xFFBDEBD8), width: 2),
          boxShadow: [if (on) const BoxShadow(color: neon, blurRadius: 14)],
        ),
        child: ListTile(leading: icon, title: Text(title), subtitle: Text(info)),
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        initialIndex: medals ? 1 : 0,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: Color(0xFFE9F8F1),
            appBar: AppBar(
                backgroundColor: Color(0xFFE9F8F1),
                title: Text('نقاطك: ${progress.xp}'),
                bottom: const TabBar(
                    tabs: [Tab(text: 'الرتب'), Tab(text: 'الميداليات')])),
            body: TabBarView(children: [
              ListView(children: [
                const Text('الخسارة 50 نقطة، والفوز 150 نقطة',
                    textAlign: TextAlign.center),
                for (var i = 0; i < rankNames.length; i++)
                  card(badge(i, 48), rankNames[i], '${rankXp[i]} نقطة',
                      i == progress.rank),
              ]),
              ListView(children: [
                for (var i = 0; i < medalNames.length; i++)
                  card(
                      Icon(icons[i], size: 40,
                          color: progress.medals.contains(i)
                              ? colors[i + 1]
                              : Color(0xFFBDEBD8)),
                      medalNames[i],
                      medalNeeds[i],
                      progress.medals.contains(i)),
              ]),
            ]),
          ),
        ),
      );
}

// call this when a real match ends
Future<void> finishMatch(BuildContext context, String id,
    {required bool won, bool withFriends = false}) async {
  final news =
      await progress.record(id, won: won, withFriends: withFriends);
  if (news.isEmpty || !context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'close',
    transitionDuration: const Duration(milliseconds: 600),
    pageBuilder: (_, __, ___) => AlertDialog(
        backgroundColor: const Color(0xFFFFFFFF),
        icon: badge(progress.rank, 100),
        title: Text(news.join('\n'), textDirection: TextDirection.rtl)),
    transitionBuilder: (_, a, __, child) => ScaleTransition(
        scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
        child: child),
  );
}

class Faq extends StatelessWidget {
  const Faq(this.q, this.a, {super.key});
  final String q, a;

  @override
  Widget build(BuildContext context) => ExpansionTile(
      title: Text(q),
      children: [Padding(padding: const EdgeInsets.all(12), child: Text(a))]);
}

const extraFaq = <Widget>[
  Faq('هل أحتاج إلى الإنترنت للعب؟',
      'تحتاج إلى اتصال بالإنترنت للعب مع أصدقائك في طور اللعب الجماعي. أما اللعب ضد الدرون، فيمكن أن يعمل دون إنترنت إذا كانت نسخة اللعبة تدعم ذلك.'),
  Faq('لماذا تحتاج اللعبة إلى الكاميرا؟',
      'تحتاج اللعبة إلى الكاميرا عند استخدام ميزات الواقع المعزز (AR)، حتى تتمكن من عرض عناصر اللعبة ودمجها مع البيئة المحيطة بك. ولا يتم تشغيل الكاميرا إلا بعد منح الإذن واستخدام الميزة التي تحتاج إليها.'),
  Faq('هل اللعبة مجانية؟',
      'نعم، اللعبة مجانية للعب. إذا تمت إضافة أي مشتريات اختيارية داخل اللعبة مستقبلاً، فسيتم توضيح أسعارها قبل الشراء، ولن تكون ضرورية للاستمتاع باللعب الأساسي.'),
];

