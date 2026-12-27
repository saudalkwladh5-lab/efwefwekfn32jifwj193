import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'progress.dart';

const weaponNames = ['PISTOL', 'SCAR', 'SMG', 'M4A1', 'AK-47'];
const dailyCap = 1000;

// player name, chosen weapon and PA coins, saved on the phone
class Profile extends ChangeNotifier {
  SharedPreferences? _s;
  String name = '';
  int _weapon = 0, coins = 0, _today = 0;
  String _day = '';

  // one new weapon with every rank
  bool unlocked(int i) => progress.rank >= i;
  int get weapon => unlocked(_weapon) ? _weapon : 0;

  Future<void> load() async {
    final s = _s ??= await SharedPreferences.getInstance();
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
    if (!unlocked(i)) return;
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
