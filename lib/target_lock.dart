import 'dart:math';

// Scan a person once, remember the colours of their clothes, know them again. No Flutter here, so it can be tested alone.
// Points are screen points; times are milliseconds.

typedef Body = Map<String, Point<double>>;

const scanTime = 1200, freshTime = 400;
// a person is a saved player from this likeness; a new scan this close to another is refused
const sameLook = .66, keepLook = .55, sameLegs = .45, tooClose = .6;
// the recognition model: below this it is another person, above this surely the same one
const otherPerson = .65, samePerson = .85;
// a scan survives a slip of the aim or a lost picture this long; a locked player too
const slip = 500, hold = 800;

Point<double> _mid(Point<double> a, Point<double> b) => Point((a.x + b.x) / 2, (a.y + b.y) / 2);

/// true only when the aiming point is on the body itself
bool onBody(Body body, Point<double> aim) {
  final ls = body['leftShoulder'], rs = body['rightShoulder'];
  if (ls == null || rs == null) return false;
  final chest = _mid(ls, rs);
  final lh = body['leftHip'], rh = body['rightHip'];
  // seen from the side the shoulders look narrow, so the height of the trunk counts too
  final trunk = lh != null && rh != null ? chest.distanceTo(_mid(lh, rh)) : 0.0;
  final width = max(max(ls.distanceTo(rs), trunk * .6), 30.0);
  final head = body['nose'];
  if (head != null && aim.distanceTo(head) < width * .45) return true;
  bool near(Point<double>? a, Point<double>? b, double r) {
    if (a == null || b == null) return false;
    final dx = b.x - a.x, dy = b.y - a.y, len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : (((aim.x - a.x) * dx + (aim.y - a.y) * dy) / len).clamp(0.0, 1.0);
    return aim.distanceTo(Point(a.x + dx * t, a.y + dy * t)) < r;
  }

  // chest and stomach
  final down = lh != null && rh != null ? _mid(lh, rh) : Point(chest.x, chest.y + width);
  if (near(chest, down, width * .62)) return true;
  const limbs = [
    ('leftShoulder', 'leftElbow'), ('leftElbow', 'leftWrist'),
    ('rightShoulder', 'rightElbow'), ('rightElbow', 'rightWrist'),
    ('leftHip', 'leftKnee'), ('leftKnee', 'leftAnkle'),
    ('rightHip', 'rightKnee'), ('rightKnee', 'rightAnkle'),
  ];
  return limbs.any((l) => near(body[l.$1], body[l.$2], width * .22));
}

/// standing, with the whole body inside the screen. From behind the face is hidden,
/// so the head is asked for only from the front.
bool wholeBody(Body body, Point<double> screen, {bool head = true}) {
  bool inside(Point<double>? p) =>
      p != null && p.x >= 0 && p.y >= 0 && p.x <= screen.x && p.y <= screen.y;
  const needed = [
    'leftShoulder', 'rightShoulder', 'leftHip', 'rightHip',
    'leftKnee', 'rightKnee', 'leftAnkle', 'rightAnkle',
  ];
  if (!needed.every((n) => inside(body[n]))) return false;
  const face = ['nose', 'leftEye', 'rightEye', 'leftEar', 'rightEar'];
  if (head && !face.any((n) => inside(body[n]))) return false;
  double level(String part) => (body['left$part']!.y + body['right$part']!.y) / 2;
  final trunk = level('Hip') - level('Shoulder');
  // sitting or bending: the legs look short under the trunk
  return trunk > 0 &&
      level('Knee') - level('Hip') > trunk * .55 &&
      level('Ankle') - level('Knee') > trunk * .55;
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
  List<double>? person; // from the recognition model, only when the whole body is seen
  Outfit? back; // the same player seen from behind

  Iterable<Outfit> get sides => [this, if (back != null) back!];

  double _colour(Outfit other) {
    final a = legs, b = other.legs;
    if (a != null && b != null && alike(a, b) < sameLegs) return 0;
    return alike(top, other.top);
  }

  double _one(Outfit other) {
    final colour = _colour(other);
    final mine = person, theirs = other.person;
    if (mine == null || theirs == null) return colour;
    var same = 0.0;
    for (var i = 0; i < mine.length; i++) {
      same += mine[i] * theirs[i];
    }
    if (same < otherPerson) return 0;
    return same >= samePerson && colour >= keepLook ? max(colour, sameLook) : colour;
  }

  /// is this the saved [other], seen from the front or from behind? Hidden legs are not judged.
  double match(Outfit other) => other.sides.map(_one).reduce(max);

  /// too similar to tell two players apart
  bool confusable(Outfit other) => sides.any((mine) => other.sides.any((theirs) {
        final a = mine.legs, b = theirs.legs;
        return alike(mine.top, theirs.top) >= tooClose &&
            (a == null || b == null || alike(a, b) >= tooClose);
      }));
}

