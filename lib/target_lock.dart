import 'dart:math';

// Scan a person once, remember the colours of their clothes, know them again. No Flutter here, so it can be tested alone.
// Points are screen points; times are milliseconds.

typedef Body = Map<String, Point<double>>;

const scanTime = 1200, freshTime = 400;
// a locked player: the model looks again this often, and it takes this many
// bad pictures out of the last few to let go
const recheck = 1000, voteSize = 5, voteOut = 3;
// a person is a saved player from this likeness; a new scan this close to another is refused
const sameLook = .66, keepLook = .55, sameLegs = .45, tooClose = .6;
// the recognition model: below this it is another person, above this surely the same one
const otherPerson = .65, samePerson = .85;
// a doubtful model is overruled only by clothes this alike
const sureLook = .8;
// a scan survives a slip of the aim or a lost picture this long; a locked player too
const slip = 500, hold = 800;

Point<double> _mid(Point<double> a, Point<double> b) => Point((a.x + b.x) / 2, (a.y + b.y) / 2);

/// true when the aiming point is on the head
bool onHead(Body body, Point<double> aim, {double assist = 1}) {
  final ls = body['leftShoulder'], rs = body['rightShoulder'];
  if (ls == null || rs == null) return false;
  final chest = _mid(ls, rs);
  final lh = body['leftHip'], rh = body['rightHip'];
  final hips = lh != null && rh != null ? _mid(lh, rh) : null;
  final trunk = hips != null ? chest.distanceTo(hips) : 0.0;
  final width = max(max(ls.distanceTo(rs), trunk * .6), 30.0);
  // from the face and ears when seen, else above the shoulders (turned away)
  final face = [
    for (final n in ['nose', 'leftEye', 'rightEye', 'leftEar', 'rightEar'])
      if (body[n] != null) body[n]!
  ];
  final Point<double> head;
  if (face.isNotEmpty) {
    head = face.reduce((a, b) => a + b) * (1 / face.length);
  } else {
    final up = hips != null && trunk > 0 ? (chest - hips) * (1 / trunk) : const Point(0.0, -1.0);
    head = chest + up * (width * .62);
  }
  return aim.distanceTo(head) < width * .42 * assist;
}

/// true only when the aiming point is on the body itself. [assist] above 1 widens
/// the head, arms and legs (never the trunk): used for shots, not for scanning.
bool onBody(Body body, Point<double> aim, {double assist = 1}) {
  final ls = body['leftShoulder'], rs = body['rightShoulder'];
  if (ls == null || rs == null) return false;
  final chest = _mid(ls, rs);
  final lh = body['leftHip'], rh = body['rightHip'];
  final hips = lh != null && rh != null ? _mid(lh, rh) : null;
  // seen from the side the shoulders look narrow, so the height of the trunk counts too
  final trunk = hips != null ? chest.distanceTo(hips) : 0.0;
  final width = max(max(ls.distanceTo(rs), trunk * .6), 30.0);
  bool near(Point<double>? a, Point<double>? b, double r) {
    if (a == null || b == null) return false;
    final dx = b.x - a.x, dy = b.y - a.y, len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : (((aim.x - a.x) * dx + (aim.y - a.y) * dy) / len).clamp(0.0, 1.0);
    return aim.distanceTo(Point(a.x + dx * t, a.y + dy * t)) < r;
  }

  if (onHead(body, aim, assist: assist)) return true;

  // chest and stomach
  if (near(chest, hips ?? Point(chest.x, chest.y + width), width * .62)) return true;
  // each limb is a wide band, as thick as that part of the body
  const limbs = [
    ('leftShoulder', 'leftElbow', .23), ('rightShoulder', 'rightElbow', .23),
    ('leftElbow', 'leftWrist', .19), ('rightElbow', 'rightWrist', .19),
    ('leftHip', 'leftKnee', .29), ('rightHip', 'rightKnee', .29),
    ('leftKnee', 'leftAnkle', .22), ('rightKnee', 'rightAnkle', .22),
  ];
  if (limbs.any((l) => near(body[l.$1], body[l.$2], width * l.$3 * assist))) return true;
  // the hands, a little past the wrists
  for (final side in ['left', 'right']) {
    final elbow = body['${side}Elbow'], wrist = body['${side}Wrist'];
    if (elbow != null && wrist != null &&
        near(wrist, wrist + (wrist - elbow) * .3, width * .19 * assist)) {
      return true;
    }
  }
  return false;
}

