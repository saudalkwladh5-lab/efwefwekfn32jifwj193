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
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4, Vector3;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: ArTest()));
}

// side and back are metres from the touched point, as seen by the player
class Drone {
  Drone(this.file, this.side, this.back, this.height, this.speed, this.roam);
  final String file;
  final double side, back, height, speed, roam;
  ARNode? node;
}

class ArTest extends StatefulWidget {
  const ArTest({super.key});
  @override
  State<ArTest> createState() => _ArTestState();
}

class _ArTestState extends State<ArTest> {
  ARSessionManager? session;
  ARObjectManager? objects;
  ARAnchorManager? anchors;
  Timer? timer;
  final clock = Stopwatch();
  bool busy = false;
  String message = 'وجّه الهاتف إلى الأرض ثم المسها على بعد مترين';
  final drones = [
    Drone('alpha', -1.2, 0.0, 1.3, 1.7, 0.16),
    Drone('phantom', 0.0, 0.9, 1.0, 1.1, 0.11),
    Drone('guardian', 1.35, 0.3, 0.8, 0.65, 0.07),
  ];
  // touched point and player direction, in anchor coordinates
  Vector3 player = Vector3(0, 0, 2);

  void created(ARSessionManager s, ARObjectManager o, ARAnchorManager a,
      ARLocationManager l) {
    session = s;
    objects = o;
    anchors = a;
    s.onInitialize(showFeaturePoints: false, showPlanes: true, handleTaps: true);
    o.onInitialize();
    s.onPlaneOrPointTap = place;
  }

  Matrix4 pose(Drone d, double t) {
    final facing = atan2(player.x, player.z);
    final p = t * d.speed + d.side * 3;
    // drift stays under 0.3 m, so drones never reach each other
    final side = d.side + d.roam * (sin(p * 0.83) + 0.4 * sin(p * 2.1));
    final back = d.back + d.roam * sin(p * 0.57 + 2);
    final y = d.height + 0.07 * sin(p * 1.9) + 0.008 * sin(t * 23 + d.side);
    final x = side * cos(facing) - back * sin(facing);
    final z = -side * sin(facing) - back * cos(facing);
    final yaw = atan2(player.x - x, player.z - z) + 0.45 * sin(p * 0.41);
    return Matrix4.translationValues(x, y, z)
      ..multiply(Matrix4.rotationY(yaw))
      ..multiply(Matrix4.rotationZ(-0.14 * cos(p * 0.83) * d.speed / 1.7))
      ..multiply(Matrix4.rotationX(0.06 * cos(p * 0.57 + 2)))
      ..multiply(Matrix4.diagonal3Values(2.5, 2.5, 2.5));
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
          transformation: pose(d, 0));
      if (await objects!.addNode(node, planeAnchor: anchor) ?? false) {
        d.node = node;
        count++;
      }
    }
    if (!mounted) return;
    // hide the plane overlay and stop searching for planes
    await session!.onInitialize(
        showAnimatedGuide: false,
        showFeaturePoints: false,
        showPlanes: false,
        handleTaps: false);
    clock.start();
    timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final t = clock.elapsedMicroseconds / 1e6;
      for (final d in drones) {
        d.node?.transform = pose(d, t);
      }
    });
    setState(() => message = count == 3 ? '' : 'ظهر $count من 3 درونات');
  }

  @override
  void dispose() {
    timer?.cancel();
    session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: Stack(children: [
        ARView(
            onARViewCreated: created,
            planeDetectionConfig: PlaneDetectionConfig.horizontal),
        if (message.isNotEmpty)
          SafeArea(
              child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: Text(message,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(color: Color(0xFF245C49))))),
      ]));
}
