/// Tracés GPS des séances (fichiers FIT COROS, navigation) et segments façon Strava.
///
/// Les tracés sont rangés à part (files/gps/<id de séance>.json) pour garder state.json léger ;
/// state.json ne garde qu'un index (distance, emprise) et la liste des segments avec leurs efforts.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'coros.dart';
import 'features.dart' show J;
import 'fmt.dart';
import 'hike.dart';
import 'offline.dart' show tilesRoot;
import 'store.dart';

/// Types de séances qui ont un tracé GPS.
const gpsKinds = ['course', 'trail', 'ruck', 'marche', 'rando', 'velo'];

String? kindOf(J sess) => ((sess['efforts'] as List?)?.firstOrNull as Map?)?['t'] as String?;

bool gpsCapable(J sess) => '${sess['ext'] ?? ''}'.startsWith('coros:') && gpsKinds.contains(kindOf(sess)) && sess['routine'] == null;

/* ---------------- géométrie ---------------- */

/// Distance (m) du point q au segment ab et fraction t (projection locale plane).
(double, double) segProj(Pt q, Pt a, Pt b) {
  final k = math.cos(q.lat * math.pi / 180) * 111320.0;
  const m = 110540.0;
  final ax = (a.lon - q.lon) * k, ay = (a.lat - q.lat) * m;
  final bx = (b.lon - q.lon) * k, by = (b.lat - q.lat) * m;
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  var t = l2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / l2);
  t = t.clamp(0.0, 1.0);
  final x = ax + t * dx, y = ay + t * dy;
  return (math.sqrt(x * x + y * y), t);
}

/// Point situé à [x] mètres le long de la trace (altitude et temps interpolés).
Pt pointAt(List<Pt> p, List<double> d, double x) {
  if (p.isEmpty) return Pt(0, 0);
  if (x <= 0) return p.first;
  if (x >= d.last) return p.last;
  var lo = 0, hi = d.length - 1;
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (d[mid] <= x) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  final f = d[hi] == d[lo] ? 0.0 : (x - d[lo]) / (d[hi] - d[lo]);
  final a = p[lo], b = p[hi];
  double? lerp(num? u, num? v) => u == null || v == null ? null : u + (v - u) * f;
  final t = lerp(a.t, b.t);
  return Pt(a.lat + (b.lat - a.lat) * f, a.lon + (b.lon - a.lon) * f, lerp(a.ele, b.ele), t?.round());
}