/// the frame around a body, with room for the top of the head and the feet. Never drawn.
bool inFrame(Body body, Point<double> aim) {
  final ls = body['leftShoulder'], rs = body['rightShoulder'];
  if (ls == null || rs == null) return false;
  final pad = max(ls.distanceTo(rs), 30.0) * .25;
  final x = body.values.map((p) => p.x), y = body.values.map((p) => p.y);
  return aim.x >= x.reduce(min) - pad &&
      aim.x <= x.reduce(max) + pad &&
      aim.y >= y.reduce(min) - pad * 2 &&
      aim.y <= y.reduce(max) + pad;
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

  double? _likeness(Outfit other) {
    final mine = person, theirs = other.person;
    if (mine == null || theirs == null) return null;
    var same = 0.0;
    for (var i = 0; i < mine.length; i++) {
      same += mine[i] * theirs[i];
    }
    return same;
  }

  double _one(Outfit other, double low) {
    final colour = _colour(other);
    final same = _likeness(other);
    if (same == null) return colour;
    if (same < low) return same >= low - .15 && colour >= sureLook ? colour : 0;
    return same >= samePerson && colour >= keepLook ? max(colour, sameLook) : colour;
  }

  /// is this the saved [other], seen from the front or from behind? Hidden legs are not judged.
  double match(Outfit other, [double low = otherPerson]) =>
      other.sides.map((side) => _one(side, low)).reduce(max);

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
  int _seen = 0, _last = 0, _good = 0, _known = 0, _checked = 0;
  String? _lastId;
  final _votes = <bool>[]; // did the last pictures agree with the locked player?
  Point<double>? _spot; // where the locked player was, and how big
  double _size = 0;
  /// should the recognition model look at this picture?
  bool needsCheck(int now) =>
      current == null || now - _checked >= recheck || (_votes.isNotEmpty && !_votes.last);

  /// the model's line between two persons: higher when the saved players look
  /// alike to it, lower when they are clearly different
  double get modelLine {
    var closest = -1.0;
    final all = saved.values.toList();
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        for (final a in all[i].sides) {
          for (final b in all[j].sides) {
            closest = max(closest, a._likeness(b) ?? -1.0);
          }
        }
      }
    }
    return closest < 0 ? otherPerson : (closest + .07).clamp(.6, .75);
  }

  /// start following a player
  void _lock(Body found, String id, int now) {
    final ls = found['leftShoulder'], rs = found['rightShoulder'];
    if (ls == null || rs == null) return;
    final lh = found['leftHip'], rh = found['rightHip'];
    final spot = _mid(ls, rs);
    final trunk = lh != null && rh != null ? spot.distanceTo(_mid(lh, rh)) : 0.0;
    _spot = spot;
    _size = max(max(ls.distanceTo(rs), trunk * .6), 30.0);
    _lastId = id;
    _known = now;
  }

  /// keeps the locked player while the body moves smoothly, unless most of the
  /// last pictures say it is someone else
  String? _track(Body found, Outfit look, int now) {
    final ls = found['leftShoulder'], rs = found['rightShoulder'];
    if (ls == null || rs == null) return null;
    final spot = _mid(ls, rs);
    final lh = found['leftHip'], rh = found['rightHip'];
    final trunk = lh != null && rh != null ? spot.distanceTo(_mid(lh, rh)) : 0.0;
    final size = max(max(ls.distanceTo(rs), trunk * .6), 30.0);
    var id = _lastId;
    final followed = id != null &&
        saved.containsKey(id) &&
        now - _known <= hold &&
        _spot != null &&
        spot.distanceTo(_spot!) < _size * 1.2 &&
        size > _size * .7 &&
        size < _size * 1.4;
    if (look.person != null) _checked = now;
    if (followed) {
      final known = saved[id]!;
      final likes = [for (final side in known.sides) look._likeness(side)];
      final sure = likes.any((l) => l == null || l >= modelLine - .15);
      _votes.add(sure && Outfit(look.top, look.legs).match(known) >= keepLook);
      if (_votes.length > voteSize) _votes.removeAt(0);
      if (_votes.where((v) => !v).length >= voteOut) id = null;
    } else {
      _votes.clear();
      // the movement broke while locked: clothes alone are not enough, so this
      // picture is skipped and the model looks at the next one
      final broke = id != null && look.person == null && now - _known <= hold;
      id = broke ? null : _recognise(look);
    }
    if (id == null) {
      _votes.clear();
      _lastId = null;
    } else {
      _lock(found, id, now);
    }
    return id;
  }

  // where the arms, legs and head are for a shot, and how fast the person moves
  Body _shot = const {};
  Point<double> _speed = const Point(0, 0); // points a millisecond
  Point<double>? _centre;
  int _taken = 0;

  void _follow(Body found, Body? shot, int taken) {
    _shot = shot ?? found;
    final ls = found['leftShoulder'], rs = found['rightShoulder'];
    final centre = ls != null && rs != null ? _mid(ls, rs) : null;
    final dt = taken - _taken;
    _speed = const Point(0, 0);
    if (centre != null && _centre != null && dt > 0 && dt <= 600) {
      final moved = centre - _centre!;
      // a jump wider than the body is another person or a wrong reading
      if (moved.magnitude < max(ls!.distanceTo(rs!) * 1.5, 45)) _speed = moved * (1 / dt);
    }
    _centre = centre;
    _taken = taken;
  }

  int fresh = freshTime; // longer on a slow phone
  bool visible(int now) => body.isNotEmpty && now - _seen <= fresh;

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

  String? _recognise(Outfit look) {
    String? id;
    var best = sameLook;
    saved.forEach((other, known) {
      final score = look.match(known, modelLine);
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
      {bool whole = true, Body? shot, int? taken}) {
    _follow(found, shot, taken ?? now);
    final step = min(now - _last, 300);
    _last = now;
    body = found;
    seen = look;
    current = null;
    partial = false;
    if (found.isNotEmpty) _seen = now;
    if (backFor == null && look != null) {
      current = _track(found, look, now);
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
    if (!_keep(left.first, learned)) return null;
    _votes.clear();
    _lock(found, left.first, _checked = now);
    return current = left.first;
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
    if (look == null || !_keep(id, look)) return false;
    _votes.clear();
    _lock(body, id, _checked = _last);
    return true;
  }

  /// the shooter says the recognised person is really another player: the clothes are alike
  void notThem() {
    if (current == null) return;
    _forget([current!]);
  }

  /// would a shot fired now land on the head?
  bool headShot(Point<double> aim, int now) {
    if (under(aim, now) == null) return false;
    final lead = _speed * min(max(now - _taken, 0), 220).toDouble();
    return onHead(_shot, aim - lead, assist: 1.18);
  }

  /// the scanned player that a shot fired now would hit, if any
  String? under(Point<double> aim, int now) {
    if (!visible(now)) return null;
    // the picture is a little old: look where the person has moved to since
    final lead = _speed * min(max(now - _taken, 0), 220).toDouble();
    // anywhere inside the hidden frame around the person counts
    return inFrame(_shot, aim - lead) ? current : null;
  }
}

/// Holds each shot until a picture taken after it shows the same player still under the aim,
/// so a quick turn onto someone or something else does not hurt the scanned one.
class Shots {
  final _held = <({String id, int damage, int at})>[];
  int window = 600; // longer on a slow phone

  void fire(String id, int damage, int at) => _held.add((id: id, damage: damage, at: at));

  /// [taken] is when the picture was taken, [seen] the player under the aim in it.
  Map<String, int> confirm(String? seen, int taken) {
    final hits = <String, int>{};
    _held.removeWhere((s) {
      if (s.at > taken) return false;
      if (s.id == seen && taken - s.at <= window) hits[s.id] = (hits[s.id] ?? 0) + s.damage;
      return true;
    });
    return hits;
  }
}
