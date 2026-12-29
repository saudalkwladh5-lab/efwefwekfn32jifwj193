import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Experience points: one for every point of damage an opponent really lost.
// Saved on the phone the moment they are earned.
const scarXp = 5000;

class Xp extends ChangeNotifier {
  SharedPreferences? _s;
  Future<void>? _loading;
  int total = 0, lastGain = 0;
  /// the SCAR has been opened and its notice has not been shown yet
  bool announce = false;

  bool get scarUnlocked => total >= scarXp;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final s = _s = await SharedPreferences.getInstance();
    total += s.getInt('xp_total') ?? 0;
    announce = scarUnlocked && !(s.getBool('xp_scar_seen') ?? false);
    notifyListeners();
  }

  Future<void> add(int amount) async {
    if (amount <= 0) return;
    await load();
    final before = scarUnlocked;
    total += amount;
    lastGain = amount;
    if (!before && scarUnlocked) announce = true;
    notifyListeners();
    await _s?.setInt('xp_total', total);
  }

  Future<void> announced() async {
    if (!announce) return;
    announce = false;
    notifyListeners();
    await _s?.setBool('xp_scar_seen', true);
  }
}

final xp = Xp();
