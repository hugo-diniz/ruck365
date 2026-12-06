/// Randonnée : traces GPX ou COROS, distance, dénivelé, profil, km par km, durée estimée, météo.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:io' show HttpClient;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'features.dart' show J;
import 'fmt.dart';

// J vient de features.dart

class Pt {
  final double lat, lon;
  double? ele;
  final int? t; // secondes depuis le début (traces enregistrées)
  int? hr; // fréquence cardiaque (fichiers FIT)
  Pt(this.lat, this.lon, [this.ele, this.t]);
}

/* ---------------- géométrie ---------------- */

double distM(Pt a, Pt b) {
  const r = 6371000.0;
  final p1 = a.lat * math.pi / 180, p2 = b.lat * math.pi / 180;
  final dp = p2 - p1, dl = (b.lon - a.lon) * math.pi / 180;
  final h = math.sin(dp / 2) * math.sin(dp / 2) + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(h)));
}

/// Distance cumulée (m) à chaque point.
List<double> cumDist(List<Pt> p) {
  final d = <double>[0];
  for (var i = 1; i < p.length; i++) {
    d.add(d[i - 1] + distM(p[i - 1], p[i]));
  }
  return d;
}

/// Altitudes lissées (moyenne glissante) pour un dénivelé réaliste.
List<double> smoothEle(List<Pt> p) {
  final e = [for (final x in p) x.ele ?? double.nan];
  final out = <double>[];
  for (var i = 0; i < e.length; i++) {
    double s = 0;
    var n = 0;
    for (var k = math.max(0, i - 2); k <= math.min(e.length - 1, i + 2); k++) {
      if (!e[k].isNaN) {
        s += e[k];
        n++;
      }
    }
    out.add(n == 0 ? double.nan : s / n);
  }
  return out;
}

/// D+ et D− avec un seuil de 3 m (évite de compter le bruit du GPS).
(double, double) climb(List<double> e) {
  double up = 0, down = 0;
  double? ref;
  for (final v in e) {
    if (v.isNaN) continue;
    if (ref == null) {
      ref = v;
      continue;
    }
    final d = v - ref;
    if (d >= 3) {
      up += d;
      ref = v;
    } else if (d <= -3) {
      down -= d;
      ref = v;
    }
  }
  return (up, down);
}

/// Garde au plus `max` points, en écartant ceux à moins de 4 m du précédent.
List<Pt> simplify(List<Pt> p, [int max = 4000]) {
  if (p.length < 3) return p;
  final out = <Pt>[p.first];
  for (var i = 1; i < p.length - 1; i++) {
    if (distM(out.last, p[i]) >= 4) out.add(p[i]);
  }
  out.add(p.last);
  if (out.length <= max) return out;
  final step = out.length / max;
  return [for (var i = 0; i < max; i++) out[(i * step).floor()], out.last];
}

/* ---------------- stockage compact (polyline Google) ---------------- */

String encodePts(List<Pt> p) {
  final b = StringBuffer();
  var pl = 0, pn = 0;
  void enc(int v) {
    var x = v < 0 ? -2 * v - 1 : 2 * v; // portable (le ~ du web est non signé)
    while (x >= 0x20) {
      b.writeCharCode(0x20 + x % 32 + 63);
      x = x ~/ 32;
    }
    b.writeCharCode(x + 63);
  }

  for (final q in p) {
    final la = (q.lat * 1e5).round(), lo = (q.lon * 1e5).round();
    enc(la - pl);
    enc(lo - pn);
    pl = la;
    pn = lo;
  }
  return b.toString();
}

