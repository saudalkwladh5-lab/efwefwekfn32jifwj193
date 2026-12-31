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

/// The middle upright strip of a camera picture, about [part] of its width, for finding
/// the person under the aim when another one was found first. [left] is where the
/// strip starts on the upright picture.
({Uint8List bytes, int width, int height, int left}) middleStrip(
    Uint8List bytes, int row, int w, int h, int turn, bool yuv,
    [double part = .5, double centre = .5]) {
  final sideways = turn == 90 || turn == 270;
  final full = sideways ? h : w;
  final keep = (full * part).round() & ~3;
  // turned by 90 or 180 the upright picture runs against the sensor
  final mirrored = turn == 90 || turn == 180;
  final want = mirrored ? 1 - centre : centre;
  final start = (full * want - keep / 2).round().clamp(0, full - keep) & ~1;
  // the upright width is the sensor's height when the phone holds it sideways
  final x0 = sideways ? 0 : start, y0 = sideways ? start : 0;
  final cw = sideways ? w : keep, ch = sideways ? keep : h;
  final pixel = yuv ? 1 : 4;
  final out = Uint8List(yuv ? cw * ch * 3 ~/ 2 : cw * ch * 4);
  var at = 0;
  void copy(int from) {
    out.setRange(at, at + cw * pixel, bytes, from);
    at += cw * pixel;
  }

  for (var y = 0; y < ch; y++) {
    copy((y0 + y) * row + x0 * pixel);
  }
  if (yuv) {
    for (var y = 0; y < ch ~/ 2; y++) {
      copy(h * row + (y0 ~/ 2 + y) * row + x0);
    }
  }
  // with an odd leftover the strip is a point off centre; [left] follows the real start
  return (bytes: out, width: cw, height: ch, left: mirrored ? full - start - keep : start);
}

/// a person the detector found, in shares (0 to 1) of the upright picture
typedef Person = ({double left, double top, double right, double bottom});

/// the person under the point; the smallest frame wins when frames overlap
Person? personAt(List<Person> people, double x, double y) {
  Person? best;
  var area = double.infinity;
  for (final p in people) {
    final a = (p.right - p.left) * (p.bottom - p.top);
    if (x >= p.left && x <= p.right && y >= p.top && y <= p.bottom && a < area) {
      best = p;
      area = a;
    }
  }
  return best;
}

/// the whole upright picture squeezed into [size] by [size], RGB bytes
Uint8List squareRgb(Uint8List bytes, int row, int w, int h, int turn, bool yuv, [int size = 320]) {
  final sideways = turn == 90 || turn == 270;
  final wide = sideways ? h : w, high = sideways ? w : h;
  final out = Uint8List(size * size * 3);
  var i = 0;
  for (var v = 0; v < size; v++) {
    for (var u = 0; u < size; u++) {
      var x = (u * wide) ~/ size, y = (v * high) ~/ size;
      if (turn == 90) (x, y) = (y, h - 1 - x);
      if (turn == 180) (x, y) = (w - 1 - x, h - 1 - y);
      if (turn == 270) (x, y) = (w - 1 - y, x);
      if (yuv) {
        final c = h * row + (y ~/ 2) * row + (x & ~1);
        final light = bytes[y * row + x], cr = bytes[c] - 128, cb = bytes[c + 1] - 128;
        out[i++] = (light + 1.402 * cr).round().clamp(0, 255);
        out[i++] = (light - .344 * cb - .714 * cr).round().clamp(0, 255);
        out[i++] = (light + 1.772 * cb).round().clamp(0, 255);
      } else {
        final at = y * row + x * 4;
        out[i++] = bytes[at + 2];
        out[i++] = bytes[at + 1];
        out[i++] = bytes[at];
      }
    }
  }
  return out;
}