/// The scanned players of one match. Nothing here is forgotten until the match ends,
/// unless two of them turn out to be dressed alike.
class Targets {
  final saved = <String, Outfit>{}; // player id -> clothes
  double scan = 0; // 0..1
  Outfit? waiting; // scanned, but the shooter has not said who it is yet
  Body body = const {};
  String? current; // the saved player in the camera now
  String? backFor; // the player whose back is being scanned
  Outfit? seen; // the clothes in the camera now
  bool clash = false; // set when two players could not be told apart
  bool partial = false; // aiming at someone who cannot be scanned: not standing or not all seen
  final _tops = <Look>[], _legs = <Look>[], _persons = <List<double>>[];
  int _seen = 0, _last = 0, _good = 0, _known = 0;
  String? _lastId;

  bool visible(int now) => body.isNotEmpty && now - _seen <= freshTime;

  void _restart() {
    scan = 0;
    _tops.clear();
    _legs.clear();
    _persons.clear();
  }

  static Look _average(List<Look> looks) =>
      [for (var i = 0; i < lookSize; i++) looks.fold(0.0, (a, l) => a + l[i]) / looks.length];

  static List<double>? _direction(List<List<double>> all) {
    if (all.isEmpty) return null;
    final sum = [for (var i = 0; i < all.first.length; i++) all.fold(0.0, (a, p) => a + p[i])];
    final length = sqrt(sum.fold(0.0, (a, v) => a + v * v));
    return length == 0 ? null : [for (final v in sum) v / length];
  }

  void scanBack(String? id) {
    backFor = id;
    current = null;
    _restart();
  }

  String? _recognise(Outfit look, int now) {
    // the player of a moment ago is kept more easily than a new one is found
    final last = _lastId;
    if (last != null && saved.containsKey(last) && now - _known <= hold) {
      final colour = Outfit(look.top, look.legs);
      if (look.person == null && colour.match(saved[last]!) >= keepLook) return last;
    }
    String? id;
    var best = sameLook;
    saved.forEach((other, known) {
      final score = look.match(known);
      if (score >= best) {
        best = score;
        id = other;
      }
    });
    return id;
  }

  /// one camera picture. Returns the id when a scan has just finished.
  /// [whole] is false when the person is not standing with the whole body in view.
  String? update(Body found, Outfit? look, Point<double> aim, Iterable<String> players, int now,
      {bool whole = true}) {
    final step = min(now - _last, 300);
    _last = now;
    body = found;
    seen = look;
    current = null;
    partial = false;
    if (found.isNotEmpty) _seen = now;
    if (backFor == null && look != null) {
      current = _recognise(look, now);
      if (current != null) {
        _lastId = current;
        _known = now;
      }
    }
    final left = players.where((id) => !saved.containsKey(id)).toList();
    final wanted = backFor != null || (current == null && left.isNotEmpty);
    final aimed = wanted && waiting == null && look != null && onBody(found, aim);
    partial = aimed && !whole;
    // another person under the aim starts the scan over
    final changed = aimed && _tops.isNotEmpty && alike(_average(_tops), look.top) < .4;
    if (current != null || waiting != null || !wanted || changed) _restart();
    if (!aimed || partial || changed) {
      if (scan > 0 && now - _good > slip) _restart();
      return null;
    }
    _good = now;
    scan = min(1.0, scan + step / scanTime);
    _tops.add(look.top);
    if (look.legs != null) _legs.add(look.legs!);
    if (look.person != null) _persons.add(look.person!);
    if (scan < 1) return null;
    final learned = Outfit(_average(_tops), _legs.isEmpty ? null : _average(_legs));
    learned.person = _direction(_persons);
    _restart();
    final back = backFor;
    if (back != null) {
      backFor = null;
      return _keepBack(back, learned) ? back : null;
    }
    if (left.length > 1) {
      waiting = learned;
      return null;
    }
    return _keep(left.first, learned) ? current = left.first : null;
  }

  void _forget(Iterable<String> ids) {
    ids.toList().forEach(saved.remove);
    current = null;
    _lastId = null;
    clash = true;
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
    _forget(twins);
    return false;
  }

  bool _keepBack(String id, Outfit look) {
    final front = saved[id];
    if (front == null) return false;
    final twins = [
      for (final e in saved.entries)
        if (e.key != id && e.value.confusable(look)) e.key
    ];
    if (twins.isEmpty) {
      front.back = look;
      return true;
    }
    _forget([...twins, id]);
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
    _forget([current!]);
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