/// Temps (s, fractionnaire) à [x] mètres.
double timeAt(List<Pt> p, List<double> d, double x) {
  var lo = 0, hi = d.length - 1;
  if (x <= 0) return (p.first.t ?? 0).toDouble();
  if (x >= d.last) return (p.last.t ?? 0).toDouble();
  while (hi - lo > 1) {
    final mid = (lo + hi) >> 1;
    if (d[mid] <= x) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  final f = d[hi] == d[lo] ? 0.0 : (x - d[lo]) / (d[hi] - d[lo]);
  return (p[lo].t ?? 0) + ((p[hi].t ?? 0) - (p[lo].t ?? 0)) * f;
}

/// Points tous les [step] mètres le long de la trace (extrémités comprises).
List<Pt> resample(List<Pt> p, double step) {
  if (p.length < 2) return [...p];
  final d = cumDist(p);
  final n = math.max(1, (d.last / step).ceil());
  return [for (var k = 0; k <= n; k++) pointAt(p, d, d.last * k / n)];
}

/// Morceau de trace entre a et b mètres.
List<Pt> slice(List<Pt> p, List<double> d, double a, double b) {
  final out = <Pt>[pointAt(p, d, a)];
  for (var k = 0; k < p.length; k++) {
    if (d[k] > a && d[k] < b) out.add(p[k]);
  }
  out.add(pointAt(p, d, b));
  return out;
}

List<double> bboxOf(List<Pt> p) {
  var a = 90.0, b = -90.0, c = 180.0, e = -180.0;
  for (final q in p) {
    a = math.min(a, q.lat);
    b = math.max(b, q.lat);
    c = math.min(c, q.lon);
    e = math.max(e, q.lon);
  }
  return [a, c, b, e];
}

bool bboxHas(List bb, Pt q, double m) {
  final dl = m / 110540, dn = m / (111320 * math.cos(q.lat * math.pi / 180));
  return q.lat >= (bb[0] as num) - dl && q.lat <= (bb[2] as num) + dl && q.lon >= (bb[1] as num) - dn && q.lon <= (bb[3] as num) + dn;
}

/* ---------------- statistiques d'une activité ---------------- */

class ActStats {
  final double km, up, down, moving, elapsed, maxKmh;
  final double? emin, emax;
  ActStats(this.km, this.up, this.down, this.moving, this.elapsed, this.maxKmh, this.emin, this.emax);
  double get paceSec => km > 0 && moving > 0 ? moving / km : 0;
  double get kmh => moving > 0 ? km / (moving / 3600) : 0;
}

ActStats actStats(J g) {
  final p = trackPts(g);
  final d = cumDist(p);
  var moving = 0.0, vmax = 0.0;
  for (var k = 1; k < p.length; k++) {
    final dt = (p[k].t ?? 0) - (p[k - 1].t ?? 0), dd = d[k] - d[k - 1];
    if (dt <= 0) continue;
    if (dd / dt >= .5) moving += dt;
  }
  // vitesse max lissée sur ~ 200 m
  var j = 0;
  for (var k = 0; k < p.length; k++) {
    while (j < p.length - 1 && d[j] - d[k] < 200) {
      j++;
    }
    final dt = (p[j].t ?? 0) - (p[k].t ?? 0);
    if (d[j] - d[k] >= 150 && dt > 0) vmax = math.max(vmax, (d[j] - d[k]) / dt * 3.6);
  }
  final el = p.length > 1 ? ((p.last.t ?? 0) - (p.first.t ?? 0)).toDouble() : 0.0;
  return ActStats(numOf(g['km']).toDouble(), numOf(g['up']).toDouble(), numOf(g['down']).toDouble(), moving == 0 ? el : moving, el, vmax,
      (g['emin'] as num?)?.toDouble(), (g['emax'] as num?)?.toDouble());
}

/// Vitesse (m/s) lissée sur ± [w] mètres, pour chaque point.
List<double> speeds(List<Pt> p, List<double> d, [double w = 60]) {
  final out = List<double>.filled(p.length, 0);
  var a = 0, b = 0;
  for (var k = 0; k < p.length; k++) {
    while (a < k && d[k] - d[a] > w) {
      a++;
    }
    while (b < p.length - 1 && d[b] - d[k] < w) {
      b++;
    }
    final dt = (p[b].t ?? 0) - (p[a].t ?? 0);
    out[k] = dt > 0 ? (d[b] - d[a]) / dt : 0;
  }
  return out;
}

String fmtPace(double secPerKm) {
  if (!secPerKm.isFinite || secPerKm <= 0 || secPerKm > 3600) return '–';
  final s = secPerKm.round();
  return '${s ~/ 60}:${pad2(s % 60)}';
}

String fmtDur(num sec) {
  final s = sec.round();
  if (s >= 3600) return '${s ~/ 3600}:${pad2(s % 3600 ~/ 60)}:${pad2(s % 60)}';
  return '${s ~/ 60}:${pad2(s % 60)}';
}

/* ---------------- segments ---------------- */

/// Passages (début m, fin m, durée s) de la trace [a] sur le segment [seg].
/// Le parcours doit passer près du départ (< 25 m), suivre tout le segment (< 35 m tous les 20 m)
/// dans le bon sens, puis passer près de l'arrivée, sur une distance proche de celle du segment.
List<(double, double, double)> matchSegment(List<Pt> seg, List<Pt> a) {
  final out = <(double, double, double)>[];
  if (seg.length < 2 || a.length < 2 || a.every((x) => x.t == null || x.t == 0)) return out;
  final sd = cumDist(seg);
  final len = sd.last;
  final q = resample(seg, 20);
  final da = cumDist(a);

  // plus proche approche de q sur a, entre les indices i0 et i1
  (double, double, int) near(Pt x, int i0, int i1) {
    var bd = double.infinity, ba = 0.0, bi = i0;
    for (var k = i0; k < i1 && k < a.length - 1; k++) {
      final (dd, t) = segProj(x, a[k], a[k + 1]);
      if (dd < bd) {
        bd = dd;
        ba = da[k] + (da[k + 1] - da[k]) * t;
        bi = k;
      }
    }
    return (bd, ba, bi);
  }

  // départs possibles : minima locaux de distance au départ du segment
  final cands = <int>[];
  var inWin = false, best = double.infinity, bestK = 0;
  for (var k = 0; k < a.length - 1; k++) {
    final (dd, _) = segProj(q.first, a[k], a[k + 1]);
    if (dd < 25) {
      if (!inWin || dd < best) {
        best = dd;
        bestK = k;
      }
      inWin = true;
    } else if (inWin) {
      cands.add(bestK);
      inWin = false;
      best = double.infinity;
    }
  }
  if (inWin) cands.add(bestK);

  var after = -1.0;
  for (final c in cands) {
    final (_, s0, i0) = near(q.first, c, c + 1);
    if (s0 <= after) continue;
    var cur = i0, prev = s0, ok = true;
    for (var j = 1; j < q.length; j++) {
      final lim = s0 + j * 20 * 1.6 + 250;
      var i1 = cur;
      while (i1 < a.length - 1 && da[i1] < lim) {
        i1++;
      }
      final (dd, al, ki) = near(q[j], cur, i1 + 1);
      if (dd > 35 || al < prev - 40) {
        ok = false;
        break;
      }
      cur = ki;
      prev = math.max(prev, al);
    }
    if (!ok) continue;
    final s1 = prev;
    final l = s1 - s0;
    if (l < len * .85 - 30 || l > len * 1.25 + 60) continue;
    final sec = timeAt(a, da, s1) - timeAt(a, da, s0);
    if (sec <= 0) continue;
    out.add((s0, s1, sec));
    after = s1;
  }
  return out;
}

/// Pente (%) d'un segment et pente maxi sur 100 m.
(double, double) gradeOf(List<Pt> p) {
  final d = cumDist(p), e = smoothEle(p);
  if (d.isEmpty || d.last < 1 || e.first.isNaN || e.last.isNaN) return (0, 0);
  final avg = (e.last - e.first) / d.last * 100;
  var mx = 0.0, j = 0;
  for (var k = 0; k < p.length; k++) {
    while (j < p.length - 1 && d[j] - d[k] < 100) {
      j++;
    }
    if (d[j] - d[k] >= 80 && !e[j].isNaN && !e[k].isNaN) mx = math.max(mx, (e[j] - e[k]) / (d[j] - d[k]) * 100);
  }
  return (avg, mx);
}

J makeSegment(String name, List<Pt> part, {String? from}) {
  final g = makeTrack(name, part, src: 'seg');
  final (avg, mx) = gradeOf(trackPts(g));
  return g
    ..remove('t')
    ..remove('fav')
    ..remove('added')
    ..remove('date')
    ..remove('sid')
    ..['created'] = isoDate(DateTime.now())
    ..['from'] = from
    ..['grade'] = (avg * 10).round() / 10
    ..['gmax'] = (mx * 10).round() / 10
    ..['star'] = false
    ..['eff'] = <dynamic>[];
}

/// Effort : séance, durée, position dans l'activité.
class Effort {
  final J seg, sess;
  final double sec, a, b;
  Effort(this.seg, this.sess, this.sec, this.a, this.b);
  String get kind => kindOf(sess) ?? '';
  String get date => '${sess['date']}';
}

/* ---------------- stockage ---------------- */

class Gps {
  static final Gps I = Gps._();
  Gps._();
  Store? store;
  final _mem = <String, J>{};

  /// Prévient l'interface quand un tracé arrive ou que les segments changent.
  final tick = ValueNotifier<int>(0);
  final _busy = <String>{};
  bool syncing = false;
  int syncDone = 0, syncTotal = 0;

  J get idx => (store!.st['gpsIdx'] ??= <String, dynamic>{}) as J;
  List<J> get segments => [for (final x in (store!.st['segments'] ??= <dynamic>[]) as List) (x as Map).cast<String, dynamic>()];

  J? mem(String sid) => _mem[sid];

  /// Aperçu web : tracé gardé en mémoire seulement.
  void seed(String sid, J g) {
    _mem[sid] = g;
    idx[sid] = <String, dynamic>{'km': g['km'], 'up': g['up'], 'bb': bboxOf(trackPts(g)), 'n': trackPts(g).length};
  }

  bool has(String sid) => idx[sid] is Map && (idx[sid] as Map)['none'] != true;
  bool none(String sid) => idx[sid] is Map && (idx[sid] as Map)['none'] == true;
  bool busy(String sid) => _busy.contains(sid);

  File? _file(String sid) => kIsWeb || tilesRoot == null ? null : File('$tilesRoot/gps/${sid.replaceAll(RegExp(r'[^\w-]'), '_')}.json');

  Future<J?> load(String sid) async {
    if (_mem.containsKey(sid)) return _mem[sid];
    final f = _file(sid);
    if (f == null || !await f.exists()) return null;
    try {
      final j = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
      if (_mem.length > 40) _mem.remove(_mem.keys.first);
      return _mem[sid] = j;
    } catch (_) {
      return null;
    }
  }

  /// Enregistre le tracé d'une séance, puis cherche ses passages sur les segments.
  Future<void> put(String sid, List<Pt> raw, {String src = 'coros', bool dem = false}) async {
    var g = makeTrack('', raw, src: src, sid: sid);
    if (dem) {
      // altitude du GPS du téléphone peu fiable : on prend le relief (Open-Meteo) si le réseau le permet
      final g2 = makeTrack('', [for (final x in raw) Pt(x.lat, x.lon, null, x.t)..hr = x.hr], src: src, sid: sid);
      try {
        if (await fillElevation(g2)) {
          restat(g2);
          g = g2;
        }
      } catch (_) {}
    }
    _mem[sid] = g;
    final f = _file(sid);
    if (f != null) {
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(g));
    }
    idx[sid] = <String, dynamic>{'km': g['km'], 'up': g['up'], 'bb': bboxOf(trackPts(g)), 'n': trackPts(g).length, 'be': bestOf(trackPts(g))};
    await matchActivity(sid);
    store!.save();
    tick.value++;
  }

  Future<void> drop(String sid) async {
    idx.remove(sid);
    _mem.remove(sid);
    try {
      await _file(sid)?.delete();
    } catch (_) {}
    for (final sg in segments) {
      (sg['eff'] as List).removeWhere((e) => (e as Map)['sid'] == sid);
    }
    store!.save();
    tick.value++;
  }

  /// Quota COROS : 50 fichiers FIT par 24 h ; on s'arrête à 45.
  bool quotaOk() {
    final q = (store!.st['gpsQuota'] ??= <String, dynamic>{}) as Map;
    if (q['d'] != isoDate(DateTime.now())) {
      q['d'] = isoDate(DateTime.now());
      q['n'] = 0;
    }
    return numOf(q['n']) < 45;
  }

  void _count() {
    final q = store!.st['gpsQuota'] as Map;
    q['n'] = numOf(q['n']) + 1;
  }

  /// Récupère le tracé COROS d'une séance. Renvoie un message d'erreur, ou null si c'est bon.
  Future<String?> fetch(J sess) async {
    final s = store!;
    final sid = sess['id'] as String;
    final fr = s.lang == 'fr';
    if (has(sid)) return null;
    if (!Coros.I.has || s.coros['on'] != true) return fr ? 'Connecte COROS dans Réglages pour voir le tracé.' : 'Connect COROS in Settings to see the route.';
    if (!quotaOk()) return fr ? 'Limite COROS atteinte (50 tracés par jour). Réessaie demain.' : 'COROS limit reached (50 routes a day). Try tomorrow.';
    if (_busy.contains(sid)) return null;
    _busy.add(sid);
    tick.value++;
    try {
      _count();
      final p = await Coros.I.trackOf(sess);
      if (p.length < 10) {
        idx[sid] = <String, dynamic>{'none': true, 'at': isoDate(DateTime.now())};
        s.save();
        return fr ? "COROS n'a pas de tracé GPS pour cette séance (activité en salle ?)." : 'COROS has no GPS route for this session (indoor?).';
      }
      await put(sid, p);
      return null;
    } on CxError catch (e) {
      return e.auth ? (fr ? 'Reconnecte COROS dans Réglages.' : 'Reconnect COROS in Settings.') : e.msg;
    } catch (e) {
      return fr ? 'Tracé indisponible ($e)' : 'Route unavailable ($e)';
    } finally {
      _busy.remove(sid);
      tick.value++;
    }
  }

  /// Récupère les tracés des séances COROS récentes qui n'en ont pas (pour l'historique des segments).
  Future<int> syncRecent({int days = 60, int max = 40}) async {
    final s = store!;
    if (syncing) return 0;
    final from = isoDate(DateTime.now().subtract(Duration(days: days)));
    final todo = s.sessions.where((x) => gpsCapable(x) && !idx.containsKey(x['id']) && '${x['date']}'.compareTo(from) >= 0).toList()
      ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
    syncing = true;
    syncDone = 0;
    syncTotal = math.min(todo.length, max);
    tick.value++;
    var n = 0;
    for (final x in todo.take(max)) {
      if (!quotaOk() || !syncing) break;
      if (await fetch(x) == null && has(x['id'] as String)) n++;
      syncDone++;
      tick.value++;
    }
    syncing = false;
    tick.value++;
    return n;
  }

  /// Après une synchro COROS : tracés des nouvelles séances (5 au plus) et records battus.
  Future<List<String>> autoNew() async {
    final s = store;
    if (s == null || s.coros['on'] != true || !s.f('gps')) return [];
    final from = isoDate(DateTime.now().subtract(const Duration(days: 3)));
    final todo = s.sessions.where((x) => gpsCapable(x) && !idx.containsKey(x['id']) && '${x['date']}'.compareTo(from) >= 0).take(5).toList();
    final prs = <String>[];
    for (final x in todo) {
      if (await fetch(x) != null) continue;
      for (final e in effortsOf(x['id'] as String)) {
        final r = rankOf(e);
        if (r.$1 == 1 && r.$2 > 1 && s.f('segs')) prs.add('${e.seg['name']}');
      }
    }
    return prs;
  }

  /* ---- efforts ---- */

  Future<void> matchActivity(String sid) async {
    final g = await load(sid);
    if (g == null) return;
    final a = trackPts(g);
    final bb = bboxOf(a);
    for (final sg in segments) {
      final sp = trackPts(sg);
      final l = sg['eff'] as List;
      l.removeWhere((e) => (e as Map)['sid'] == sid);
      if (sp.isEmpty || !bboxHas(bb, sp.first, 40) || !bboxHas(bb, sp.last, 40)) continue;
      for (final (s0, s1, sec) in matchSegment(sp, a)) {
        l.add(<String, dynamic>{'sid': sid, 'sec': (sec * 10).round() / 10, 'a': s0.round(), 'b': s1.round()});
      }
    }
  }

  /// Cherche tous les passages d'un segment dans les tracés enregistrés.
  Future<int> matchSegmentAll(J sg) async {
    final sp = trackPts(sg);
    final l = sg['eff'] as List..clear();
    if (sp.isEmpty) return 0;
    for (final e in idx.entries.toList()) {
      final v = e.value;
      if (v is! Map || v['none'] == true || v['bb'] is! List) continue;
      if (!bboxHas(v['bb'] as List, sp.first, 40) || !bboxHas(v['bb'] as List, sp.last, 40)) continue;
      final g = await load(e.key);
      if (g == null) continue;
      for (final (s0, s1, sec) in matchSegment(sp, trackPts(g))) {
        l.add(<String, dynamic>{'sid': e.key, 'sec': (sec * 10).round() / 10, 'a': s0.round(), 'b': s1.round()});
      }
    }
    store!.save();
    tick.value++;
    return l.length;
  }

  J? sessionById(String sid) => store!.sessions.where((x) => x['id'] == sid).firstOrNull;

  /// Efforts d'un segment (séances encore présentes), du plus rapide au plus lent.
  List<Effort> effortsOn(J sg, {String? kind}) {
    final out = <Effort>[];
    for (final e in (sg['eff'] as List? ?? const [])) {
      final m = e as Map;
      final ss = sessionById('${m['sid']}');
      if (ss == null) continue;
      final ef = Effort(sg, ss, numOf(m['sec']).toDouble(), numOf(m['a']).toDouble(), numOf(m['b']).toDouble());
      if (kind == null || ef.kind == kind) out.add(ef);
    }
    out.sort((a, b) => a.sec.compareTo(b.sec));
    return out;
  }

  /// Efforts réalisés pendant une séance.
  List<Effort> effortsOf(String sid) {
    final out = <Effort>[];
    final ss = sessionById(sid);
    if (ss == null) return out;
    for (final sg in segments) {
      for (final e in (sg['eff'] as List? ?? const [])) {
        final m = e as Map;
        if (m['sid'] == sid) out.add(Effort(sg, ss, numOf(m['sec']).toDouble(), numOf(m['a']).toDouble(), numOf(m['b']).toDouble()));
      }
    }
    out.sort((a, b) => a.a.compareTo(b.a));
    return out;
  }

  /// Rang de l'effort parmi ceux du même type de séance (1 = record), et nombre d'efforts.
  (int, int) rankOf(Effort e) {
    final l = effortsOn(e.seg, kind: e.kind);
    final r = l.indexWhere((x) => x.sess['id'] == e.sess['id'] && (x.a - e.a).abs() < 1);
    return (r + 1, l.length);
  }
}

