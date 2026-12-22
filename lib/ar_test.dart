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
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

void main() => runApp(const MaterialApp(home: ArTest()));

class ArTest extends StatefulWidget {
  const ArTest({super.key});
  @override
  State<ArTest> createState() => _ArTestState();
}

class _ArTestState extends State<ArTest> {
  ARSessionManager? session;
  ARObjectManager? objects;
  ARAnchorManager? anchors;
  bool placed = false;
  String message = 'حرّك الهاتف ببطء ثم المس الأرض';

  void created(ARSessionManager s, ARObjectManager o, ARAnchorManager a,
      ARLocationManager l) {
    session = s;
    objects = o;
    anchors = a;
    s.onInitialize(showFeaturePoints: false, showPlanes: true, handleTaps: true);
    o.onInitialize();
    s.onPlaneOrPointTap = place;
  }

  Future<void> place(List<ARHitTestResult> hits) async {
    final planes = hits.where((h) => h.type == ARHitTestResultType.plane);
    if (placed || planes.isEmpty) return;
    placed = true;
    final anchor = ARPlaneAnchor(transformation: planes.first.worldTransform);
    var ok = await anchors!.addAnchor(anchor) ?? false;
    if (ok) {
      // the iOS side shrinks models to 0.4, so 2.5 gives real size
      ok = await objects!.addNode(
              ARNode(
                  type: NodeType.localGLB,
                  uri: 'assets/models/robot.glb',
                  scale: Vector3.all(2.5)),
              planeAnchor: anchor) ??
          false;
    }
    placed = ok;
    if (mounted) {
      setState(() => message = ok ? 'تم تثبيت الروبوت' : 'فشل التحميل');
    }
  }

  @override
  void dispose() {
    session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: Stack(children: [
        ARView(
            onARViewCreated: created,
            planeDetectionConfig: PlaneDetectionConfig.horizontal),
        SafeArea(
            child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: Text(message,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Color(0xFF245C49))))),
      ]));
}
