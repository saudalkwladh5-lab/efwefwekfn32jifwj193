import 'dart:async';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'link.dart';
import 'match.dart';
import 'profile.dart';
import 'settings.dart';

// A room links up to 3 phones by its code, through Supabase Realtime (nothing is stored).
class RoomScreen extends StatefulWidget {
  const RoomScreen(this.code, {super.key, this.host = false, this.size = 3});
  final String code;
  final bool host;
  final int size;
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  final id = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';
  RealtimeChannel? channel;
  late final link = MatchLink(
      id,
      () => {
            for (final p in players)
              if (p['id'] != id) p['id'] as String: p['name'] as String
          },
      (event, data) => channel?.sendBroadcastMessage(event: event, payload: data));
  List<Map<String, dynamic>> players = [];
  String? problem;
  bool joined = false, playing = false;
  Timer? wait;

  bool get hasHost => players.any((p) => p['host'] == true);
  int get size => widget.host
      ? widget.size
      : players.where((p) => p['host'] == true).map((p) => p['size'] as int).firstOrNull ?? 3;

  @override
  void initState() {
    super.initState();
    connect();
  }

  void connect() {
    final room = Supabase.instance.client.channel('room:${widget.code}',
        opts: const RealtimeChannelConfig(self: true));
    channel = room;
    room
        .onPresenceSync((_) => sync())
        .onBroadcast(event: 'start', callback: (_) => play())
        .onBroadcast(event: 'hit', callback: (m) => link.receive('hit', m))
        .onBroadcast(event: 'took', callback: (m) => link.receive('took', m))
        .subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await room.track({
          'id': id,
          'name': profile.name.isEmpty ? 'PLAYER' : profile.name,
          'host': widget.host,
          'size': widget.size,
          'weapon': profile.weapon,
          'at': DateTime.now().millisecondsSinceEpoch,
        });
        if (mounted) setState(() => joined = true);
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        fail(tr('تعذر الاتصال. تأكد من الإنترنت', 'Could not connect. Check the internet'));
      }
    });
    // a guest who finds no host has typed a wrong or closed code
    wait = Timer(const Duration(seconds: 8), () {
      if (!widget.host && !hasHost) {
        fail(tr('لا توجد غرفة بهذا الرمز', 'No room has this code'));
      }
    });
  }

  void sync() {
    final room = channel;
    if (room == null || !mounted) return;
    final list = [
      for (final state in room.presenceState())
        for (final presence in state.presences) Map<String, dynamic>.from(presence.payload)
    ];
    // the host first, then by the time of joining
    list.sort((a, b) => a['host'] == true
        ? -1
        : b['host'] == true
            ? 1
            : (a['at'] as int).compareTo(b['at'] as int));
    setState(() => players = list);
    if (hasHost && list.indexWhere((p) => p['id'] == id) >= size) {
      fail(tr('الغرفة ممتلئة', 'The room is full'));
    }
  }

  void fail(String why) {
    if (!mounted || problem != null) return;
    leave();
    setState(() => problem = why);
  }

  void leave() {
    final room = channel;
    channel = null;
    if (room != null) Supabase.instance.client.removeChannel(room);
  }

  Future<void> play() async {
    if (!mounted || playing || problem != null) return;
    playing = true;
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TestMatch(link: link)));
    playing = false;
  }

  @override
  void dispose() {
    wait?.cancel();
    leave();
    super.dispose();
  }

  Widget line(String text, double size, [Color color = Colors.white]) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(
              color: color,
              fontSize: size,
              fontWeight: FontWeight.w900,
              decoration: TextDecoration.none,
              shadows: const [Shadow(color: Colors.black, blurRadius: 8)])));

  // a place on the 1672 x 941 picture
  Widget at(double left, double top, double width, double height, Widget child) =>
      Positioned(left: left, top: top, width: width, height: height, child: Center(child: child));

  // the picture of the waiting room, with the code and the names written on it
  List<Widget> room() => [
        at(556, 40, 560, 84, line(tr('غرفة الانتظار', 'WAITING ROOM'), 50)),
        at(486, 176, 700, 46, line(tr('رمز الغرفة', 'ROOM CODE'), 30, Colors.white70)),
        at(
            486,
            222,
            700,
            104,
            GestureDetector(
                onTap: () => Clipboard.setData(ClipboardData(text: widget.code)),
                child: line(widget.code, 82, const Color(0xFF27D9FF)))),
        for (var i = 0; i < 3; i++) ...[
          // the weapon each player chose, and the name: gold for who made the room
          if (i < players.length)
            at(
                176 + i * 470,
                388,
                380,
                206,
                Image.asset('assets/weapons/w${players[i]['weapon'] == 1 ? 2 : 1}.png',
                    fit: BoxFit.contain)),
          at(
              176 + i * 470,
              612,
              380,
              76,
              i < players.length
                  ? line('${players[i]['name']}${players[i]['host'] == true ? '  ★' : ''}', 46,
                      players[i]['host'] == true ? const Color(0xFFFFB62E) : Colors.white)
                  : line(i < size ? tr('بانتظار لاعب', 'Waiting for a player') : '—', 32,
                      Colors.white38)),
        ],
        if (!joined) at(786, 720, 100, 60, const CircularProgressIndicator())
        else at(636, 722, 400, 54, line('${players.length} / $size', 38, Colors.white70)),
        at(
            536,
            790,
            600,
            108,
            widget.host
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: players.length < 2
                        ? null
                        : () => channel?.sendBroadcastMessage(event: 'start', payload: {}),
                    child: SizedBox.expand(
                        child: Center(
                            child: line(tr('ابدأ المباراة', 'Start match'), 48,
                                players.length < 2 ? Colors.white38 : Colors.white))))
                : line(tr('بانتظار صاحب الغرفة', 'Waiting for the host'), 40)),
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF070E26),
      body: Center(
          child: FittedBox(
              child: SizedBox(
                  width: 1672,
                  height: 941,
                  child: Stack(children: [
                    Positioned.fill(child: Image.asset('assets/ui/room.jpg', fit: BoxFit.fill)),
                    if (problem != null)
                      at(236, 400, 1200, 260,
                          ColoredBox(
                              color: const Color(0xF2090C2A),
                              child: Center(child: line(problem!, 54, const Color(0xFFFF6060)))))
                    else
                      ...room(),
                    // the cross drawn in the picture
                    at(
                        1510,
                        24,
                        134,
                        116,
                        GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.pop(context),
                            child: const SizedBox.expand())),
                  ])))));
}
