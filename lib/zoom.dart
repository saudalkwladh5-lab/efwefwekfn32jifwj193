// How much the camera picture grew between two readings. Walking forward makes it
// grow, walking back shrinks it, shaking moves it without growing. No Flutter here.
import 'dart:math';

const _w = 48, _h = 36;

/// a small grey copy of the picture. [step] is bytes for one pixel.
List<double> shrink(List<int> bytes, int row, int width, int height, int step) {
  // the second byte of a BGRA pixel is green, near enough to grey
  final green = step == 4 ? 1 : 0;
  return [
    for (var y = 0; y < _h; y++)
      for (var x = 0; x < _w; x++)
        () {
          var sum = 0;
          for (var j = 0; j < 3; j++) {
            for (var i = 0; i < 3; i++) {
              final px = (x * 3 + i) * width ~/ (_w * 3), py = (y * 3 + j) * height ~/ (_h * 3);
              sum += bytes[py * row + px * step + green];
            }
          }
          return sum / 9;
        }()
  ];
}

/// above 0 the view grew, below 0 it shrank, 0 unclear; null when there is nothing to see
double? zoom(List<double> a, List<double> b) {
  var detail = 0.0;
  for (var i = 1; i < a.length; i++) {
    detail += (a[i] - a[i - 1]).abs();
  }
  if (detail / a.length < 3) return null;
  var best = double.infinity, grew = 0.0;
  for (var k = -6; k <= 6; k++) {
    final s = 1 + k * .01;
    for (var dy = -3; dy <= 3; dy++) {
      for (var dx = -3; dx <= 3; dx++) {
        var error = 0.0;
        for (var y = 6; y < _h - 6; y += 2) {
          for (var x = 6; x < _w - 6; x += 2) {
            final u = (x - _w / 2) / s + _w / 2 + dx, v = (y - _h / 2) / s + _h / 2 + dy;
            final i = max(0, min(_w - 2, u.floor())), j = max(0, min(_h - 2, v.floor()));
            final p = u - i, q = v - j, n = j * _w + i;
            final was = (a[n] * (1 - p) + a[n + 1] * p) * (1 - q) +
                (a[n + _w] * (1 - p) + a[n + _w + 1] * p) * q;
            error += (b[y * _w + x] - was).abs();
          }
        }
        if (error < best) {
          best = error;
          grew = k * .01;
        }
      }
    }
  }
  // 12 rows of 18 points: a poor fit means the view changed too much to judge
  return best / (12 * 18) > 18 ? 0 : grew;
}
