/// Fonds de carte (IGN, topo, OSM) et navigation GPS le long d'une trace.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../core/features.dart' show J;
import '../core/fmt.dart';
import '../core/hike.dart';
import '../core/native.dart';
import '../core/offline.dart';
import 'dart:io' show File;
import '../core/store.dart';
import 'hike.dart';
import 'kit.dart';

/* ---------------- fonds de carte ---------------- */

class MapStyle {
  final String id, fr, en, url, credit;
  final int native;
  const MapStyle(this.id, this.fr, this.en, this.url, this.credit, this.native);
}

const _ign = 'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&STYLE=normal&TILEMATRIXSET=PM'
    '&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}';

const mapStyles = [
  MapStyle('ign', 'Plan IGN', 'IGN map (France)', '$_ign&LAYER=GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2&FORMAT=image/png', '© IGN · Plan IGN', 19),
  MapStyle('topo', 'Topo (relief)', 'Topo (relief)', 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
      '© OpenStreetMap · SRTM · OpenTopoMap (CC-BY-SA)', 17),
  MapStyle('sat', 'Photo aérienne IGN', 'IGN aerial photo', '$_ign&LAYER=ORTHOIMAGERY.ORTHOPHOTOS&FORMAT=image/jpeg', '© IGN · BD ORTHO', 19),
  MapStyle('osm', 'OpenStreetMap', 'OpenStreetMap', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', '© OpenStreetMap contributors', 19),
];

bool inFrance(LatLng p) => p.latitude > 41 && p.latitude < 51.5 && p.longitude > -5.5 && p.longitude < 10;

/// Fond choisi ; par défaut le Plan IGN en France (serveurs rapides), OpenStreetMap ailleurs.
MapStyle mapStyleOf(Store s, LatLng? at) {
  final id = '${hikeCfg(s)['map'] ?? ''}';
  for (final m in mapStyles) {
    if (m.id == id) return m;
  }
  return at == null || inFrance(at) ? mapStyles[0] : mapStyles[3];
}

/// Couche de tuiles : zoom au-delà du maximum du serveur par agrandissement (plus de cases grises),
/// tuiles voisines chargées d'avance et gardées en mémoire, cache disque de flutter_map.
Widget baseTiles(MapStyle m) => TileLayer(
      key: ValueKey(m.id),
      urlTemplate: m.url,
      tileProvider: OfflineFirst(m.id),
      userAgentPackageName: 'fr.ruck365.app',
      maxNativeZoom: m.native,
      maxZoom: 19,
      panBuffer: 1,
      keepBuffer: 4,
    );

/// Tuile téléchargée pour le hors-ligne si elle existe, sinon réseau (avec le cache de flutter_map,
/// limité à 300 Mo).
class OfflineFirst extends TileProvider {
  final String style;
  final NetworkTileProvider net;
  OfflineFirst(this.style)
      : net = NetworkTileProvider(cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(maxCacheSize: 300000000));

  File? _local(TileCoordinates c) {
    if (!Offline.I.usable || !offlineStyles.containsKey(style)) return null;
    final f = File(tilePath(style, c.z, c.x, c.y));
    return f.existsSync() ? f : null;
  }

  @override
  bool get supportsCancelLoading => true;

  @override
  ImageProvider getImageWithCancelLoadingSupport(TileCoordinates c, TileLayer o, Future<void> cancel) {
    final f = _local(c);
    return f != null ? FileImage(f) : net.getImageWithCancelLoadingSupport(c, o, cancel);
  }

  @override
  ImageProvider getImage(TileCoordinates c, TileLayer o) {
    final f = _local(c);
    return f != null ? FileImage(f) : net.getImage(c, o);
  }

  @override
  void dispose() {
    net.dispose();
    super.dispose();
  }
}

/// Vide le cache réseau des tuiles (en plus des cartes hors ligne).
Future<void> clearTileCache() async {
  try {
    await BuiltInMapCachingProvider.getOrCreateInstance().destroy(deleteCache: true);
  } catch (_) {}
}

Widget mapCredit(MapStyle m, {double bottom = 4}) => Positioned(
      right: 6,
      bottom: bottom,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          color: Colors.white.withValues(alpha: .75),
          child: Text(m.credit, style: const TextStyle(fontSize: 9, color: Colors.black87)),
        ),
      ),
    );

