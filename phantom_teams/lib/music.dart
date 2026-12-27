import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'settings.dart';

// Keeps menu music active across ordinary menu pages.
final menuRoutes = RouteObserver<PageRoute<dynamic>>();

// Set only while the actual game room/match is on screen.
bool roomMusicPaused = false;
Future<void> Function(bool paused)? _musicRoomControl;

void setRoomMusicPaused(bool paused) {
  roomMusicPaused = paused;
  final control = _musicRoomControl;
  if (control != null) {
    unawaited(control(paused));
  }
}

class MenuMusic extends StatefulWidget {
  const MenuMusic({super.key, required this.child});

  final Widget child;

  @override
  State<MenuMusic> createState() => _MenuMusicState();
}

class _MenuMusicState extends State<MenuMusic>
    with RouteAware, WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();
  bool _onMenu = true;
  bool _front = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    settings.addListener(_volume);
    settings.load();

    _musicRoomControl = (paused) async {
      if (paused) {
        _onMenu = false;
        await _pause();
      } else {
        _onMenu = true;
        await _play();
      }
    };

    unawaited(_play());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic>) {
      menuRoutes.subscribe(this, route);
    }
  }

  Future<void> _play() async {
    if (!_onMenu || !_front || _player.state == PlayerState.playing) {
      return;
    }

    try {
      if (_player.state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.setReleaseMode(ReleaseMode.loop);
        await _player.play(
          AssetSource('sfx/menu.mp3'),
          volume: settings.music * .5,
        );
      }
    } catch (_) {
      // Audio may be blocked until the first user interaction.
    }
  }

  void _volume() {
    unawaited(_player.setVolume(settings.music * .5).catchError((Object _) {}));
  }

  Future<void> _pause() async {
    try {
      await _player.pause();
    } catch (_) {
      // The player may already be disposed.
    }
  }

  @override
  void didPushNext() {
    if (roomMusicPaused) {
      _onMenu = false;
      unawaited(_pause());
    }
  }

  @override
  void didPopNext() {
    if (!roomMusicPaused) {
      _onMenu = true;
      unawaited(_play());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _front = state == AppLifecycleState.resumed;
    if (_front) {
      unawaited(_play());
    } else {
      unawaited(_pause());
    }
  }

  @override
  void dispose() {
    _musicRoomControl = null;
    menuRoutes.unsubscribe(this);
    settings.removeListener(_volume);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => unawaited(_play()),
      child: widget.child,
    );
  }
}
