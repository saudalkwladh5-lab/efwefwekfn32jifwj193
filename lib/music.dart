import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';

// tells the music when another screen covers the main menu
final menuRoutes = RouteObserver<PageRoute<dynamic>>();

// above zero while a room or a match is open
final musicHold = ValueNotifier<int>(0);

class Quiet extends StatefulWidget {
  const Quiet({super.key, required this.child});
  final Widget child;
  @override
  State<Quiet> createState() => _QuietState();
}

class _QuietState extends State<Quiet> {
  @override
  void initState() {
    super.initState();
    musicHold.value++;
  }

  @override
  void dispose() {
    musicHold.value--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class MenuMusic extends StatefulWidget {
  const MenuMusic({super.key, required this.child});
  final Widget child;
  @override
  State<MenuMusic> createState() => _MenuMusicState();
}

class _MenuMusicState extends State<MenuMusic> with WidgetsBindingObserver {
  final _player = AudioPlayer();
  bool _front = true;
  double get _level => settings.music * .25;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    settings.addListener(_volume);
    musicHold.addListener(_held);
    settings.load();
    _play();
  }

  Future<void> _play() async {
    if (musicHold.value > 0 || !_front || _player.state == PlayerState.playing) return;
    try {
      if (_player.state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.setReleaseMode(ReleaseMode.loop);
        await _player.play(AssetSource('sfx/menu.mp3'), volume: _level);
      }
    } catch (_) {
      // a browser blocks sound until the first touch, which tries again
    }
  }

  void _volume() => _player.setVolume(_level).catchError((Object _) {});

  void _pause() => _player.pause().catchError((Object _) {});

  void _held() => musicHold.value > 0 ? _pause() : _play();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _front = state == AppLifecycleState.resumed;
    if (_front) {
      _play();
    } else {
      _pause();
    }
  }

  @override
  void dispose() {
    musicHold.removeListener(_held);
    settings.removeListener(_volume);
    WidgetsBinding.instance.removeObserver(this);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => _play(), child: widget.child);
}
