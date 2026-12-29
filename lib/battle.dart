// The rules of one match between phones: who is still in, what was dealt, and who won.
// No Flutter here, so it can be tested alone. The last player alive wins.

class Battle {
  Battle(Iterable<String> opponents) : opponents = Set.of(opponents);
  final Set<String> opponents, out = {};
  bool? won; // null while the match is running; decided once
  int damage = 0; // really taken from opponents in this match
  int _number = 0;
  final _sent = <int, ({String to, int amount})>{};
  final _taken = <String>{};

  /// a number for a hit about to be sent, so its answer can be counted once
  int hit(String to, int amount) {
    _sent[++_number] = (to: to, amount: amount);
    return _number;
  }

  /// the victim's answer. Returns what it is worth: nothing for an unknown or
  /// repeated answer, and never more than was sent.
  int confirmed(String from, Object? number, int amount) {
    final sent = _sent[number];
    if (sent == null || sent.to != from) return 0;
    _sent.remove(number);
    final real = amount.clamp(0, sent.amount);
    damage += real;
    return real;
  }

  /// true the first time a hit arrives, false when it is repeated
  bool fresh(String from, Object? number) => number == null || _taken.add('$from:$number');

  void died() => won ??= false;

  void left(String id) {
    if (!opponents.contains(id)) return;
    out.add(id);
    if (opponents.isNotEmpty && out.length == opponents.length) won ??= true;
  }
}