Widget roundBtn(BuildContext context, IconData ic, VoidCallback onTap, {String? tip, Color? color}) {
  final rc = context.rc;
  return Material(
    color: rc.card,
    shape: const CircleBorder(),
    elevation: 2,
    child: IconButton(tooltip: tip, onPressed: onTap, icon: Icon(ic, color: color ?? rc.label)),
  );
}

void pickMapStyle(BuildContext context, VoidCallback changed) {
  final s = App.read(context);
  final fr = s.lang == 'fr';
  openSheet(context, (c) {
    final rc = c.rc;
    final cur = '${hikeCfg(s)['map'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetBar(fr ? 'Fond de carte' : 'Map style', right: fr ? 'OK' : 'Done', onRight: () => Navigator.pop(c)),
        const SizedBox(height: 8),
        Group([
          Cell(
            title: fr ? 'Automatique' : 'Automatic',
            sub: fr ? 'Plan IGN en France, OpenStreetMap ailleurs' : 'IGN in France, OpenStreetMap elsewhere',
            trail: cur.isEmpty ? Icon(Icons.check_rounded, color: rc.accent) : null,
            onTap: () {
              hikeCfg(s).remove('map');
              s.save();
              Navigator.pop(c);
              changed();
            },
          ),
          for (final m in mapStyles)
            Cell(
              title: fr ? m.fr : m.en,
              sub: m.id == 'topo'
                  ? (fr ? 'Courbes de niveau, monde entier ; serveur plus lent' : 'Contour lines, worldwide; slower server')
                  : m.id == 'osm'
                      ? (fr ? 'Monde entier' : 'Worldwide')
                      : (fr ? 'France, très rapide' : 'France, very fast'),
              trail: cur == m.id ? Icon(Icons.check_rounded, color: rc.accent) : null,
              onTap: () {
                hikeCfg(s)['map'] = m.id;
                s.save();
                Navigator.pop(c);
                changed();
              },
            ),
        ]),
      ]),
    );
  });
}

/* ---------------- géométrie ---------------- */

/// Distance (m) du point au segment ab et fraction t le long du segment (projection locale plane).
(double, double) _segProj(LatLng p, Pt a, Pt b) {
  final k = math.cos(p.latitude * math.pi / 180) * 111320.0;
  const m = 110540.0;
  final ax = (a.lon - p.longitude) * k, ay = (a.lat - p.latitude) * m;
  final bx = (b.lon - p.longitude) * k, by = (b.lat - p.latitude) * m;
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  var t = l2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / l2);
  t = t.clamp(0.0, 1.0);
  final x = ax + t * dx, y = ay + t * dy;
  return (math.sqrt(x * x + y * y), t);
}

double _gap(LatLng a, LatLng b) => distM(Pt(a.latitude, a.longitude), Pt(b.latitude, b.longitude));

/* ---------------- navigation ---------------- */

void openNav(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => Scaffold(body: NavPage(id))));

class NavPage extends StatefulWidget {
  final String id;
  const NavPage(this.id, {super.key});
  @override
  State<NavPage> createState() => _NavPageState();
}

class _NavPageState extends State<NavPage> {
  final map = MapController();
  StreamSubscription? sub;
  Timer? tick;
  late J tr;
  late List<Pt> pts;
  late List<LatLng> ll;
  late List<double> dist, upAfter, downAfter;
  late bool loop;

  String? styleId;
  LatLng? pos;
  double acc = 0, heading = double.nan;
  bool follow = true, denied = false, gpsOff = false, mapReady = false;
  int seg = 0; // segment de la trace le plus proche
  double along = 0, off = 0; // m parcourus sur la trace, écart à la trace
  bool offAlerted = false, arrived = false, halfway = false;
  final rec = <Pt>[];
  double walked = 0;
  final started = DateTime.now();

  @override
  void initState() {
    super.initState();
    final s = App.read(context);
    tr = tracksOf(s).firstWhere((x) => x['id'] == widget.id);
    pts = trackPts(tr);
    ll = [for (final p in pts) LatLng(p.lat, p.lon)];
    dist = cumDist(pts);
    loop = tr['loop'] == true;
    final e = smoothEle(pts);
    upAfter = List.filled(pts.length, 0);
    downAfter = List.filled(pts.length, 0);
    for (var k = pts.length - 2; k >= 0; k--) {
      final d = e[k + 1].isNaN || e[k].isNaN ? 0.0 : e[k + 1] - e[k];
      upAfter[k] = upAfter[k + 1] + math.max(0, d);
      downAfter[k] = downAfter[k + 1] + math.max(0, -d);
    }
    sub = Native.I.events.listen(_event);
    tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    Native.I.call('keepAwake', [true]);
    Native.I.call('locStart', ['Navigation · ${tr['name']}', true, s.f('voice'), s.lang, 'rando']);
  }

