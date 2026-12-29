import 'package:flutter/foundation.dart';
import 'xp.dart' as earned;

const rankNames = ['مبتدئ Beginner', 'برونزي Bronze', 'فضي Silver', 'ذهبي Gold',
  'بلاتيني Platinum', 'ماسي Diamond', 'نخبة Elite', 'فانتوم Phantom'];
const rankXp = [0, 300, 800, 1600, 3000, 5000, 8000, 12000];
const medalNames = ['أول مباراة', 'أول انتصار', 'مع الأصدقاء', '10 انتصارات',
  '50 مباراة', 'المحترف', 'PHANTOM'];
const medalNeeds = ['أكمل مباراة', 'افز بمباراة', 'العب مباراة مع أصدقائك',
  'افز 10 مرات', 'أكمل 50 مباراة', 'افز 50 مرة', 'صل إلى رتبة فانتوم'];

class Progress extends ChangeNotifier {
  int xp = 0, matches = 0, wins = 0, friends = 0;
  final medals = <int>{};
  final done = <String>[];

  int get rank => rankXp.lastIndexWhere((v) => xp >= v);
  double get toNext => rank == rankXp.length - 1
      ? 1
      : (xp - rankXp[rank]) / (rankXp[rank + 1] - rankXp[rank]);

  Future<void> load() async {
    // XP is earned by damage and kept on the phone; the other numbers come from the server
    await earned.xp.load();
    earned.xp.addListener(_earned);
    _earned();
  }

  void _earned() {
    xp = earned.xp.total;
    notifyListeners();
  }

  void sync(Map<String, dynamic>? m) {
    xp = earned.xp.total;
    matches = m?['matches'] ?? 0;
    wins = m?['wins'] ?? 0;
    friends = m?['friends'] ?? 0;
    final ok = [matches >= 1, wins >= 1, friends >= 1, wins >= 10,
      matches >= 50, wins >= 50, rank == 7];
    medals..clear()..addAll([for (var i = 0; i < ok.length; i++) if (ok[i]) i]);
    notifyListeners();
  }

}

final progress = Progress();
