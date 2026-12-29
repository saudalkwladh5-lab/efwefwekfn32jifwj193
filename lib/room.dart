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

class _RoomScreenState extends State<RoomScreen> with SingleTickerProviderStateMixin {
  // the light of the start button breathes while the room is full
  late final AnimationController pulse;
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
  // who creates a room picks 2 or 3 players first; null until then
  int? chosen;

  bool get hasHost => players.any((p) => p['host'] == true);
  int get size => widget.host
      ? chosen ?? widget.size
      : players.where((p) => p['host'] == true).map((p) => p['size'] as int).firstOrNull ?? 3;

  @override
  void initState() {
    super.initState();
    // made here, not on first use: a room that never fills still disposes it
    pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    // a guest joins at once, the host after picking the size
    if (!widget.host) connect();
  }

  void pick(int count) {
    if (chosen != null) return;
    setState(() => chosen = count);
    connect();
  }

  // the picture with the two cards: 2 PLAYERS and 3 PLAYERS
  Widget picker() => Scaffold(
      backgroundColor: const Color(0xFF070E26),
      body: Center(
          child: FittedBox(
              child: SizedBox(
                  width: 1672,
                  height: 941,
                  child: Stack(children: [
                    Positioned.fill(child: Image.asset('assets/ui/pick.jpg', fit: BoxFit.fill)),
                    button(const Rect.fromLTRB(175, 298, 783, 658), () => pick(2)),
                    button(const Rect.fromLTRB(889, 298, 1498, 658), () => pick(3)),
                    Positioned(
                        left: 40,
                        top: 30,
                        child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.pop(context),
                            child: const Padding(
                                padding: EdgeInsets.all(20),
                                child: Icon(Icons.arrow_back_ios_new,
                                    color: Colors.white, size: 64)))),
                  ])))));

  void connect() {
    final room = Supabase.instance.client.channel('room:${widget.code}',
        opts: const RealtimeChannelConfig(self: true));
    channel = room;
    room
        .onPresenceSync((_) => sync())
        .onBroadcast(event: 'start', callback: (_) => play())
        .onBroadcast(event: 'hit', callback: (m) => link.receive('hit', m))
        .onBroadcast(event: 'took', callback: (m) => link.receive('took', m))
        .onBroadcast(event: 'out', callback: (m) => link.receive('out', m))
        .subscribe((status, error) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await room.track({
          'id': id,
          'name': profile.name.isEmpty ? 'PLAYER' : profile.name,
          'host': widget.host,
          'size': size,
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
    // still looking at the last results: tell the others not to wait for this phone
    if (playing) {
      Future.delayed(const Duration(seconds: 2), () {
        channel?.sendBroadcastMessage(event: 'out', payload: {'from': id});
      });
    }
    if (!mounted || playing || problem != null) return;
    playing = true;
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TestMatch(link: link)));
    playing = false;
  }

  @override
  void dispose() {
    pulse.dispose();
    wait?.cancel();
    leave();
    super.dispose();
  }

  Widget line(String text, double size, [Color color = Colors.white]) => FittedBox(
      fit: BoxFit.scaleDown, child: Text(text, textAlign: TextAlign.center, style: style(size, color)));

  TextStyle style(double size, Color color) => TextStyle(
      color: color,
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontStyle: FontStyle.italic,
      decoration: TextDecoration.none,
      shadows: const [Shadow(color: Colors.black, blurRadius: 8)]);

  Widget at(Rect place, Widget child) =>
      Positioned.fromRect(rect: place, child: Center(child: child));

  Widget button(Rect place, VoidCallback onTap) => Positioned.fromRect(
      rect: place, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap));

  // the name in the top box: gold with a small crown for who made the room
  Widget name(Map<String, dynamic> player) {
    final owner = player['host'] == true;
    return FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
          if (owner) ...const [
            CustomPaint(size: Size(42, 30), painter: _Crown()),
            SizedBox(width: 12),
          ],
          Text('${player['name']}',
              style: style(34, owner ? const Color(0xFFFFC83D) : Colors.white)),
        ]));
  }

  // the code, the players and the start button, written on the picture
  List<Widget> room(_Layout l) {
    final full = hasHost && players.length >= size;
    final spot = l.startArt;
    return [
      at(l.code, line(widget.code, 46)),
      button(l.copy, () => Clipboard.setData(ClipboardData(text: widget.code))),
      at(l.count, line('$size/${players.length}', 34)),
      for (var i = 0; i < min(players.length, l.names.length); i++) ...[
        // the name, and under it the chosen weapon lying flat
        at(l.names[i].deflate(6), name(players[i])),
        Positioned.fromRect(
            rect: l.weapons[i],
            child: Image.asset('assets/ui/room_w${players[i]['weapon'] == 1 ? 2 : 1}.png',
                fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
      ],
      // the picture shows a dull button: golden and glowing only when the room is full
      if (full) ...[
        Positioned.fromRect(
            rect: spot.inflate(48),
            child: IgnorePointer(
                child: FadeTransition(
                    opacity: Tween<double>(begin: .2, end: .85).animate(pulse),
                    child: Image.asset('assets/ui/glow${l.seats}.png', fit: BoxFit.fill)))),
        Positioned.fromRect(
            rect: spot,
            child: IgnorePointer(
                child: Image.asset('assets/ui/start${l.seats}.png', fit: BoxFit.fill))),
        if (widget.host)
          button(spot, () => channel?.sendBroadcastMessage(event: 'start', payload: {})),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.host && chosen == null) return picker();
    final l = size <= 2 ? _two : _three;
    // a guest does not know the size of the room until the host is seen
    final ready = joined && (widget.host || hasHost);
    return Scaffold(
        backgroundColor: const Color(0xFF070E26),
        body: Center(
            child: FittedBox(
                child: SizedBox(
                    width: l.picture.width,
                    height: l.picture.height,
                    child: Stack(children: [
                      Positioned.fill(
                          child: Image.asset('assets/ui/room${l.seats}.jpg', fit: BoxFit.fill)),
                      if (problem != null)
                        at(
                            Rect.fromLTWH(237, 300, l.picture.width - 474, 240),
                            ColoredBox(
                                color: const Color(0xF2090C2A),
                                child: Center(
                                    child: line(problem!, 54, const Color(0xFFFF6060)))))
                      else if (ready)
                        ...room(l)
                      else
                        const Center(child: CircularProgressIndicator()),
                      // the arrow drawn in the picture
                      button(l.back, () => Navigator.pop(context)),
                    ])))));
  }
}

// the small crown of the room owner
class _Crown extends CustomPainter {
  const _Crown();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shape = Path()
      ..moveTo(w * .12, h * .8)
      ..lineTo(w * .04, h * .2)
      ..lineTo(w * .3, h * .48)
      ..lineTo(w * .5, h * .04)
      ..lineTo(w * .7, h * .48)
      ..lineTo(w * .96, h * .2)
      ..lineTo(w * .88, h * .8)
      ..close();
    final band = Rect.fromLTRB(w * .12, h * .86, w * .88, h);
    final gold = Paint()
      ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF1A8), Color(0xFFFFB62E), Color(0xFFE08600)]).createShader(Offset.zero & s);
    canvas.drawPath(
        shape,
        Paint()
          ..color = const Color(0xAAFFB62E)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawPath(shape, gold);
    canvas.drawRect(band, gold);
    for (final tip in const [Offset(.04, .2), Offset(.5, .04), Offset(.96, .2)]) {
      canvas.drawCircle(Offset(w * tip.dx, h * tip.dy), h * .09, gold);
    }
  }

  @override
  bool shouldRepaint(_Crown old) => false;
}

