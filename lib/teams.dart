// Who is in which team. No Flutter here, so it can be tested alone.

/// team number (0 blue, 1 violet) of every player. [players] are in joining order.
/// A chosen team is kept while it has room; the others fill blue, then violet.
Map<String, int> assignTeams(List<Map<String, dynamic>> players, List<int> sizes) {
  final result = <String, int>{}, count = [0, 0];
  for (final p in players) {
    final t = p['team'];
    if (t is int && count[t] < sizes[t]) {
      result[p['id'] as String] = t;
      count[t]++;
    }
  }
  for (final p in players) {
    final id = p['id'] as String;
    if (result.containsKey(id)) continue;
    final t = count[0] < sizes[0] ? 0 : 1;
    result[id] = t;
    count[t]++;
  }
  return result;
}
