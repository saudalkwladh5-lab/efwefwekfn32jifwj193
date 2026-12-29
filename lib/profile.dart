import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'xp.dart';

const weaponNames = ['PISTOL', 'SCAR'];
const dailyCap = 1000;

// player name, chosen weapon and PA coins, saved on the phone
class Profile extends ChangeNotifier {
  SharedPreferences? _s;
  String name = '';
  int _weapon = 0, coins = 0, _today = 0;
  String _day = '';

  // 0 the pistol, 1 the SCAR; chosen in the armory before a match
  int get weapon => _weapon == 1 && xp.scarUnlocked ? 1 : 0;

  Future<void> load() async {
    final s = _s ??= await SharedPreferences.getInstance();
    await xp.load();
    name = s.getString('p_user') ?? '';
    _weapon = s.getInt('p_weapon') ?? 0;
    coins = 0; // coins live on the server only
    _today = s.getInt('p_today') ?? 0;
    _day = s.getString('p_day') ?? '';
    notifyListeners();
  }

  Future<void> setName(String v) async {
    name = v;
    notifyListeners();
    await _s?.setString('p_user', v);
  }

  Future<void> pick(int i) async {
    if (i == 1 && !xp.scarUnlocked) return;
    _weapon = i;
    notifyListeners();
    await _s?.setInt('p_weapon', i);
  }

  // call on every hit: one coin per damage point, capped each day
  Future<void> addDamage(int damage) async {
    final now = DateTime.now();
    final day = '${now.year}-${now.month}-${now.day}';
    if (day != _day) {
      _day = day;
      _today = 0;
    }
    final add = max(0, min(damage, dailyCap - _today));
    _today += add;
    coins += add;
    notifyListeners();
    await _s?.setString('p_day', _day);
    await _s?.setInt('p_today', _today);
    await _s?.setInt('p_coins', coins);
  }
}

final profile = Profile();