/* ---------------- fréquence cardiaque et calories ---------------- */

class HrStats {
  final int avg, max, hrMax;
  final List<double> zones; // secondes en zone 1 à 5
  HrStats(this.avg, this.max, this.hrMax, this.zones);
}

/// FC maxi : réglée par l'utilisateur, sinon formule de Tanaka (208 − 0,7 × âge),
/// relevée si une séance a déjà dépassé cette valeur.
int hrMaxOf(Store s, [int seen = 0]) {
  final set = numOf(s.me['hrmax']).toInt();
  if (set >= 120) return set;
  final age = numOf(s.me['age'] ?? 25).toDouble();
  return math.max((208 - .7 * age).round(), seen);
}

/// Bornes des zones en % de la FC maxi.
const hrZonePct = [.5, .6, .7, .8, .9];

HrStats? hrStats(List<Pt> p, Store s) {
  if (p.where((x) => x.hr != null).length < 10) return null;
  var sum = 0.0, dur = 0.0, mx = 0;
  for (final x in p) {
    if ((x.hr ?? 0) > mx) mx = x.hr!;
  }
  final hm = hrMaxOf(s, mx);
  final z = List<double>.filled(5, 0);
  for (var k = 1; k < p.length; k++) {
    final h = p[k].hr ?? p[k - 1].hr;
    final dt = math.min(30, (p[k].t ?? 0) - (p[k - 1].t ?? 0));
    if (h == null || dt <= 0) continue;
    sum += h * dt;
    dur += dt;
    final f = h / hm;
    var zi = -1;
    for (var j = 0; j < 5; j++) {
      if (f >= hrZonePct[j]) zi = j;
    }
    if (zi >= 0) z[zi] += dt;
  }
  if (dur == 0) return null;
  return HrStats((sum / dur).round(), mx, hm, z);
}

