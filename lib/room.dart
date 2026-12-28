import 'dart:async';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
        .subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await room.track({
          'id': id,
          'name': profile.name.isEmpty ? 'PLAYER' : profile.name,
          'host': widget.host,
          'size': widget.size,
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
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TestMatch()));
    playing = false;
  }

  @override
  void dispose() {
    wait?.cancel();
    leave();
    super.dispose();
  }

  Widget line(String text, double size, [Color color = Colors.white]) => Text(text,
      textAlign: TextAlign.center,
      style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: FontWeight.w900,
          decoration: TextDecoration.none));

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF070E26),
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (problem != null)
          line(problem!, 22, const Color(0xFFFF6060))
        else ...[
          line(tr('رمز الغرفة', 'ROOM CODE'), 15, Colors.white70),
          GestureDetector(
              onTap: () => Clipboard.setData(ClipboardData(text: widget.code)),
              child: line(widget.code, 36, const Color(0xFF27D9FF))),
          const SizedBox(height: 10),
          if (!joined) const CircularProgressIndicator(),
          for (final p in players)
            line('${p['name']}${p['host'] == true ? '  ★' : ''}', 20),
          const SizedBox(height: 10),
          line('${players.length} / $size', 15, Colors.white70),
          const SizedBox(height: 10),
          if (widget.host)
            FilledButton(
                onPressed: players.length < 2
                    ? null
                    : () => channel?.sendBroadcastMessage(event: 'start', payload: {}),
                child: Text(tr('ابدأ المباراة', 'Start match')))
          else
            line(tr('بانتظار صاحب الغرفة', 'Waiting for the host'), 15),
        ],
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(tr('خروج', 'Exit'))),
      ])))));
}