// where things are on each picture, in its own pixels
class _Layout {
  const _Layout(this.seats, this.picture, this.back, this.code, this.copy, this.count,
      this.names, this.weapons, this.startArt);
  final int seats;
  final Size picture;
  final Rect back, code, copy, count, startArt;
  final List<Rect> names, weapons;
}

const _three = _Layout(
    3,
    Size(1774, 887),
    Rect.fromLTRB(40, 25, 185, 110),
    Rect.fromLTRB(228, 40, 438, 95),
    Rect.fromLTRB(440, 30, 535, 105),
    Rect.fromLTRB(1600, 42, 1712, 92),
    [
      Rect.fromLTRB(225, 222, 596, 276),
      Rect.fromLTRB(710, 222, 1070, 276),
      Rect.fromLTRB(1187, 222, 1554, 276),
    ],
    [
      Rect.fromLTRB(222, 315, 598, 555),
      Rect.fromLTRB(702, 315, 1078, 555),
      Rect.fromLTRB(1182, 315, 1558, 555),
    ],
    Rect.fromLTRB(1215, 690, 1774, 875));

const _two = _Layout(
    2,
    Size(1859, 846),
    Rect.fromLTRB(90, 25, 195, 110),
    Rect.fromLTRB(245, 40, 458, 95),
    Rect.fromLTRB(460, 30, 560, 105),
    Rect.fromLTRB(1660, 42, 1772, 92),
    [
      Rect.fromLTRB(431, 229, 841, 290),
      Rect.fromLTRB(1016, 229, 1420, 290),
    ],
    [
      Rect.fromLTRB(436, 330, 836, 575),
      Rect.fromLTRB(1018, 330, 1418, 575),
    ],
    Rect.fromLTRB(1290, 690, 1859, 835));