/// Dépense énergétique (kcal).
/// Marche, rando, ruck : équation de Pandolf (poids du corps W, charge L, vitesse V, pente G en %).
/// Course et trail (ou au-delà de 2,2 m/s) : équation ACSM de la course, avec la charge éventuelle.
/// Vélo : non calculé (null).
double? kcalOf(List<Pt> p, {required double bw, double load = 0, required String? kind}) {
  if (kind == 'velo' || p.length < 3 || (p.last.t ?? 0) <= 0) return null;
  final d = cumDist(p);
  final e = smoothEle(p);
  final w = bw.clamp(35, 200).toDouble(), l = load.clamp(0, 80).toDouble();
  final run = kind == 'course' || kind == 'trail';
  var kcal = 0.0;
  for (var k = 1; k < p.length; k++) {
    final dt = ((p[k].t ?? 0) - (p[k - 1].t ?? 0)).toDouble();
    if (dt <= 0) continue;
    final dd = d[k] - d[k - 1];
    final v = dt > 60 ? 0.0 : dd / dt; // longue coupure : arrêt
    final gr = dd > 1 && !e[k].isNaN && !e[k - 1].isNaN ? ((e[k] - e[k - 1]) / dd).clamp(-.3, .3) : 0.0;
    final t = math.min(dt, 120.0);
    if (run || v > 2.2) {
      final vm = v * 60;
      final vo2 = .2 * vm + .9 * vm * math.max(0, gr) + 3.5; // ml/kg/min
      kcal += vo2 * (w + l) / 1000 * 5 * t / 60;
    } else {
      final g = math.max(0, gr) * 100;
      final m = 1.5 * w + 2 * (w + l) * math.pow(l / w, 2) + (w + l) * (1.5 * v * v + .35 * v * g); // watts
      kcal += m * t / 4184;
    }
  }
  return kcal;
}