List<Pt> decodePts(String s, [List? ele, List? t]) {
  final out = <Pt>[];
  var i = 0, la = 0, lo = 0;
  int dec() {
    var r = 0, sh = 0, c = 0;
    do {
      c = s.codeUnitAt(i++) - 63;
      r += (c & 0x1f) * (1 << sh);
      sh += 5;
    } while (c >= 0x20);
    return r.isOdd ? -(r ~/ 2) - 1 : r ~/ 2;
  }

  while (i < s.length) {
    la += dec();
    lo += dec();
    final k = out.length;
    out.add(Pt(la / 1e5, lo / 1e5, ele != null && k < ele.length && ele[k] != null ? (ele[k] as num).toDouble() : null,
        t != null && k < t.length ? (t[k] as num).toInt() : null));
  }
  return out;
}

/* ---------------- GPX ---------------- */

String _ent(String s) => s
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)))
    .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)))
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&')
    .replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '')
    .trim();

/// Lit un fichier GPX : traces (trkpt), à défaut itinéraires (rtept).
({String name, List<Pt> pts})? parseGpx(String xml) {
  final re = RegExp(r'<(trkpt|rtept)\b([^>]*?)(?:/>|>([\s\S]*?)</\1>)');
  double? attr(String a, String k) {
    final m = RegExp('\\b$k\\s*=\\s*["\']([^"\']+)["\']').firstMatch(a);
    return m == null ? null : double.tryParse(m[1]!);
  }

  List<Pt> grab(String tag) {
    final out = <Pt>[];
    int? t0;
    for (final m in re.allMatches(xml)) {
      if (m[1] != tag) continue;
      final la = attr(m[2]!, 'lat'), lo = attr(m[2]!, 'lon');
      if (la == null || lo == null) continue;
      final body = m[3] ?? '';
      final e = RegExp(r'<ele>\s*([-\d.]+)\s*</ele>').firstMatch(body);
      final tm = RegExp(r'<time>\s*([^<]+)\s*</time>').firstMatch(body);
      int? t;
      if (tm != null) {
        final d = DateTime.tryParse(tm[1]!.trim());
        if (d != null) {
          final s = d.millisecondsSinceEpoch ~/ 1000;
          t0 ??= s;
          t = s - t0;
        }
      }
      out.add(Pt(la, lo, e == null ? null : double.tryParse(e[1]!), t));
    }
    return out;
  }

  var pts = grab('trkpt');
  if (pts.length < 2) pts = grab('rtept');
  if (pts.length < 2) return null;
  final nm = RegExp(r'<(?:trk|rte)\b[^>]*>[\s\S]*?<name>([\s\S]*?)</name>').firstMatch(xml) ??
      RegExp(r'<metadata\b[^>]*>[\s\S]*?<name>([\s\S]*?)</name>').firstMatch(xml) ??
      RegExp(r'<name>([\s\S]*?)</name>').firstMatch(xml);
  return (name: nm == null ? '' : _ent(nm[1]!), pts: pts);
}

