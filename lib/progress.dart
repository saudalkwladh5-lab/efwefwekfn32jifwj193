import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    final text = (await SharedPreferences.getInstance()).getString('progress');
    if (text == null) return;
    final m = jsonDecode(text) as Map<String, dynamic>;
    xp = m['xp'] as int;
    matches = m['matches'] as int;
    wins = m['wins'] as int;
    friends = m['friends'] as int;
    medals.addAll(List<int>.from(m['medals'] as List));
    done.addAll(List<String>.from(m['done'] as List));
    notifyListeners();
  }

  // the same match id is never counted twice
  Future<List<String>> record(String id,
      {required bool won, bool withFriends = false}) async {
    if (done.contains(id)) return [];
    done.add(id);
    if (done.length > 100) done.removeAt(0);
    final before = rank;
    matches++;
    if (won) wins++;
    if (withFriends) friends++;
    xp += won ? 150 : 50;
    final ok = [matches >= 1, wins >= 1, friends >= 1, wins >= 10,
      matches >= 50, wins >= 50, rank == 7];
    final news = <String>[if (rank > before) 'رتبة جديدة: ${rankNames[rank]}'];
    for (var i = 0; i < ok.length; i++) {
      if (ok[i] && medals.add(i)) news.add('ميدالية: ${medalNames[i]}');
    }
    await (await SharedPreferences.getInstance()).setString(
        'progress',
        jsonEncode({'xp': xp, 'matches': matches, 'wins': wins,
          'friends': friends, 'medals': medals.toList(), 'done': done}));
    notifyListeners();
    return news;
  }
}

final progress = Progress();