/* ---------------- sauvegarde complète ---------------- */

/// Sauvegarde : tout l'état, plus les tracés GPS des séances (rangés à part sur le téléphone).
Future<String> fullExport(Store s) async {
  final g = <String, dynamic>{};
  for (final sid in Gps.I.idx.keys.toList()) {
    if (!Gps.I.has(sid)) continue;
    final x = await Gps.I.load(sid);
    if (x != null) g[sid] = x;
  }
  return jsonEncode({...s.st, if (g.isNotEmpty) 'gpsData': g});
}

/// Restaure une sauvegarde (avec ses tracés GPS s'il y en a).
Future<bool> fullImport(Store s, String raw) async {
  if (!s.importJson(raw)) return false;
  final g = s.st.remove('gpsData');
  if (g is Map) {
    for (final e in g.entries) {
      final f = Gps.I._file('${e.key}');
      if (f == null) {
        Gps.I._mem['${e.key}'] = (e.value as Map).cast<String, dynamic>();
        continue;
      }
      try {
        await f.parent.create(recursive: true);
        await f.writeAsString(jsonEncode(e.value));
      } catch (_) {}
    }
  }
  s.save();
  Gps.I.tick.value++;
  return true;
}

/* ---------------- meilleurs efforts (1 km, 5 km…) ---------------- */

