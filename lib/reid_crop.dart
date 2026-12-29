import 'dart:math';
import 'dart:typed_data';

// Cuts the person out of a camera picture for the recognition model. No Flutter here, so it can be tested alone.

const cropWidth = 128, cropHeight = 256;

/// [points] are body points on the upright picture, [turn] is how the sensor picture is rotated.
/// [yuv] is true for NV21 (Android), false for BGRA (iOS). Returns RGB from 0 to 1.
Float32List? cropPerson(Uint8List bytes, int row, int w, int h, int turn, bool yuv,
    Iterable<Point<double>> points) {
  if (points.isEmpty) return null;
  final left = points.map((p) => p.x).reduce(min), right = points.map((p) => p.x).reduce(max);
  final top = points.map((p) => p.y).reduce(min), bottom = points.map((p) => p.y).reduce(max);
  final tall = bottom - top;
  if (tall < 60) return null; // too far to tell anything
  // the body points stop at the eyes, ankles and joints: leave room around them
  final wide = max(right - left + tall * .16, tall * .34);
  final x0 = (left + right) / 2 - wide / 2, y0 = top - tall * .12, high = tall * 1.18;
  final upright = turn == 90 || turn == 270;
  final maxX = (upright ? h : w) - 1, maxY = (upright ? w : h) - 1;
  final out = Float32List(cropWidth * cropHeight * 3);
  var i = 0;
  for (var v = 0; v < cropHeight; v++) {
    for (var u = 0; u < cropWidth; u++) {
      var x = (x0 + (u + .5) * wide / cropWidth).round().clamp(0, maxX);
      var y = (y0 + (v + .5) * high / cropHeight).round().clamp(0, maxY);
      // back from the upright picture to the way the sensor stored it
      if (turn == 90) (x, y) = (y, h - 1 - x);
      if (turn == 180) (x, y) = (w - 1 - x, h - 1 - y);
      if (turn == 270) (x, y) = (w - 1 - y, x);
      num r, g, b;
      if (yuv) {
        final c = h * row + (y ~/ 2) * row + (x & ~1);
        if (c + 1 >= bytes.length) return null;
        final light = bytes[y * row + x], cr = bytes[c] - 128, cb = bytes[c + 1] - 128;
        r = light + 1.402 * cr;
        g = light - .344 * cb - .714 * cr;
        b = light + 1.772 * cb;
      } else {
        final at = y * row + x * 4;
        if (at + 2 >= bytes.length) return null;
        b = bytes[at];
        g = bytes[at + 1];
        r = bytes[at + 2];
      }
      out[i++] = r.clamp(0, 255) / 255;
      out[i++] = g.clamp(0, 255) / 255;
      out[i++] = b.clamp(0, 255) / 255;
    }
  }
  return out;
}

/// average light of the picture, 0 black to 255 white
double brightness(Uint8List bytes, int row, int w, int h, bool yuv) {
  var sum = 0.0, count = 0;
  for (var y = 0; y < h; y += 16) {
    for (var x = 0; x < w; x += 16) {
      final at = y * row + (yuv ? x : x * 4);
      if (at + (yuv ? 0 : 2) >= bytes.length) continue;
      sum += yuv ? bytes[at] : .114 * bytes[at] + .587 * bytes[at + 1] + .299 * bytes[at + 2];
      count++;
    }
  }
  return count == 0 ? 255 : sum / count;
}
