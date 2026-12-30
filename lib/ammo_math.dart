// Where the ammunition store is, worked out from the motion sensors only.
// Device axes: x right and y up with the phone upright, z out of the screen.
import 'dart:math';

typedef V = (double, double, double);

V add(V a, V b) => (a.$1 + b.$1, a.$2 + b.$2, a.$3 + b.$3);
V mul(V a, double k) => (a.$1 * k, a.$2 * k, a.$3 * k);
double dot(V a, V b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;
V cross(V a, V b) => (
      a.$2 * b.$3 - a.$3 * b.$2,
      a.$3 * b.$1 - a.$1 * b.$3,
      a.$1 * b.$2 - a.$2 * b.$1
    );
double size(V a) => sqrt(dot(a, a));
V unit(V a) => size(a) == 0 ? a : mul(a, 1 / size(a));

/// The player on a flat floor, and the box standing still on it.
class Walk {
  static const stride = .65; // metres in one step
  static const reach = .8; // near enough to take the ammunition
  static const eye = 1.4; // the phone above the floor

  V gravity = (0, 0, 0); // points up, as the accelerometer reports it
  double heading = 0; // radians turned to the right since the start
  double x = 0, y = 0, boxX = 0, boxY = 0;
  double _still = 9.81;
  bool _armed = true, _sighted = false, _walking = false;
  double _peak = 0; // the hardest jolt since the last step
  double _grown = 0; // how much the view grew since the last step

  /// A camera reading: how much the picture grew.
  void see(double? growth) {
    if (growth == null) return;
    _sighted = true;
    _grown += growth;
  }
  double _clock = 0, _lastStep = -10;

  /// A new place, 4 to 6 steps away in a random direction.
  void place(Random random) {
    final angle = heading + random.nextDouble() * 2 * pi;
    final far = 4 * stride + random.nextDouble() * 2 * stride;
    boxX = x + sin(angle) * far;
    boxY = y + cos(angle) * far;
  }

  double get distance => sqrt((boxX - x) * (boxX - x) + (boxY - y) * (boxY - y));
  bool get arrived => distance <= reach;

  /// Radians from where the camera looks to the box, right is positive.
  double get bearing {
    final a = atan2(boxX - x, boxY - y) - heading;
    return atan2(sin(a), cos(a));
  }

  void turn(V rate, double dt) {
    if (size(gravity) == 0) return;
    // counted around the true vertical, so tilting the phone does not move the box
    heading -= dot(rate, unit(gravity)) * dt;
    gravity = add(gravity, mul(cross(rate, gravity), -dt));
  }

  /// One accelerometer reading. True when it completed a step.
  bool push(V a, double dt) {
    _clock += dt;
    if (size(gravity) == 0) {
      gravity = a;
      return false;
    }
    gravity = add(mul(gravity, .98), mul(a, .02));
    _still += (size(a) - _still) * .02;
    final jolt = size(a) - _still;
    _peak = max(_peak, jolt);
    if (jolt < .3) _armed = true;
    if (!_armed || jolt < 1.2 || _clock - _lastStep < .35) return false;
    _armed = false;
    final regular = _clock - _lastStep < 1.2;
    _lastStep = _clock;
    // a violent shake is not a step
    final violent = _peak > 7;
    _peak = 0;
    if (violent) {
      _walking = false;
      return false;
    }
    // the first of a walk waits for the second
    if (!regular) {
      _walking = false;
      _sighted = false;
      _grown = 0;
      return false;
    }
    final count = _walking ? 1 : 2;
    // bigger view: forward. Smaller: back. Unchanged: shaking or stepping in place.
    // Without anything to see (a blank wall) it counts as forward.
    final way = !_sighted || _grown > .015 ? 1 : (_grown < -.015 ? -1 : 0);
    _grown = 0;
    _sighted = false;
    _walking = true;
    x += sin(heading) * stride * way * count;
    y += cos(heading) * stride * way * count;
    return way != 0;
  }

  /// Where the box is on a landscape screen of this width and height, and how far
  /// in front of the camera. Null when it is behind. `top` is true when the top
  /// of the phone is on the left (landscapeLeft).
  (double, double, double)? onScreen(double width, double height, bool top) {
    if (size(gravity) == 0) return null;
    final up = unit(gravity);
    const V forward = (0, 0, -1); // the back camera
    final V screenUp = top ? (1, 0, 0) : (-1, 0, 0);
    final V screenRight = top ? (0, -1, 0) : (0, 1, 0);
    var level = add(forward, mul(up, -dot(forward, up)));
    // looking straight down: the top of the screen shows the way ahead
    if (size(level) < .15) level = add(screenUp, mul(up, -dot(screenUp, up)));
    final ahead = unit(level);
    final right = cross(ahead, up);
    final to = add(
        add(mul(ahead, distance * cos(bearing)), mul(right, distance * sin(bearing))),
        mul(up, -eye));
    final depth = dot(to, forward);
    if (depth < .2) return null;
    final focal = width / 2 / tan(32.5 * pi / 180); // a usual phone camera
    return (
      width / 2 + focal * dot(to, screenRight) / depth,
      height / 2 - focal * dot(to, screenUp) / depth,
      depth
    );
  }
}