const bestDists = [1000, 5000, 10000, 21097, 42195];

String bestLabel(int m, bool fr) => switch (m) {
      1000 => '1 km',
      5000 => '5 km',
      10000 => '10 km',
      21097 => fr ? 'Semi' : 'Half',
      42195 => 'Marathon',
      _ => '${m ~/ 1000} km',
    };

/// Temps le plus court (s) pour couvrir chaque distance de [bestDists] dans la trace.
Map<String, double> bestOf(List<Pt> p) {
  final out = <String, double>{};
  if (p.length < 3 || (p.last.t ?? 0) <= 0) return out;
  final d = cumDist(p);
  for (final dist in bestDists) {
    if (d.last < dist) break;
    var best = double.infinity;
    for (var k = 0; k < p.length; k++) {
      final end = d[k] + dist;
      if (end > d.last) break;
      final sec = timeAt(p, d, end) - (p[k].t ?? 0);
      if (sec > 0 && sec < best) best = sec;
    }
    // garde-fou contre un GPS fou : plus rapide que 2:20 /km, on ignore
    if (best.isFinite && best / (dist / 1000) >= 140) out['$dist'] = (best * 10).round() / 10;
  }
  return out;
}

class BestRow {
  final int dist;
  final double sec;
  final J sess;
  BestRow(this.dist, this.sec, this.sess);
}