String toGpx(String name, List<Pt> p) {
  String e(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  final b = StringBuffer('<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="Ruck 365" xmlns="http://www.topografix.com/GPX/1/1">\n'
      '<trk><name>${e(name)}</name><trkseg>\n');
  for (final q in p) {
    b.write('<trkpt lat="${q.lat.toStringAsFixed(6)}" lon="${q.lon.toStringAsFixed(6)}">${q.ele != null ? '<ele>${q.ele!.toStringAsFixed(1)}</ele>' : ''}</trkpt>\n');
  }
  b.write('</trkseg></trk>\n</gpx>\n');
  return b.toString();
}

/* ---------------- trace enregistrée dans l'état ---------------- */

/// Construit l'objet stocké (points compressés + statistiques).
J makeTrack(String name, List<Pt> raw, {String src = 'gpx', String? date, String? sid}) {
  final p = simplify(raw);
  final hasEle = p.any((x) => x.ele != null);
  final hasT = p.any((x) => x.t != null);
  final tr = <String, dynamic>{
    'id': uid(),
    'name': name.isEmpty ? 'Trace' : (name.length > 80 ? name.substring(0, 80) : name),
    'src': src,
    'added': isoDate(DateTime.now()),
    'date': date,
    'sid': sid,
    'fav': false,
    'pts': encodePts(p),
    if (hasEle) 'ele': [for (final x in p) x.ele == null ? null : (x.ele! * 10).round() / 10],
    if (hasT) 't': [for (final x in p) x.t ?? 0],
    if (p.any((x) => x.hr != null)) 'hr': [for (final x in p) x.hr ?? 0],
  };
  restat(tr);
  return tr;
}

List<Pt> trackPts(J tr) {
  final p = decodePts('${tr['pts'] ?? ''}', tr['ele'] as List?, tr['t'] as List?);
  final hr = tr['hr'];
  if (hr is List && hr.length == p.length) {
    for (var k = 0; k < p.length; k++) {
      final v = (hr[k] as num?)?.toInt() ?? 0;
      if (v > 0) p[k].hr = v;
    }
  }
  return p;
}

/// Recalcule distance, D+/D−, altitudes mini/maxi, boucle.
void restat(J tr) {
  final p = trackPts(tr);
  final d = cumDist(p);
  final e = smoothEle(p);
  final (up, down) = climb(e);
  final ev = e.where((x) => !x.isNaN);
  tr['km'] = (d.isEmpty ? 0 : d.last / 1000 * 100).round() / 100;
  tr['up'] = up.round();
  tr['down'] = down.round();
  tr['emin'] = ev.isEmpty ? null : ev.reduce(math.min).round();
  tr['emax'] = ev.isEmpty ? null : ev.reduce(math.max).round();
  tr['loop'] = p.length > 1 && distM(p.first, p.last) < 300;
  tr['dur'] = p.length > 1 && p.last.t != null && p.last.t! > 0 ? p.last.t : null;
}

/// Durée estimée en heures : distance / vitesse + 1 h par 600 m de D+ (+ 1 h par 1 200 m de D−).
double etaH(J tr, double kmh) => numOf(tr['km']) / kmh + numOf(tr['up']) / 600 + numOf(tr['down']) / 1200;

String fmtH(double h) {
  final m = (h * 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${pad2(m % 60)}';
}

/// Profil : points (km, altitude) régulièrement espacés pour le graphique.
List<(double, double)> profile(J tr, [int n = 160]) {
  final p = trackPts(tr);
  if (p.length < 2) return [];
  final d = cumDist(p), e = smoothEle(p);
  if (e.every((x) => x.isNaN)) return [];
  final out = <(double, double)>[];
  var j = 0;
  for (var k = 0; k <= n; k++) {
    final x = d.last * k / n;
    while (j < d.length - 2 && d[j + 1] < x) {
      j++;
    }
    final f = d[j + 1] == d[j] ? 0.0 : (x - d[j]) / (d[j + 1] - d[j]);
    final a = e[j], b = e[j + 1];
    final v = a.isNaN ? b : (b.isNaN ? a : a + (b - a) * f);
    if (!v.isNaN) out.add((x / 1000, v));
  }
  return out;
}

class Split {
  final int km;
  final double len, up, down;
  final int? sec;
  Split(this.km, this.len, this.up, this.down, this.sec);
}

/// Découpage kilomètre par kilomètre : D+, D− et temps si la trace est chronométrée.
List<Split> splits(J tr) {
  final p = trackPts(tr);
  if (p.length < 2) return [];
  final d = cumDist(p), e = smoothEle(p);
  final out = <Split>[];
  var start = 0;
  for (var k = 1; k <= (d.last / 1000).ceil(); k++) {
    var end = start;
    while (end < d.length - 1 && d[end] < k * 1000) {
      end++;
    }
    final (up, down) = climb(e.sublist(start, end + 1));
    final t0 = p[start].t, t1 = p[end].t;
    out.add(Split(k, (d[end] - d[start]) / 1000, up, down, t0 != null && t1 != null && t1 > t0 ? t1 - t0 : null));
    start = end;
    if (end >= d.length - 1) break;
  }
  return out;
}

/* ---------------- réseau : altitude manquante, météo (Open-Meteo, sans clé) ---------------- */

/// Télécharge un fichier binaire (fichier FIT COROS…), 20 Mo au plus.
Future<Uint8List> getBytes(String url) async {
  final c = HttpClient()
    ..userAgent = 'Ruck365/3 (fr.ruck365.app)'
    ..connectionTimeout = const Duration(seconds: 20);
  try {
    final rq = await c.getUrl(Uri.parse(url));
    final rs = await rq.close().timeout(const Duration(seconds: 60));
    if (rs.statusCode != 200) throw 'HTTP ${rs.statusCode}';
    final bb = BytesBuilder(copy: false);
    await for (final ch in rs) {
      bb.add(ch);
      if (bb.length > 20000000) break;
    }
    return bb.takeBytes();
  } finally {
    c.close(force: true);
  }
}

Future<dynamic> getJson(String url) async {
  if (kIsWeb) throw Exception('web');
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final rq = await c.getUrl(Uri.parse(url));
    rq.headers.set('User-Agent', 'Ruck365/3 (fr.ruck365.app)');
    final rs = await rq.close();
    final body = await rs.transform(utf8.decoder).join();
    if (rs.statusCode != 200) throw Exception('HTTP ${rs.statusCode}');
    return jsonDecode(body);
  } finally {
    c.close();
  }
}

/// Complète les altitudes d'une trace qui n'en a pas (itinéraire dessiné, certains exports).
Future<bool> fillElevation(J tr) async {
  final p = trackPts(tr);
  if (p.length < 2 || p.any((x) => x.ele != null)) return false;
  final n = math.min(300, p.length);
  final idx = [for (var k = 0; k < n; k++) (k * (p.length - 1) / (n - 1)).round()];
  final ele = <double>[];
  for (var a = 0; a < idx.length; a += 100) {
    final part = idx.sublist(a, math.min(idx.length, a + 100));
    final j = await getJson('https://api.open-meteo.com/v1/elevation?latitude=${part.map((i) => p[i].lat.toStringAsFixed(5)).join(',')}'
        '&longitude=${part.map((i) => p[i].lon.toStringAsFixed(5)).join(',')}');
    ele.addAll([for (final v in (j as Map)['elevation'] as List) (v as num).toDouble()]);
  }
  if (ele.length != idx.length) return false;
  final full = List<double?>.filled(p.length, null);
  for (var k = 0; k < idx.length - 1; k++) {
    final a = idx[k], b = idx[k + 1];
    for (var i = a; i <= b; i++) {
      full[i] = b == a ? ele[k] : ele[k] + (ele[k + 1] - ele[k]) * (i - a) / (b - a);
    }
  }
  tr['ele'] = [for (final v in full) v == null ? null : (v * 10).round() / 10];
  restat(tr);
  return true;
}

class Wx {
  final double temp;
  final int rain, code;
  Wx(this.temp, this.rain, this.code);
}

/// Météo au départ, au milieu et à l'arrivée, à l'heure où tu y seras si tu pars maintenant.
Future<List<Wx?>> weather(J tr, double kmh, DateTime start) async {
  final p = trackPts(tr);
  if (p.length < 2) return [];
  final d = cumDist(p);
  int at(double f) {
    var i = 0;
    while (i < d.length - 1 && d[i] < d.last * f) {
      i++;
    }
    return i;
  }

  final ids = [0, at(.5), p.length - 1];
  final h = etaH(tr, kmh);
  final when = [start, start.add(Duration(minutes: (h * 30).round())), start.add(Duration(minutes: (h * 60).round()))];
  final j = await getJson('https://api.open-meteo.com/v1/forecast?latitude=${ids.map((i) => p[i].lat.toStringAsFixed(4)).join(',')}'
      '&longitude=${ids.map((i) => p[i].lon.toStringAsFixed(4)).join(',')}'
      '&hourly=temperature_2m,precipitation_probability,weather_code&forecast_days=3&timezone=auto');
  final list = j is List ? j : [j];
  return [
    for (var k = 0; k < 3; k++)
      () {
        final o = (list.length > k ? list[k] : list.last) as Map;
        final hr = o['hourly'] as Map;
        final times = [for (final t in hr['time'] as List) '$t'];
        final key = '${isoDate(when[k])}T${pad2(when[k].hour)}:00';
        final i = times.indexOf(key);
        if (i < 0) return null;
        return Wx(((hr['temperature_2m'] as List)[i] as num).toDouble(), (((hr['precipitation_probability'] as List)[i] as num?) ?? 0).toInt(),
            (((hr['weather_code'] as List)[i] as num?) ?? 0).toInt());
      }()
  ];
}

String wxIcon(int c) => c == 0
    ? '☀️'
    : c <= 2
        ? '⛅'
        : c == 3
            ? '☁️'
            : c <= 48
                ? '🌫️'
                : c <= 67
                    ? '🌧️'
                    : c <= 77
                        ? '🌨️'
                        : c <= 82
                            ? '🌦️'
                            : c <= 86
                                ? '🌨️'
                                : '⛈️';

/* ---------------- points GPS dans une réponse COROS ---------------- */

double? _coord(dynamic v, double lim) {
  double? x = v is num ? v.toDouble() : double.tryParse('$v');
  if (x == null || x == 0) return null;
  if (x.abs() > lim) {
    if (x.abs() <= lim * 1e7) {
      x = x / 1e7;
    } else {
      x = x * 180 / 2147483648; // demi-cercles (FIT)
    }
  }
  return x.abs() <= lim ? x : null;
}

/// Cherche la plus longue liste de points (lat, lon) dans une réponse JSON quelconque.
List<Pt> findTrack(dynamic v) {
  List<Pt> best = [];
  final kLat = RegExp(r'^(lat|latitude|positionLat|position_lat)$', caseSensitive: false);
  final kLon = RegExp(r'^(lon|lng|long|longitude|positionLong|position_long|positionLon)$', caseSensitive: false);
  final kEle = RegExp(r'^(alt|altitude|ele|elevation|enhancedAltitude)$', caseSensitive: false);
  final kT = RegExp(r'^(time|timestamp|t)$', caseSensitive: false);
  void walk(dynamic x) {
    if (x is List) {
      if (x.length >= 2 && x.first is Map) {
        final out = <Pt>[];
        int? t0;
        for (final o in x) {
          if (o is! Map) continue;
          String? la, lo, el, tk;
          for (final k in o.keys) {
            final ks = '$k';
            if (kLat.hasMatch(ks)) la = ks;
            if (kLon.hasMatch(ks)) lo = ks;
            if (kEle.hasMatch(ks)) el = ks;
            if (kT.hasMatch(ks)) tk = ks;
          }
          if (la == null || lo == null) continue;
          final a = _coord(o[la], 90), b = _coord(o[lo], 180);
          if (a == null || b == null) continue;
          int? t;
          final tv = tk == null ? null : o[tk];
          if (tv is num) {
            final s = tv > 1e11 ? tv ~/ 1000 : tv.toInt();
            t0 ??= s;
            t = s - t0;
          }
          out.add(Pt(a, b, el == null ? null : (o[el] is num ? (o[el] as num).toDouble() : double.tryParse('${o[el]}')), t));
        }
        if (out.length > best.length) best = out;
      } else if (x.length >= 2 && x.first is List) {
        final out = <Pt>[];
        for (final r in x) {
          if (r is! List || r.length < 2) continue;
          final a = _coord(r[0], 90), b = _coord(r[1], 180);
          if (a == null || b == null) continue;
          out.add(Pt(a, b, r.length > 2 && r[2] is num ? (r[2] as num).toDouble() : null));
        }
        if (out.length > best.length) best = out;
      }
      for (final y in x) {
        if (y is Map || y is List) walk(y);
      }
    } else if (x is Map) {
      for (final y in x.values) {
        if (y is Map || y is List) walk(y);
      }
    }
  }

  walk(v);
  return best;
}
