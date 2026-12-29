import 'dart:math';

// Scan a person once, remember the colours of their clothes, know them again. No Flutter here, so it can be tested alone.
// Points are screen points; times are milliseconds.

typedef Body = Map<String, Point<double>>;

const scanTime = 1200, freshTime = 400;
// a person is a saved player from this likeness; a new scan this close to another is refused
const sameLook = .72, sameLegs = .55, tooClose = .6;

Point<double> _mid(Point<double> a, Point<double> b) => Point((a.x + b.x) / 2, (a.y + b.y) / 2);

/// true only when the aiming point is on the body itself
bool onBody(Body body, Point<double> aim) {
  final ls = body['leftShoulder'], rs = body['rightShoulder'];
  if (ls == null || rs == null) return false;
  final width = max(ls.distanceTo(rs), 30.0);
  final head = body['nose'];
  if (head != null && aim.distanceTo(head) < width * .4) return true;
  bool near(Point<double>? a, Point<double>? b, double r) {
    if (a == null || b == null) return false;
    final dx = b.x - a.x, dy = b.y - a.y, len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : (((aim.x - a.x) * dx + (aim.y - a.y) * dy) / len).clamp(0.0, 1.0);
    return aim.distanceTo(Point(a.x + dx * t, a.y + dy * t)) < r;
  }

  final lh = body['leftHip'], rh = body['rightHip'], chest = _mid(ls, rs);
  // chest and stomach
  final down = lh != null && rh != null ? _mid(lh, rh) : Point(chest.x, chest.y + width);
  if (near(chest, down, width * .55)) return true;
  const limbs = [
    ('leftShoulder', 'leftElbow'), ('leftElbow', 'leftWrist'),
    ('rightShoulder', 'rightElbow'), ('rightElbow', 'rightWrist'),
    ('leftHip', 'leftKnee'), ('leftKnee', 'leftAnkle'),
    ('rightHip', 'rightKnee'), ('rightKnee', 'rightAnkle'),
  ];
  return limbs.any((l) => near(body[l.$1], body[l.$2], width * .18));
}

// How someone's clothes look: the share of black, grey, white and ten hues.
typedef Look = List<double>;
const lookSize = 13;

/// adds one camera pixel (Y, U, V) to [look]
void addPixel(Look look, int y, int u, int v) {
  final du = u - 128, dv = v - 128;
  if (du * du + dv * dv < 14 * 14) {
    look[y < 70 ? 0 : (y < 170 ? 1 : 2)] += 1;
    return;
  }
  // shared between the two nearest hues, so a small change of light does not jump
  final hue = (atan2(dv, du) + pi) / (2 * pi) * 10;
  final low = hue.floor(), part = hue - low;
  look[3 + low % 10] += 1 - part;
  look[3 + (low + 1) % 10] += part;
}

Look shares(Look look) {
  final all = look.fold(0.0, (a, b) => a + b);
  return [for (final v in look) all == 0 ? 0.0 : v / all];
}

/// 0 nothing alike, 1 the same
double alike(Look a, Look b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += min(a[i], b[i]);
  }
  return sum;
}

/// What one camera picture shows of someone's clothes. The legs are null when they are hidden.
class Outfit {
  Outfit(this.top, [this.legs]);
  final Look top;
  final Look? legs;

  /// is this the saved [other]? Hidden legs are not judged.
  double match(Outfit other) {
    final a = legs, b = other.legs;
    if (a != null && b != null && alike(a, b) < sameLegs) return 0;
    return alike(top, other.top);
  }

  /// too similar to tell two players apart
  bool confusable(Outfit other) {
    final a = legs, b = other.legs;
    return alike(top, other.top) >= tooClose && (a == null || b == null || alike(a, b) >= tooClose);
  }
}

/// The scanned players of one match. Nothing here is forgotten until the match ends,
/// unless two of them turn out to be dressed alike.
class Targets {
  final saved = <String, Outfit>{}; // player id -> clothes
  double scan = 0; // 0..1
  Outfit? waiting; // scanned, but the shooter has not said who it is yet
  Body body = const {};
  String? current; // the saved player in the camera now
  Outfit? seen; // the clothes in the camera now
  bool clash = false; // set when two players could not be told apart
  final _tops = <Look>[], _legs = <Look>[];
  int _seen = 0, _last = 0;

  bool visible(int now) => body.isNotEmpty && now - _seen <= freshTime;

  void _restart() {
    scan = 0;
    _tops.clear();
    _legs.clear();
  }

  static Look _average(List<Look> looks) =>
      [for (var i = 0; i < lookSize; i++) looks.fold(0.0, (a, l) => a + l[i]) / looks.length];

  /// one camera picture. Returns the id when a scan has just finished.
  String? update(Body found, Outfit? look, Point<double> aim, Iterable<String> players, int now) {
    final step = min(now - _last, 300);
    _last = now;
    body = found;
    seen = look;
    current = null;
    if (found.isNotEmpty) _seen = now;
    if (look != null) {
      var best = sameLook;
      saved.forEach((id, known) {
        final score = look.match(known);
        if (score >= best) {
          best = score;
          current = id;
        }
      });
    }
    final left = players.where((id) => !saved.containsKey(id)).toList();
    if (look == null || current != null || waiting != null || left.isEmpty || !onBody(found, aim)) {
      _restart();
      return null;
    }
    scan = min(1.0, scan + step / scanTime);
    _tops.add(look.top);
    if (look.legs != null) _legs.add(look.legs!);
    if (scan < 1) return null;
    final learned = Outfit(_average(_tops), _legs.isEmpty ? null : _average(_legs));
    _restart();
    if (left.length > 1) {
      waiting = learned;
      return null;
    }
    return _keep(left.first, learned) ? current = left.first : null;
  }

  bool _keep(String id, Outfit look) {
    final twins = [
      for (final e in saved.entries)
        if (e.value.confusable(look)) e.key
    ];
    if (twins.isEmpty) {
      saved[id] = look;
      return true;
    }
    // neither can be trusted now: forget them, to be scanned again after a change of clothes
    twins.forEach(saved.remove);
    current = null;
    clash = true;
    return false;
  }

  bool name(String id) {
    final look = waiting;
    waiting = null;
    return look != null && _keep(id, look);
  }

  /// the shooter says the recognised person is really another player: the clothes are alike
  void notThem() {
    if (current == null) return;
    saved.remove(current);
    current = null;
    clash = true;
  }

  /// the scanned player that a shot fired now would hit, if any
  String? under(Point<double> aim, int now) => visible(now) && onBody(body, aim) ? current : null;
}

/// Holds each shot until a picture taken after it shows the same player still under the aim,
/// so a quick turn onto someone or something else does not hurt the scanned one.
class Shots {
  final _held = <({String id, int damage, int at})>[];

  void fire(String id, int damage, int at) => _held.add((id: id, damage: damage, at: at));

  /// [taken] is when the picture was taken, [seen] the player under the aim in it.
  Map<String, int> confirm(String? seen, int taken) {
    final hits = <String, int>{};
    _held.removeWhere((s) {
      if (s.at > taken) return false;
      if (s.id == seen && taken - s.at <= 600) hits[s.id] = (hits[s.id] ?? 0) + s.damage;
      return true;
    });
    return hits;
  }
}
