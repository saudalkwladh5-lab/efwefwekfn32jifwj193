import 'dart:typed_data';

const flowWidth = 128, flowHeight = 72;

// How much the picture grew between two small grey frames: above zero when
// walking forward, below zero when walking back. Turning or shaking only slides
// the picture, which is fitted separately. Null when the frames cannot tell.
double? zoomBetween(Uint8List a, Uint8List b) {
  const half = 6, reach = 6;
  final points = <List<double>>[];
  for (final cy in const [14, 29, 43, 58]) {
    for (final cx in const [16, 35, 54, 73, 92, 111]) {
      var sum = 0;
      for (var y = -half; y < half; y++) {
        for (var x = -half; x < half; x++) {
          sum += a[(cy + y) * flowWidth + cx + x];
        }
      }
      final mean = sum / 144;
      var detail = 0.0;
      for (var y = -half; y < half; y++) {
        for (var x = -half; x < half; x++) {
          detail += (a[(cy + y) * flowWidth + cx + x] - mean).abs();
        }
      }
      if (detail / 144 < 4) continue; // plain wall, nothing to follow

      final cost = List<int>.filled(169, 0);
      var best = 0;
      for (var i = 0; i < 169; i++) {
        final dx = i % 13 - reach, dy = i ~/ 13 - reach;
        var total = 0;
        for (var y = -half; y < half; y++) {
          for (var x = -half; x < half; x++) {
            total += (a[(cy + y) * flowWidth + cx + x] -
                    b[(cy + y + dy) * flowWidth + cx + x + dx])
                .abs();
          }
        }
        cost[i] = total;
        if (total < cost[best]) best = i;
      }
      final col = best % 13, row = best ~/ 13;
      if (col == 0 || col == 12 || row == 0 || row == 12) continue;
      // a poor match compared with how much detail the patch has
      if (cost[best] > detail * 0.7) continue;
      double fine(int low, int mid, int high) {
        final bend = low - 2 * mid + high;
        return bend == 0 ? 0 : 0.5 * (low - high) / bend;
      }

      points.add([
        cx - 0.5 - (flowWidth - 1) / 2,
        cy - 0.5 - (flowHeight - 1) / 2,
        col - reach + fine(cost[best - 1], cost[best], cost[best + 1]),
        row - reach + fine(cost[best - 13], cost[best], cost[best + 13]),
      ]);
    }
  }

  var used = points;
  var zoom = 0.0;
  for (final limit in const [3.0, 1.5, 0.8]) {
    if (used.length < 8) return null;
    final m = List<double>.filled(4, 0);
    for (final p in used) {
      for (var i = 0; i < 4; i++) {
        m[i] += p[i] / used.length;
      }
    }
    var top = 0.0, bottom = 0.0;
    for (final p in used) {
      final x = p[0] - m[0], y = p[1] - m[1];
      top += x * (p[2] - m[2]) + y * (p[3] - m[3]);
      bottom += x * x + y * y;
    }
    zoom = top / bottom;
    used = points.where((p) {
      final ex = p[2] - m[2] - zoom * (p[0] - m[0]);
      final ey = p[3] - m[3] - zoom * (p[1] - m[1]);
      return ex * ex + ey * ey < limit * limit;
    }).toList();
  }
  return used.length >= 8 && used.length * 2 >= points.length ? zoom : null;
}
