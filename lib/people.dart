import 'dart:io';
import 'package:camera/camera.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'reid_crop.dart';

/// EfficientDet-Lite0: finds every person in the camera picture.
class People {
  People._(this._model);
  final IsolateInterpreter _model;
  static Future<People?>? _loading;

  /// loaded once and kept for the whole app. null when it cannot run on this phone.
  static Future<People?> load() => _loading ??= _load();

  static Future<People?> _load() async {
    try {
      final interpreter = await Interpreter.fromAsset('assets/models/efficientdet_lite0.tflite',
          options: InterpreterOptions()..threads = 2);
      interpreter.allocateTensors();
      return People._(await IsolateInterpreter.create(address: interpreter.address));
    } catch (_) {
      return null;
    }
  }

  Future<List<Person>> find(CameraImage image, int turn) async {
    final plane = image.planes.first;
    final input = squareRgb(plane.bytes, plane.bytesPerRow, image.width, image.height, turn,
        Platform.isAndroid);
    // the model answers with up to 25 things: frames, kinds, scores, how many
    final frames = [List.generate(25, (_) => List<double>.filled(4, 0))];
    final kinds = [List<double>.filled(25, 0)];
    final scores = [List<double>.filled(25, 0)];
    final count = List<double>.filled(1, 0);
    await _model.runForMultipleInputs(
        [input], {0: frames, 1: kinds, 2: scores, 3: count}).timeout(const Duration(seconds: 2));
    return [
      for (var i = 0; i < count.first.round().clamp(0, 25); i++)
        // kind 0 is a person; each frame is top, left, bottom, right
        if (kinds.first[i].round() == 0 && scores.first[i] >= .4)
          (
            left: frames.first[i][1],
            top: frames.first[i][0],
            right: frames.first[i][3],
            bottom: frames.first[i][2]
          )
    ];
  }
}