  @override
  void dispose() {
    sub?.cancel();
    tick?.cancel();
    Native.I.call('locStop');
    Native.I.call('keepAwake', [false]);
    super.dispose();
  }

  void _event((String, dynamic) e) {
    if (!mounted) return;
    switch (e.$1) {
      case 'resume':
        _reloadRec();
      case 'locDenied':
        setState(() => denied = true);
      case 'locOff':
        setState(() => gpsOff = true);
      case 'heading':
        final h = (e.$2 as num?)?.toDouble();
        if (h != null && (heading.isNaN || (h - heading).abs() > 3)) setState(() => heading = h);
      case 'loc':
        final v = '${e.$2}'.split(',');
        if (v.length < 3) return;
        _fix(LatLng(double.parse(v[0]), double.parse(v[1])), double.parse(v[2]));
    }
  }

  /// Au retour dans l'app (écran rallumé) : reprend le tracé enregistré par le service en arrière-plan.
  Future<void> _reloadRec() async {
    final csv = await Native.I.str('trkRead');
    if (!mounted || csv.isEmpty) return;
    final p = <Pt>[];
    for (final l in csv.split('\n')) {
      final v = l.split(',');
      if (v.length < 4) continue;
      final t = int.tryParse(v[0]), la = double.tryParse(v[1]), lo = double.tryParse(v[2]);
      if (t == null || la == null || lo == null) continue;
      p.add(Pt(la, lo, v.length > 4 ? double.tryParse(v[4]) : null, ((t - started.millisecondsSinceEpoch) / 1000).round()));
    }
    if (p.length < rec.length) return;
    rec
      ..clear()
      ..addAll(p);
    walked = p.length > 1 ? cumDist(p).last : 0;
    if (p.isNotEmpty) _fix(LatLng(p.last.lat, p.last.lon), acc == 0 ? 10 : acc);
  }

  void _fix(LatLng p, double a) {
    final first = pos == null;
    // trace réellement marchée (points précis, au moins 5 m d'écart)
    if (a <= 30) {
      if (rec.isEmpty || _gap(LatLng(rec.last.lat, rec.last.lon), p) >= 5) {
        if (rec.isNotEmpty) walked += _gap(LatLng(rec.last.lat, rec.last.lon), p);
        rec.add(Pt(p.latitude, p.longitude, null, DateTime.now().difference(started).inSeconds));
      }
    }
    pos = p;
    acc = a;
    gpsOff = false;
    _locate();
    if (follow && mapReady) map.move(p, first ? 16.5 : map.camera.zoom);
    setState(() {});
  }

  /// Position sur la trace : on cherche d'abord près du dernier segment (évite de sauter
  /// sur l'autre brin d'un aller-retour), puis partout si on s'en est éloigné.
  void _locate() {
    if (pts.length < 2 || pos == null) return;
    (int, double, double) best(int from, int to) {
      var bi = from, bd = double.infinity, bt = 0.0;
      for (var k = from; k < to; k++) {
        final (d, t) = _segProj(pos!, pts[k], pts[k + 1]);
        if (d < bd) {
          bd = d;
          bi = k;
          bt = t;
        }
      }
      return (bi, bd, bt);
    }

    var r = best(math.max(0, seg - 30), math.min(pts.length - 1, seg + 120));
    if (r.$2 > 60) {
      final g = best(0, pts.length - 1);
      if (g.$2 < r.$2 - 20) r = g;
    }
    seg = r.$1;
    off = r.$2;
    along = dist[seg] + (dist[seg + 1] - dist[seg]) * r.$3;
    final total = dist.last;
    if (along > total / 2) halfway = true;
    // hors du tracé : alerte une fois par écart (vibration), seulement si le GPS est précis
    if (off > 50 && acc < 40) {
      if (!offAlerted) {
        offAlerted = true;
        HapticFeedback.vibrate();
        Future.delayed(const Duration(milliseconds: 400), HapticFeedback.vibrate);
      }
    } else if (off < 30) {
      offAlerted = false;
    }
    if (!arrived && total - along < 40 && off < 40 && (!loop || halfway) && walked > 100) {
      arrived = true;
      HapticFeedback.vibrate();
    }
  }

