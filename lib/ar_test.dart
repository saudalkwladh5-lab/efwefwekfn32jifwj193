import 'dart:async';
import 'dart:math';
import 'package:ar_flutter_plugin_plus/ar_flutter_plugin_plus.dart';
import 'package:ar_flutter_plugin_plus/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin_plus/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin_plus/datatypes/node_types.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin_plus/models/ar_anchor.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:ar_flutter_plugin_plus/models/ar_node.dart';
import 'package:ar_flutter_plugin_plus/widgets/ar_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;
import 'aim.dart';
import 'fallback.dart';
import 'hud.dart';
import 'menu.dart';
import 'music.dart';
import 'progress.dart';
import 'settings.dart';
import 'weapon.dart';
import 'account.dart';
import 'update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await progress.load();
  await initAccount();
  refreshCoins();
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      navigatorObservers: [menuRoutes],
      builder: (_, child) => UpdateGate(child: child!),
      home: MenuMusic(child: Home(
          solo: (context) => Stack(children: [
                const Gate(),
                const Positioned.fill(child: MatchHud()),
              ])))));
}

// side and back are metres from the touched point, as seen by the player
class Drone {
  Drone(this.file, this.side, this.back, this.height, this.speed, this.roam,
      this.beat, this.seed);
  final String file;
  final double side, back, height, speed, roam, beat, seed;
  ARNode? node;
}

final squad = [
  Drone('alpha', -1.2, 0.0, 1.3, 1.7, 0.16, 2.3, 0.4),
  Drone('phantom', 0.0, 0.9, 1.0, 1.1, 0.11, 1.5, 2.9),
  Drone('guardian', 1.35, 0.3, 0.8, 0.65, 0.07, 0.9, 5.1),
];

// two slow waves that never line up: uneven, but never shaky
double drift(double t, double seed) =>
    0.65 * sin(t + seed) + 0.35 * sin(t * 1.618 + seed * 2.3);

Matrix4 pose(Drone d, double t, Vector3 player) {
  final facing = atan2(player.x, player.z);
  final p = t * d.speed + d.side * 3;
  // each drone keeps its own uneven rhythm
  final w = t * d.beat;
  double wobble(double rate, double shift) =>
      d.roam * drift(w * rate, d.seed + shift);
  final side = d.side + d.roam * sin(p * 0.6) + 0.5 * wobble(0.9, 0);
  final back = d.back + 0.5 * d.roam * sin(p * 0.4 + 2) + 0.4 * wobble(0.7, 2);
  final y = d.height + 0.04 * sin(p * 1.1) + 0.5 * wobble(1, 4);
  final x = side * cos(facing) - back * sin(facing);
  final z = -side * sin(facing) - back * cos(facing);
  final yaw = atan2(player.x - x, player.z - z) + 0.25 * sin(p * 0.3);
  return Matrix4.translationValues(x, y, z)
    ..multiply(Matrix4.rotationY(yaw))
    ..multiply(Matrix4.rotationZ(-0.05 * cos(p * 0.6) + 0.6 * wobble(1.1, 1)))
    ..multiply(Matrix4.rotationX(0.025 * cos(p * 0.4 + 2) + 0.4 * wobble(0.8, 3)))
    ..multiply(Matrix4.diagonal3Values(1.5, 1.5, 1.5));
}

// Android phones without ARCore get the camera and motion sensor version
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  String? mode;
  bool checking = false, asked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (defaultTargetPlatform == TargetPlatform.android) {
      check();
    } else {
      mode = 'ar';
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // back from the Google Play install screen
    if (state == AppLifecycleState.resumed && mode == 'installing') check();
  }

  Future<void> check() async {
    if (checking) return;
    checking = true;
    final returning = asked;
    String? answer;
    try {
      answer = await const MethodChannel('ar_flutter_plugin_plus')
          .invokeMethod<String>('prepareAr', {'ask': !asked});
    } catch (_) {}
    asked = true;
    checking = false;
    // back from the store and still not installed: never leave the player stuck
    if (returning && answer == 'installing') answer = 'none';
    if (mounted) setState(() => mode = answer ?? 'none');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (mode) {
        'ar' => const ArTest(),
        'none' => const SensorTest(),
        _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
      };
}

