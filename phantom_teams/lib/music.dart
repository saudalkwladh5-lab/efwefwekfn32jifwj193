import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';

// tells the music when another screen covers the main menu
final menuRoutes = RouteObserver<PageRoute<dynamic>>();

class MenuMusic extends StatefulWidget {
  const MenuMusic({super.key, required this.child});
  final Widget child;
  @override
  State<MenuMusic> createState() => _MenuMusicState();
}

class _MenuMusicState extends State<MenuMusic> with RouteAware, WidgetsBindingObserver {
  final _player = AudioPlayer();
  bool _onMenu = true, _front = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    settings.addListener(_volume);
    settings.load();
    _play();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) menuRoutes.subscribe(this, route);
  }

  Future<void> _play() async {
    if (!_onMenu || !_front || _player.state == PlayerState.playing) return;
    try {
      if (_player.state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.setReleaseMode(ReleaseMode.loop);
        await _player.play(AssetSource('sfx/menu.mp3'), volume: settings.music * .5);
      }
    } catch (_) {
      // a browser blocks sound until the first touch, which tries again
    }
  }

  void _volume() => _player.setVolume(settings.music * .5).catchError((Object _) {});

  void _pause() => _player.pause().catchError((Object _) {});

  @override
  void didPushNext() {
    _onMenu = false;
    _pause();
  }

  @override
  void didPopNext() {
    _onMenu = true;
    _play();
  }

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
    menuRoutes.unsubscribe(this);
    settings.removeListener(_volume);
    WidgetsBinding.instance.removeObserver(this);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => _play(), child: widget.child);
}