extension GpsBest on Gps {
  /// Calcule les meilleurs efforts manquants (tracés enregistrés avant cette fonction).
  Future<void> ensureBest() async {
    var changed = false;
    for (final e in idx.entries.toList()) {
      final v = e.value;
      if (v is! Map || v['none'] == true || v['be'] != null) continue;
      final g = await load(e.key);
      if (g == null) continue;
      v['be'] = bestOf(trackPts(g));
      changed = true;
    }
    if (changed) {
      store!.save();
      tick.value++;
    }
  }

  /// Meilleurs temps sur une distance, pour un type de séance, du plus rapide au plus lent.
  List<BestRow> bestList(int dist, String kind) {
    final out = <BestRow>[];
    for (final e in idx.entries) {
      final v = e.value;
      if (v is! Map || v['be'] is! Map) continue;
      final sec = (v['be'] as Map)['$dist'];
      if (sec == null) continue;
      final ss = sessionById(e.key);
      if (ss == null || kindOf(ss) != kind) continue;
      out.add(BestRow(dist, numOf(sec).toDouble(), ss));
    }
    out.sort((a, b) => a.sec.compareTo(b.sec));
    return out;
  }

  /// Types de séances qui ont des meilleurs efforts.
  List<String> bestKinds() {
    final ks = <String>{};
    for (final e in idx.entries) {
      final v = e.value;
      if (v is! Map || v['be'] is! Map || (v['be'] as Map).isEmpty) continue;
      final ss = sessionById(e.key);
      final k = ss == null ? null : kindOf(ss);
      if (k != null) ks.add(k);
    }
    return [for (final k in gpsKinds) if (ks.contains(k)) k];
  }

  /// Tous les tracés (pour « Ma carte »), filtrés par type et par date de début.
  Future<List<(J, J)>> loadAll({String? kind, String? from}) async {
    final out = <(J, J)>[];
    for (final e in idx.entries.toList()) {
      final v = e.value;
      if (v is! Map || v['none'] == true) continue;
      final ss = sessionById(e.key);
      if (ss == null) continue;
      if (kind != null && kindOf(ss) != kind) continue;
      if (from != null && '${ss['date']}'.compareTo(from) < 0) continue;
      final g = await load(e.key);
      if (g != null) out.add((ss, g));
    }
    return out;
  }
}