class ArTest extends StatefulWidget {
  const ArTest({super.key});
  @override
  State<ArTest> createState() => _ArTestState();
}

class _ArTestState extends State<ArTest>
    with SingleTickerProviderStateMixin {
  ARSessionManager? session;
  ARObjectManager? objects;
  ARAnchorManager? anchors;
  Ticker? ticker;
  Duration last = Duration.zero;
  double time = 0;
  bool busy = false;
  String message = tr('وجّه الهاتف إلى الأرض ثم المسها على بعد مترين',
      'Point the phone at the floor, then touch it two metres away');
  final drones = squad;
  // touched point and player direction, in anchor coordinates
  Vector3 player = Vector3(0, 0, 2);
  final sight = Aim();
  Matrix4? fromWorld;
  Timer? aiming;
  bool looking = false;

  void created(ARSessionManager s, ARObjectManager o, ARAnchorManager a,
      ARLocationManager l) {
    session = s;
    objects = o;
    anchors = a;
    s.onInitialize(showFeaturePoints: false, showPlanes: true, handleTaps: true);
    o.onInitialize(androidScaleFactor: 0.4);
    s.onPlaneOrPointTap = place;
  }

  // runs once per screen refresh; a long pause never turns into a jump
  void animate(Duration elapsed) {
    final dt = (elapsed - last).inMicroseconds / 1e6;
    last = elapsed;
    time += min(dt, 0.05);
    for (final d in drones) {
      d.node?.transform = pose(d, time, player);
    }
  }

  // ten times a second is enough to aim, and far cheaper than every frame
  Future<void> aim() async {
    if (looking) return;
    looking = true;
    final camera = await session?.getCameraPose();
    looking = false;
    if (!mounted || camera == null) return;
    final view = fromWorld!.multiplied(camera);
    final m = view.storage;
    sight.update(
        view.getTranslation(),
        // the camera looks along its own -Z axis
        Vector3(-m[8], -m[9], -m[10]),
        {
          for (final d in drones)
            if (d.node != null)
              d.file: pose(d, time, player).getTranslation()
        });
  }

  Future<void> place(List<ARHitTestResult> hits) async {
    final planes = hits.where((h) => h.type == ARHitTestResultType.plane);
    if (busy || planes.isEmpty) return;
    busy = true;
    final world = planes.first.worldTransform;
    final camera = await session!.getCameraPose();
    final anchor = ARPlaneAnchor(transformation: world);
    if (!(await anchors!.addAnchor(anchor) ?? false)) {
      busy = false;
      return;
    }
    if (camera != null) {
      player = Matrix4.inverted(world).transformed3(camera.getTranslation());
    }
    var count = 0;
    for (final d in drones) {
      final node = ARNode(
          name: d.file,
          type: NodeType.localGLB,
          uri: 'assets/models/drone_${d.file}.glb',
          transformation: pose(d, 0, player));
      if (await objects!.addNode(node, planeAnchor: anchor) ?? false) {
        d.node = node;
        count++;
      }
    }
    if (!mounted) return;
    ticker = createTicker(animate)..start();
    fromWorld = Matrix4.inverted(world);
    aiming = Timer.periodic(const Duration(milliseconds: 100), (_) => aim());
    setState(() => message = count == 3 ? '' : tr('ظهر $count من 3 درونات', '$count of 3 drones appeared'));
    // hide the plane overlay and stop searching for planes
    session!.onInitialize(
        showAnimatedGuide: false,
        showFeaturePoints: false,
        showPlanes: false,
        handleTaps: false);
  }

  @override
  void dispose() {
    ticker?.dispose();
    aiming?.cancel();
    sight.dispose();
    session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: Stack(children: [
        ARView(
            onARViewCreated: created,
            planeDetectionConfig: PlaneDetectionConfig.horizontal),
        const Positioned.fill(child: WeaponLayer()),
        Positioned.fill(child: AimOverlay(sight)),
        if (message.isNotEmpty)
          SafeArea(
              child: Container(
                  // below the health bar and the weapon button
                  margin: const EdgeInsets.only(top: 100),
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: Text(message,
                      textDirection: settings.rtl ? TextDirection.rtl : TextDirection.ltr,
                      style: const TextStyle(color: Color(0xFF245C49))))),
      ]));
}