  void _finish() {
    final i = context.i;
    final fr = i.lang == 'fr';
    final min = DateTime.now().difference(started).inMinutes;
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(fr ? 'Terminer la navigation ?' : 'End navigation?'),
        content: Text(fr
            ? '${i.dec(walked / 1000)} km parcourus en ${fmtH(min / 60)}.'
            : '${i.dec(walked / 1000)} km covered in ${fmtH(min / 60)}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(fr ? 'Continuer' : 'Keep going')),
          TextButton(
              onPressed: () {
                Navigator.pop(d);
                Navigator.pop(context);
              },
              child: Text(fr ? 'Quitter' : 'Quit')),
          if (walked > 200)
            FilledButton(
                onPressed: () {
                  final s = App.read(context);
                  if (rec.length > 10) {
                    final t = makeTrack('${tr['name']} · ${fr ? 'ma sortie' : 'my outing'}', rec, src: 'gps', date: isoDate(started));
                    (s.st['tracks'] as List).add(t);
                    s.save();
                  }
                  Navigator.pop(d);
                  final outer = Navigator.of(context).context;
                  Navigator.pop(context);
                  asSessionPick(outer, tr, walked / 1000, math.max(1, min), gps: rec);
                },
                child: Text(fr ? 'Enregistrer' : 'Save')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final off0 = tr['offline'] is Map ? '${(tr['offline'] as Map)['style']}' : null;
    final style = styleId != null
        ? mapStyles.firstWhere((m) => m.id == styleId)
        : off0 != null && hikeCfg(s)['map'] == null
            ? mapStyles.firstWhere((m) => m.id == off0, orElse: () => mapStyleOf(s, ll.isEmpty ? null : ll.first))
            : mapStyleOf(s, ll.isEmpty ? null : ll.first);
    final top = MediaQuery.of(context).padding.top;
    final total = dist.isEmpty ? 0.0 : dist.last;
    final rem = math.max(0.0, total - along);
    final kmh = hikeKmh(s);
    final upR = pos == null ? numOf(tr['up']).toDouble() : upAfter[seg];
    final downR = pos == null ? numOf(tr['down']).toDouble() : downAfter[seg];
    final remH = rem / 1000 / kmh + upR / 600 + downR / 1200;
    final eta = DateTime.now().add(Duration(minutes: (remH * 60).round()));
    final el = DateTime.now().difference(started);
    final doneLl = pos == null ? <LatLng>[] : [...ll.sublist(0, seg + 1), pos!];

    Widget big(String v, String l) => Expanded(
          child: Column(children: [
            Text(v, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label)),
            Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
          ]),
        );

    String? banner;
    Color bannerC = const Color(0xFFFF9500);
    if (denied) {
      banner = fr ? 'Autorise la localisation pour suivre ta position (Réglages Android › Applis › Ruck 365).' : 'Allow location to follow your position.';
    } else if (gpsOff) {
      banner = fr ? 'Active la localisation du téléphone.' : 'Turn on location on your phone.';
    } else if (pos == null) {
      banner = fr ? 'Recherche du signal GPS…' : 'Looking for GPS…';
      bannerC = rc.accent;
    } else if (arrived) {
      banner = fr ? 'Arrivé ! Bravo 💪' : 'You made it! 💪';
      bannerC = const Color(0xFF34C759);
    } else if (off > 50 && acc < 40) {
      banner = fr ? 'Hors du tracé : ${i.n(off)} m' : 'Off route: ${i.n(off)} m';
      bannerC = const Color(0xFFFF3B30);
    }

    return PopScope(
      canPop: walked < 200,
      onPopInvokedWithResult: (did, _) {
        if (!did) _finish();
      },
      child: Stack(children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCameraFit: ll.length > 1 ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(ll), padding: EdgeInsets.fromLTRB(40, top + 80, 40, 220)) : null,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onMapReady: () {
              mapReady = true;
              if (pos != null && follow) map.move(pos!, 16.5);
            },
            onPositionChanged: (cam, gesture) {
              if (gesture && follow) setState(() => follow = false);
            },
          ),
          children: [
            baseTiles(style),
            PolylineLayer(polylines: [
              Polyline(points: ll, strokeWidth: 8, color: Colors.white.withValues(alpha: .85)),
              Polyline(points: ll, strokeWidth: 5, color: rc.accent),
              if (doneLl.length > 1) Polyline(points: doneLl, strokeWidth: 5, color: const Color(0xFF8E8E93)),
            ]),
            MarkerLayer(markers: [
              if (ll.isNotEmpty) Marker(point: ll.first, width: 20, height: 20, child: _pin(const Color(0xFF34C759))),
              if (ll.isNotEmpty && !loop) Marker(point: ll.last, width: 20, height: 20, child: _pin(const Color(0xFFFF3B30))),
              if (pos != null)
                Marker(
                  point: pos!,
                  width: 46,
                  height: 46,
                  child: _Me(heading: heading),
                ),
            ]),
          ],
        ),
        mapCredit(style, bottom: 196),
        Positioned(top: top + 8, left: 12, child: roundBtn(context, Icons.close_rounded, _finish, tip: fr ? 'Terminer' : 'End')),
        Positioned(
          top: top + 8,
          right: 12,
          child: Column(children: [
            roundBtn(context, Icons.layers_outlined, () => pickMapStyle(context, () => setState(() => styleId = null)), tip: fr ? 'Fond de carte' : 'Map style'),
            const SizedBox(height: 10),
            roundBtn(context, follow ? Icons.my_location_rounded : Icons.location_searching_rounded, () {
              setState(() => follow = true);
              if (pos != null) map.move(pos!, math.max(map.camera.zoom, 15.5));
            }, tip: fr ? 'Me suivre' : 'Follow me', color: follow ? rc.accent : null),
            const SizedBox(height: 10),
            roundBtn(context, Icons.zoom_out_map_rounded, () {
              setState(() => follow = false);
              if (ll.length > 1) map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(ll), padding: EdgeInsets.fromLTRB(40, top + 80, 40, 220)));
            }, tip: fr ? 'Toute la trace' : 'Whole track'),
          ]),
        ),
        if (banner != null)
          Positioned(
            top: top + 12,
            left: 70,
            right: 70,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: bannerC, borderRadius: BorderRadius.circular(14)),
              child: Text(banner, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(12, 14, 12, 14 + MediaQuery.of(context).padding.bottom),
            decoration: BoxDecoration(
              color: rc.bg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
              boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x33000000))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                big('${i.dec(rem / 1000)} km', fr ? 'Restant' : 'Left'),
                big('${i.n(upR)} m', fr ? 'D+ restant' : 'Climb left'),
                big('${pad2(eta.hour)}:${pad2(eta.minute)}', fr ? 'Arrivée estimée' : 'Est. arrival'),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: total == 0 ? 0 : (along / total).clamp(0, 1), minHeight: 6, color: rc.accent, backgroundColor: rc.fill),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Icon(Icons.timer_outlined, size: 16, color: rc.label2),
                const SizedBox(width: 4),
                Text('${el.inHours}:${pad2(el.inMinutes % 60)}:${pad2(el.inSeconds % 60)}', style: TextStyle(color: rc.label2, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 14),
                Icon(Icons.directions_walk_rounded, size: 16, color: rc.label2),
                const SizedBox(width: 4),
                Text('${i.dec(walked / 1000)} km', style: TextStyle(color: rc.label2)),
                const Spacer(),
                if (pos != null) Text('GPS ± ${acc.round()} m', style: TextStyle(fontSize: 12, color: acc > 30 ? const Color(0xFFFF9500) : rc.label3)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

Widget _pin(Color c) => Container(
      decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
    );

/// Ma position : point bleu, avec un cône qui montre la direction du téléphone.
class _Me extends StatelessWidget {
  final double heading;
  const _Me({required this.heading});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _MeP(heading));
}

class _MeP extends CustomPainter {
  final double h;
  _MeP(this.h);
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    const blue = Color(0xFF1E88E5);
    if (!h.isNaN) {
      final a = (h - 90) * math.pi / 180;
      final p = Path()
        ..moveTo(o.dx, o.dy)
        ..arcTo(Rect.fromCircle(center: o, radius: s.width / 2), a - .5, 1.0, false)
        ..close();
      c.drawPath(
          p,
          Paint()
            ..shader = RadialGradient(colors: [blue.withValues(alpha: .55), blue.withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: o, radius: s.width / 2)));
    }
    c.drawCircle(o, 10, Paint()..color = Colors.white);
    c.drawCircle(o, 7, Paint()..color = blue);
  }

  @override
  bool shouldRepaint(_MeP o) => o.h != h;
}
