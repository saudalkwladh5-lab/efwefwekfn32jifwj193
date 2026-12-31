import 'dart:io';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'reid_crop.dart';

/// The second AI model (OSNet): turns a picture of a person into 512 numbers,
/// close to each other for pictures of the same person.
class Reid {
  Reid._(this._model);
  final IsolateInterpreter _model;
  static Future<Reid?>? _loading;
  static String error = ''; // temporary: why the model did not load

  /// loaded once and kept for the whole app. null when it cannot run on this phone.
  static Future<Reid?> load() => _loading ??= _load();

  static Future<Reid?> _load() async {
    try {
      final interpreter = await Interpreter.fromAsset('assets/models/osnet.tflite',
          options: InterpreterOptions()..threads = 2);
      interpreter.allocateTensors();
      return Reid._(await IsolateInterpreter.create(address: interpreter.address));
    } catch (e) {
      error = '$e';
      return null;
    }
  }

  Future<List<double>?> describe(CameraImage image, int turn, Iterable<Point<double>> points) async {
    final plane = image.planes.first;
    final input = cropPerson(plane.bytes, plane.bytesPerRow, image.width, image.height, turn,
        Platform.isAndroid, points);
    if (input == null) return null;
    final output = [List<double>.filled(512, 0)];
    await _model.run(input.buffer.asUint8List(), output).timeout(const Duration(seconds: 2));
    final length = sqrt(output.first.fold(0.0, (a, v) => a + v * v));
    if (length == 0) return null;
    return [for (final v in output.first) v / length];
  }
}
