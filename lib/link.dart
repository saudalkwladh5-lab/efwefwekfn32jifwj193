/// What a match needs from the waiting room: who else is in it, and messages between phones.
class MatchLink {
  MatchLink(this.me, this.opponents, this.send);
  final String me;
  final Map<String, String> Function() opponents; // id -> name
  Map<String, String> Function() mates = () => {}; // the same team
  final void Function(String event, Map<String, dynamic> data) send;
  void Function(String event, Map<String, dynamic> data)? listener;

  void receive(String event, Map<String, dynamic> message) {
    final data = message['payload'];
    listener?.call(event, data is Map ? Map<String, dynamic>.from(data) : message);
  }
}
