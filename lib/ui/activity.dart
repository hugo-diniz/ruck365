/// Tracé GPS d'une séance : aperçu dans la fiche, page activité (carte colorée par l'allure,
/// graphique allure + altitude, kilomètres, segments) et création d'un segment.
library;

import 'insights_ui.dart' show ActivityBest;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../core/catalog.dart';
import '../core/features.dart' show J;
import '../core/fmt.dart';
import '../core/gps.dart';
import '../core/hike.dart';
import '../core/native.dart';
import 'hike.dart';
import 'hike_map.dart';
import 'kit.dart';
import 'segments.dart';

const _gold = Color(0xFFFFB300), _silver = Color(0xFF9EA7B3), _bronze = Color(0xFFC77B30);

/// Médaille d'un rang (1 = record personnel).
Widget rankIcon(int r, {double size = 20}) => r >= 1 && r <= 3
    ? Icon(Icons.emoji_events_rounded, size: size, color: [_gold, _silver, _bronze][r - 1])
    : SizedBox(width: size, height: size);

String rankLabel(int r, int n, bool fr) => r == 1
    ? (n == 1 ? (fr ? 'Premier passage' : 'First effort') : (fr ? 'Record personnel' : 'Personal record'))
    : r == 2
        ? (fr ? '2e meilleur temps' : '2nd best time')
        : r == 3
            ? (fr ? '3e meilleur temps' : '3rd best time')
            : (fr ? '${r}e sur $n' : '$r of $n');

bool isRide(String? k) => k == 'velo';

/// Allure (min/km) ou vitesse (km/h pour le vélo).
String paceOf(double sec, double km, String? kind) {
  if (km <= 0 || sec <= 0) return '–';
  return isRide(kind) ? '${(km / (sec / 3600)).toStringAsFixed(1)} km/h' : '${fmtPace(sec / km)} /km';
}

/* ---------------- couleurs de l'allure ---------------- */

Color speedColor(double f) {
  // lent → rapide : bleu, vert, jaune, orange, rouge
  const cs = [Color(0xFF2962FF), Color(0xFF00BFA5), Color(0xFF64DD17), Color(0xFFFFD600), Color(0xFFFF6D00), Color(0xFFD50000)];
  final x = f.clamp(0.0, 1.0) * (cs.length - 1);
  final k = x.floor().clamp(0, cs.length - 2);
  return Color.lerp(cs[k], cs[k + 1], x - k)!;
}

/// Tracé découpé en morceaux colorés selon la vitesse (bornes : 10e et 90e centiles).
List<Polyline> speedLines(List<Pt> p, {double width = 5}) {
  if (p.length < 2) return [];
  final d = cumDist(p);
  final v = speeds(p, d);
  final sorted = v.where((x) => x > .3).toList()..sort();
  if (sorted.length < 10) return [Polyline(points: [for (final x in p) LatLng(x.lat, x.lon)], strokeWidth: width, color: const Color(0xFFFF6D00))];
  final lo = sorted[(sorted.length * .1).floor()], hi = sorted[(sorted.length * .9).floor()];
  final out = <Polyline>[];
  var cur = <LatLng>[LatLng(p.first.lat, p.first.lon)];
  int? bucket;
  for (var k = 1; k < p.length; k++) {
    final f = hi <= lo ? .5 : ((v[k] - lo) / (hi - lo));
    final b = (f.clamp(0.0, 1.0) * 11).round();
    final ll = LatLng(p[k].lat, p[k].lon);
    if (bucket != null && b != bucket && cur.length > 1) {
      out.add(Polyline(points: cur, strokeWidth: width, color: speedColor(bucket / 11)));
      cur = [cur.last];
    }
    bucket = b;
    cur.add(ll);
  }
  if (cur.length > 1) out.add(Polyline(points: cur, strokeWidth: width, color: speedColor((bucket ?? 5) / 11)));
  return out;
}

Widget mapPin(Color c, {double size = 20}) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
    );

/// Drapeau d'arrivée en damier.
class FinishFlag extends StatelessWidget {
  const FinishFlag({super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
        child: ClipOval(child: CustomPaint(painter: _Checker())),
      );
}

class _Checker extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width / 4;
    for (var x = 0; x < 4; x++) {
      for (var y = 0; y < 4; y++) {
        c.drawRect(Rect.fromLTWH(x * w, y * w, w, w), Paint()..color = (x + y).isEven ? Colors.black : Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

/* ---------------- aperçu dans la fiche séance ---------------- */

class ActivityCard extends StatefulWidget {
  final J sess;
  const ActivityCard(this.sess, {super.key});
  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  String? err;
  J? g;

  String get sid => widget.sess['id'] as String;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final x = await Gps.I.load(sid);
    if (x != null) {
      if (mounted) setState(() => g = x);
      return;
    }
    if (Gps.I.none(sid) || !mounted) return;
    final e = await Gps.I.fetch(widget.sess);
    if (!mounted) return;
    final y = await Gps.I.load(sid);
    setState(() {
      g = y;
      err = y == null ? e : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    return ValueListenableBuilder<int>(
      valueListenable: Gps.I.tick,
      builder: (c, _, __) {
        if (g == null) {
          final busy = Gps.I.busy(sid);
          final none = Gps.I.none(sid);
          return CardBox(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              if (busy)
                SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: rc.accent))
              else
                Icon(none ? Icons.location_off_outlined : Icons.map_outlined, color: rc.label3),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    busy
                        ? (fr ? 'Récupération du tracé GPS…' : 'Fetching the GPS route…')
                        : err ?? (none ? (fr ? 'Pas de tracé GPS pour cette séance.' : 'No GPS route for this session.') : (fr ? 'Tracé GPS' : 'GPS route')),
                    style: TextStyle(color: rc.label2)),
              ),
              if (!busy)
                TextButton(
                    onPressed: () {
                      Gps.I.idx.remove(sid);
                      setState(() => err = null);
                      _load();
                    },
                    child: Text(fr ? 'Réessayer' : 'Retry')),
            ]),
          );
        }
        final p = trackPts(g!);
        final ll = [for (final x in p) LatLng(x.lat, x.lon)];
        final st = actStats(g!);
        final k = kindOf(widget.sess);
        final eff = context.store.f('segs') ? Gps.I.effortsOf(sid) : <Effort>[];
        final prs = eff.where((e) => Gps.I.rankOf(e).$1 == 1 && Gps.I.rankOf(e).$2 > 1).length;
        final style = mapStyleOf(context.store, ll.isEmpty ? null : ll.first);
        return Material(
          color: rc.card,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openActivity(context, sid),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                height: 190,
                child: IgnorePointer(
                  child: ll.length < 2
                      ? const SizedBox()
                      : FlutterMap(
                          options: MapOptions(
                            initialCameraFit: CameraFit.bounds(bounds: LatLngBounds.fromPoints(ll), padding: const EdgeInsets.all(22)),
                            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                          ),
                          children: [
                            baseTiles(style),
                            PolylineLayer(polylines: [
                              Polyline(points: ll, strokeWidth: 7, color: Colors.white.withValues(alpha: .9)),
                              ...speedLines(p, width: 4),
                            ]),
                            MarkerLayer(markers: [
                              Marker(point: ll.first, width: 16, height: 16, child: mapPin(const Color(0xFF34C759), size: 16)),
                              Marker(point: ll.last, width: 16, height: 16, child: const FinishFlag()),
                            ]),
                          ],
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(children: [
                  _mini(context, '${i.dec(st.km)} km', fr ? 'Distance' : 'Distance'),
                  _mini(context, fmtDur(st.moving), fr ? 'Temps' : 'Time'),
                  _mini(context, isRide(k) ? st.kmh.toStringAsFixed(1) : fmtPace(st.paceSec), isRide(k) ? 'km/h' : (fr ? 'Allure /km' : 'Pace /km')),
                  _mini(context, '${i.n(st.up)} m', 'D+'),
                  Icon(Icons.chevron_right_rounded, color: rc.label3),
                ]),
              ),
              if (eff.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: rc.sep))),
                  child: Row(children: [
                    Icon(prs > 0 ? Icons.emoji_events_rounded : Icons.timeline_rounded, size: 18, color: prs > 0 ? _gold : rc.label2),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                          fr
                              ? '${eff.length} segment${eff.length > 1 ? 's' : ''}${prs > 0 ? ' · $prs record${prs > 1 ? 's' : ''} personnel${prs > 1 ? 's' : ''}' : ''}'
                              : '${eff.length} segment${eff.length > 1 ? 's' : ''}${prs > 0 ? ' · $prs PR${prs > 1 ? 's' : ''}' : ''}',
                          style: TextStyle(fontWeight: FontWeight.w600, color: rc.label)),
                    ),
                  ]),
                ),
            ]),
          ),
        );
      },
    );
  }
}

Widget _mini(BuildContext context, String v, String l) {
  final rc = context.rc;
  return Expanded(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(v, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: rc.label)),
      Text(l, style: TextStyle(fontSize: 11, color: rc.label2)),
    ]),
  );
}

void openActivity(BuildContext context, String sid) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => Scaffold(body: ActivityPage(sid))));

/* ---------------- page activité ---------------- */

class ActivityPage extends StatefulWidget {
  final String sid;
  const ActivityPage(this.sid, {super.key});
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  J? g;
  double? cursor; // m
  (double, double)? hilite; // segment surligné (m)
  final map = MapController();
  bool colorPace = true;

  @override
  void initState() {
    super.initState();
    Gps.I.load(widget.sid).then((x) => mounted ? setState(() => g = x) : null);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final sess = Gps.I.sessionById(widget.sid);
    if (g == null || sess == null) {
      return ColoredBox(color: rc.bg, child: Center(child: CircularProgressIndicator(color: rc.accent)));
    }
    final p = trackPts(g!);
    final d = cumDist(p);
    final ll = [for (final x in p) LatLng(x.lat, x.lon)];
    final st = actStats(g!);
    final k = kindOf(sess);
    final timed = p.length > 1 && (p.last.t ?? 0) > 0;
    final sp = splits(g!);
    final eff = s.f('segs') ? Gps.I.effortsOf(widget.sid) : <Effort>[];
    final style = mapStyleOf(s, ll.isEmpty ? null : ll.first);
    final mapH = MediaQuery.of(context).size.height * .44;
    final top = MediaQuery.of(context).padding.top;
    final cur = cursor == null ? null : pointAt(p, d, cursor!);
    final hl = hilite == null ? null : [for (final x in slice(p, d, hilite!.$1, hilite!.$2)) LatLng(x.lat, x.lon)];
    final kg = ((sess['efforts'] as List).firstOrNull as Map?)?['kg'];
    final fx = k == null ? null : Catalog.I.fx[k];
    final hs = s.f('hr') ? hrStats(p, s) : null;
    final kcal = !s.f('kcal') ? null : kcalOf(p, bw: numOf(s.me['bw'] ?? 75).toDouble(), load: k == 'ruck' ? numOf(kg).toDouble() : 0, kind: k);

    Widget stat(String v, String l) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [
              Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: rc.label)),
              const SizedBox(height: 2),
              Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
            ]),
          ),
        );

    final paceSp = [for (final x in sp) if (x.sec != null && x.len > .2) x.sec! / x.len];
    final best = paceSp.isEmpty ? 0.0 : paceSp.reduce(math.min);
    final worst = paceSp.isEmpty ? 1.0 : paceSp.reduce(math.max);

    return ColoredBox(
      color: rc.bg,
      child: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          SizedBox(
            height: mapH,
            child: Stack(children: [
              FlutterMap(
                mapController: map,
                options: MapOptions(
                  initialCameraFit: ll.length > 1
                      ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(ll), padding: EdgeInsets.fromLTRB(30, top + 60, 30, 40))
                      : null,
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                ),
                children: [
                  baseTiles(style),
                  PolylineLayer(polylines: [
                    Polyline(points: ll, strokeWidth: 8, color: Colors.white.withValues(alpha: .9)),
                    if (colorPace && timed) ...speedLines(p) else Polyline(points: ll, strokeWidth: 5, color: rc.accent),
                    if (hl != null && hl.length > 1) ...[
                      Polyline(points: hl, strokeWidth: 10, color: Colors.white),
                      Polyline(points: hl, strokeWidth: 6, color: const Color(0xFFFF5722)),
                    ],
                  ]),
                  MarkerLayer(markers: [
                    if (ll.isNotEmpty) Marker(point: ll.first, width: 20, height: 20, child: mapPin(const Color(0xFF34C759))),
                    if (ll.isNotEmpty) Marker(point: ll.last, width: 20, height: 20, child: const FinishFlag()),
                    if (cur != null) Marker(point: LatLng(cur.lat, cur.lon), width: 18, height: 18, child: mapPin(const Color(0xFF1E88E5), size: 18)),
                  ]),
                ],
              ),
              mapCredit(style, bottom: 24),
              Positioned(
                right: 12,
                bottom: 44,
                child: Column(children: [
                  if (timed)
                    roundBtn(context, colorPace ? Icons.speed_rounded : Icons.timeline_rounded, () => setState(() => colorPace = !colorPace),
                        tip: fr ? 'Couleur selon l\'allure' : 'Colour by pace', color: colorPace ? rc.accent : null),
                  const SizedBox(height: 8),
                  roundBtn(context, Icons.layers_outlined, () => pickMapStyle(context, () => setState(() {})), tip: fr ? 'Fond de carte' : 'Map style'),
                ]),
              ),
            ]),
          ),
          Container(
            decoration: BoxDecoration(color: rc.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
            transform: Matrix4.translationValues(0, -18, 0),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${sess['title']}'.replaceAll(' · COROS', ''), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label)),
              const SizedBox(height: 2),
              Text(
                  [
                    i.dShort('${sess['date']}'),
                    if (fx != null) i.tr(fx.name),
                    if (kg != null && k == 'ruck') '${i.dec(numOf(kg))} kg',
                  ].join(' · '),
                  style: TextStyle(color: rc.label2)),
              if (colorPace && timed) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Text(fr ? 'Lent' : 'Slow', style: TextStyle(fontSize: 11, color: rc.label2)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          gradient: LinearGradient(colors: [for (var x = 0; x <= 5; x++) speedColor(x / 5)])),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(fr ? 'Rapide' : 'Fast', style: TextStyle(fontSize: 11, color: rc.label2)),
                ]),
              ],
              const SizedBox(height: 12),
              CardBox(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Column(children: [
                  Row(children: [
                    stat('${i.dec(st.km)} km', fr ? 'Distance' : 'Distance'),
                    stat(timed ? fmtDur(st.moving) : '–', fr ? 'Temps de déplacement' : 'Moving time'),
                    stat(
                        isRide(k) ? (timed ? st.kmh.toStringAsFixed(1) : '–') : (timed ? fmtPace(st.paceSec) : '–'),
                        isRide(k) ? 'km/h' : (fr ? 'Allure moy. /km' : 'Avg pace /km')),
                  ]),
                  Divider(height: 1, color: rc.sep),
                  Row(children: [
                    stat('${i.n(st.up)} m', 'D+'),
                    stat(timed ? fmtDur(st.elapsed) : '–', fr ? 'Temps écoulé' : 'Elapsed'),
                    stat(
                        isRide(k)
                            ? (st.maxKmh > 0 ? st.maxKmh.toStringAsFixed(1) : '–')
                            : (best > 0 ? fmtPace(best) : '–'),
                        isRide(k) ? (fr ? 'km/h max' : 'max km/h') : (fr ? 'Meilleur km' : 'Best km')),
                  ]),
                  if (kcal != null || hs != null) ...[
                    Divider(height: 1, color: rc.sep),
                    Row(children: [
                      stat(kcal == null ? '–' : i.n(kcal.round()), 'kcal'),
                      if (hs != null) stat('${hs.avg}', fr ? 'FC moy.' : 'Avg HR'),
                      if (hs != null) stat('${hs.max}', fr ? 'FC max' : 'Max HR'),
                      if (hs == null && timed && st.elapsed > 0)
                        stat(st.km > 0 && kcal != null ? i.n((kcal / st.km).round()) : '–', fr ? 'kcal /km' : 'kcal /km'),
                    ]),
                  ],
                ]),
              ),
              if (kcal != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                  child: Text(
                      k == 'ruck' && kg != null
                          ? (fr
                              ? 'Calories estimées avec ton poids (${i.n(numOf(s.me['bw'] ?? 75))} kg) et ton sac (${i.dec(numOf(kg))} kg), selon la pente (Pandolf).'
                              : 'Calories estimated from your weight and pack, with the slope (Pandolf).')
                          : (fr ? 'Calories estimées avec ton poids (${i.n(numOf(s.me['bw'] ?? 75))} kg), selon vitesse et pente.' : 'Calories estimated from your weight, speed and slope.'),
                      style: TextStyle(fontSize: 12, color: rc.label3)),
                ),
              if (eff.isNotEmpty) ...[
                Header(fr ? 'Segments' : 'Segments'),
                Group([
                  for (final e in eff)
                    _effortCell(context, e, () {
                      setState(() => hilite = hilite == (e.a, e.b) ? null : (e.a, e.b));
                      final part = slice(p, d, e.a, e.b);
                      if (part.length > 1) {
                        map.fitCamera(CameraFit.bounds(
                            bounds: LatLngBounds.fromPoints([for (final x in part) LatLng(x.lat, x.lon)]),
                            padding: EdgeInsets.fromLTRB(40, top + 70, 40, 50)));
                      }
                    }),
                ]),
              ],
              if (s.f('best')) ActivityBest(widget.sid, k),
              const SizedBox(height: 12),
              if (timed && st.km > .2 && s.f('segs'))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: rc.accent),
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => Scaffold(body: SegmentCreatePage(widget.sid))))
                      .then((_) => mounted ? setState(() {}) : null),
                  icon: const Icon(Icons.add_road_rounded),
                  label: Text(fr ? 'Créer un segment' : 'Create a segment'),
                ),
              if (timed) ...[
                Header(isRide(k) ? (fr ? 'Vitesse et altitude' : 'Speed and elevation') : (fr ? 'Allure et altitude' : 'Pace and elevation')),
                CardBox(
                  padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
                  child: LayoutBuilder(
                    builder: (c, bc) => GestureDetector(
                      onHorizontalDragUpdate: (u) => setState(() => cursor = ((u.localPosition.dx - 40) / (bc.maxWidth - 40)).clamp(0, 1) * d.last),
                      onTapDown: (u) => setState(() => cursor = ((u.localPosition.dx - 40) / (bc.maxWidth - 40)).clamp(0, 1) * d.last),
                      onHorizontalDragEnd: (_) => setState(() => cursor = null),
                      child: SizedBox(
                          height: 190,
                          child: CustomPaint(size: Size.infinite, painter: PaceChartP(p, d, rc, ride: isRide(k), cursor: cursor))),
                    ),
                  ),
                ),
                if (cur != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_cursorText(p, d, cursor!, k, fr, i.dec), textAlign: TextAlign.center, style: TextStyle(color: rc.label2)),
                  ),
              ],
              if (hs != null) ...[
                Header(fr ? 'Fréquence cardiaque' : 'Heart rate'),
                CardBox(
                  padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
                  child: SizedBox(height: 140, child: CustomPaint(size: Size.infinite, painter: HrChartP(p, d, hs, rc, cursor: cursor))),
                ),
                const SizedBox(height: 10),
                CardBox(child: HrZones(hs)),
              ],
              if (sp.length > 1) ...[
                Header(fr ? 'Kilomètre par kilomètre' : 'Kilometre by kilometre'),
                CardBox(
                  child: Column(children: [
                    Row(children: [
                      SizedBox(width: 40, child: Text('km', style: TextStyle(fontSize: 12, color: rc.label3))),
                      Expanded(child: Text(isRide(k) ? 'km/h' : (fr ? 'Allure' : 'Pace'), style: TextStyle(fontSize: 12, color: rc.label3))),
                      SizedBox(width: 74, child: Text(fr ? 'Dénivelé' : 'Climb', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: rc.label3))),
                    ]),
                    const SizedBox(height: 6),
                    for (final x in sp)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(children: [
                          SizedBox(
                              width: 40,
                              child: Text(x.len < .95 ? i.dec((((x.km - 1) + x.len) * 10).round() / 10) : '${x.km}',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: rc.label))),
                          Expanded(
                            child: LayoutBuilder(builder: (c, bc) {
                              final ps = x.sec == null || x.len <= 0 ? null : x.sec! / x.len;
                              // barre plus longue = plus rapide
                              final f = ps == null || worst <= best ? .5 : 1 - (ps - best) / (worst - best) * .7;
                              return Stack(children: [
                                Container(
                                  height: 24,
                                  width: math.max(70, bc.maxWidth * f),
                                  decoration: BoxDecoration(
                                      color: ps == best ? rc.accent : rc.accent.withValues(alpha: .35), borderRadius: BorderRadius.circular(6)),
                                ),
                                Positioned(
                                  left: 8,
                                  top: 4,
                                  child: Text(
                                      ps == null ? '–' : (isRide(k) ? (3600 / ps).toStringAsFixed(1) : fmtPace(ps)),
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ps == best ? Colors.white : rc.label)),
                                ),
                              ]);
                            }),
                          ),
                          SizedBox(
                              width: 74,
                              child: Text('+${x.up.round()} / −${x.down.round()}',
                                  textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: rc.label2))),
                        ]),
                      ),
                  ]),
                ),
              ],
              Header(fr ? 'Tracé' : 'Route'),
              Group([
                Cell(
                  lead: Icon(Icons.hiking_rounded, color: rc.accent),
                  title: fr ? 'Ajouter à mes traces (Rando)' : 'Add to my tracks (Hiking)',
                  chevron: true,
                  onTap: () {
                    final ex = tracksOf(s).where((t) => t['sid'] == widget.sid).firstOrNull;
                    if (ex != null) {
                      openTrack(context, ex['id'] as String);
                      return;
                    }
                    final tr = makeTrack('${sess['title']}'.replaceAll(' · COROS', '') + ' · ${i.dShort('${sess['date']}')}', p,
                        src: 'coros', date: '${sess['date']}', sid: widget.sid);
                    (s.st['tracks'] as List).add(tr);
                    s.save();
                    toast(context, fr ? 'Trace ajoutée dans Rando' : 'Track added to Hiking');
                  },
                ),
                Cell(
                  lead: Icon(Icons.ios_share_rounded, color: rc.accent),
                  title: fr ? 'Partager le GPX' : 'Share GPX',
                  onTap: () => Native.I.call('share', [toGpx('${sess['title']}', p)]),
                ),
                Cell(
                  lead: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF3B30)),
                  title: fr ? 'Supprimer le tracé' : 'Delete the route',
                  titleColor: const Color(0xFFFF3B30),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dd) => AlertDialog(
                        title: Text(fr ? 'Supprimer le tracé GPS ?' : 'Delete the GPS route?'),
                        content: Text(fr
                            ? 'La séance reste ; ses passages sur les segments sont retirés. Tu pourras le récupérer à nouveau depuis COROS.'
                            : 'The session stays; its segment efforts are removed. You can fetch it again from COROS.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dd, false), child: Text(i.t('cancel'))),
                          TextButton(onPressed: () => Navigator.pop(dd, true), child: Text(fr ? 'Supprimer' : 'Delete')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await Gps.I.drop(widget.sid);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ]),
            ]),
          ),
        ]),
        Positioned(top: top + 8, left: 12, child: roundBtn(context, Icons.arrow_back_rounded, () => Navigator.maybePop(context))),
      ]),
    );
  }
}

String _cursorText(List<Pt> p, List<double> d, double x, String? k, bool fr, String Function(num) dec) {
  final q = pointAt(p, d, x);
  final v = speeds(p, d);
  var j = 0;
  while (j < d.length - 1 && d[j] < x) {
    j++;
  }
  final ms = v[j];
  final pace = ms > .3 ? (isRide(k) ? '${(ms * 3.6).toStringAsFixed(1)} km/h' : '${fmtPace(1000 / ms)} /km') : '–';
  return '${dec((x / 100).round() / 10)} km · $pace${q.ele != null ? ' · ${q.ele!.round()} m' : ''}${q.t != null ? ' · ${fmtDur(q.t! - (p.first.t ?? 0))}' : ''}';
}

Widget _effortCell(BuildContext context, Effort e, VoidCallback onTap) {
  final rc = context.rc;
  final i = context.i;
  final fr = i.lang == 'fr';
  final (r, n) = Gps.I.rankOf(e);
  final km = (e.b - e.a) / 1000;
  final l = Gps.I.effortsOn(e.seg, kind: e.kind);
  final pr = l.isEmpty ? null : l.first.sec;
  return Cell(
    lead: rankIcon(r, size: 22),
    titleW: Text('${e.seg['name']}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: rc.label)),
    sub: [
      '${fmtDur(e.sec)} · ${paceOf(e.sec, km, e.kind)}',
      if (r <= 3 && n > 1) rankLabel(r, n, fr) else if (pr != null && r > 1) '+${fmtDur(e.sec - pr)} ${fr ? 'sur ton record' : 'vs PR'}',
    ].join(' · '),
    trail: IconButton(
      tooltip: fr ? 'Voir le segment' : 'See segment',
      icon: Icon(Icons.chevron_right_rounded, color: rc.label3),
      onPressed: () => openSegment(context, e.seg['id'] as String),
    ),
    onTap: onTap,
  );
}

/* ---------------- graphique allure + altitude ---------------- */

class PaceChartP extends CustomPainter {
  final List<Pt> p;
  final List<double> d;
  final RC rc;
  final bool ride;
  final double? cursor;
  PaceChartP(this.p, this.d, this.rc, {this.ride = false, this.cursor});

  @override
  void paint(Canvas cv, Size s) {
    if (p.length < 3) return;
    const left = 40.0, bottom = 18.0;
    final w = s.width - left, h = s.height - bottom;
    final total = d.last;
    // altitude en fond
    final e = smoothEle(p);
    final ev = e.where((x) => !x.isNaN).toList();
    if (ev.length > 2) {
      final mn = ev.reduce(math.min) - 10, mx = ev.reduce(math.max) + 10;
      final path = Path()..moveTo(left, h);
      for (var k = 0; k < p.length; k++) {
        if (e[k].isNaN) continue;
        path.lineTo(left + d[k] / total * w, h - (e[k] - mn) / (mx - mn) * h * .9);
      }
      path
        ..lineTo(left + w, h)
        ..close();
      cv.drawPath(path, Paint()..color = rc.label3.withValues(alpha: .18));
    }
    // allure (ou vitesse) lissée sur ± 150 m
    final v = speeds(p, d, 150);
    final vals = <double>[for (final x in v) x > .4 ? (ride ? x * 3.6 : 1000 / x) : double.nan];
    final ok = vals.where((x) => !x.isNaN).toList()..sort();
    if (ok.length < 3) return;
    var lo = ok[(ok.length * .03).floor()], hi = ok[(ok.length * .97).floor().clamp(0, ok.length - 1)];
    if (hi - lo < 1) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * .12;
    lo -= pad;
    hi += pad;
    // allure : plus rapide = plus haut (axe inversé)
    double y(double x) => ride ? h - (x - lo) / (hi - lo) * h : (x - lo) / (hi - lo) * h;
    final line = Path();
    var started = false;
    for (var k = 0; k < p.length; k++) {
      final x = vals[k];
      if (x.isNaN) {
        started = false;
        continue;
      }
      final px = left + d[k] / total * w, py = y(x.clamp(lo, hi));
      if (!started) {
        line.moveTo(px, py);
        started = true;
      } else {
        line.lineTo(px, py);
      }
    }
    cv.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = rc.accent);
    // moyenne
    final avg = ok.reduce((a, b) => a + b) / ok.length;
    final ya = y(avg);
    for (var x = left; x < left + w; x += 8) {
      cv.drawLine(Offset(x, ya), Offset(x + 4, ya), Paint()
        ..color = rc.label2
        ..strokeWidth = 1);
    }
    final tp = TextPainter(textDirection: TextDirection.ltr);
    void txt(String t, Offset o, [Color? c]) {
      tp.text = TextSpan(text: t, style: TextStyle(fontSize: 10, color: c ?? rc.label2, fontFamily: 'SpaceGrotesk'));
      tp.layout();
      tp.paint(cv, o);
    }

    String f(double x) => ride ? x.toStringAsFixed(0) : fmtPace(x);
    txt(f(ride ? hi : lo), const Offset(0, 0));
    txt(f(ride ? lo : hi), Offset(0, h - 12));
    txt(f(avg), Offset(0, (ya - 6).clamp(12, h - 24)), rc.label);
    txt('0', Offset(left, h + 4));
    txt('${(total / 1000).toStringAsFixed(1)} km', Offset(left + w - 36, h + 4));
    if (cursor != null) {
      final cx = left + cursor! / total * w;
      cv.drawLine(Offset(cx, 0), Offset(cx, h), Paint()
        ..color = rc.label
        ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(PaceChartP o) => o.cursor != cursor || o.p != p;
}

/* ---------------- création d'un segment ---------------- */

class SegmentCreatePage extends StatefulWidget {
  final String sid;
  const SegmentCreatePage(this.sid, {super.key});
  @override
  State<SegmentCreatePage> createState() => _SegmentCreatePageState();
}

class _SegmentCreatePageState extends State<SegmentCreatePage> {
  J? g;
  late List<Pt> p;
  late List<double> d;
  RangeValues r = const RangeValues(0, 1);
  final name = TextEditingController();
  final map = MapController();
  bool saving = false;

  @override
  void initState() {
    super.initState();
    Gps.I.load(widget.sid).then((x) {
      if (x == null || !mounted) return;
      setState(() {
        g = x;
        p = trackPts(x);
        d = cumDist(p);
        // par défaut : la plus belle montée de l'activité, sinon le premier kilomètre
        r = _bestClimb() ?? RangeValues(0, math.min(d.last, 1000));
      });
    });
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  /// Plus forte montée continue (au moins 200 m de long et 20 m de D+).
  RangeValues? _bestClimb() {
    final e = smoothEle(p);
    if (e.any((x) => x.isNaN)) return null;
    var bestGain = 0.0;
    RangeValues? best;
    var lowK = 0;
    for (var k = 1; k < p.length; k++) {
      if (e[k] < e[lowK]) lowK = k;
      // la montée s'arrête si on redescend de plus de 15 m
      final gain = e[k] - e[lowK];
      if (gain > bestGain && d[k] - d[lowK] >= 200) {
        bestGain = gain;
        best = RangeValues(d[lowK], d[k]);
      }
      if (k + 1 < p.length && e[k + 1] < e[k] - 15) lowK = k + 1;
    }
    return bestGain >= 20 ? best : null;
  }

  void _nudge(bool start, double m) {
    setState(() {
      final total = d.last;
      var a = r.start, b = r.end;
      if (start) {
        a = (a + m).clamp(0, b - 100);
      } else {
        b = (b + m).clamp(a + 100, total);
      }
      r = RangeValues(a, b);
    });
  }

  Future<void> _save() async {
    final fr = context.i.lang == 'fr';
    final part = slice(p, d, r.start, r.end);
    final (avg, _) = gradeOf(part);
    final km = (r.end - r.start) / 1000;
    var nm = name.text.trim();
    if (nm.isEmpty) {
      nm = avg >= 3
          ? (fr ? 'Montée ${context.i.dec((km * 10).round() / 10)} km à ${avg.toStringAsFixed(0)} %' : 'Climb ${km.toStringAsFixed(1)} km at ${avg.toStringAsFixed(0)}%')
          : avg <= -3
              ? (fr ? 'Descente ${context.i.dec((km * 10).round() / 10)} km' : 'Descent ${km.toStringAsFixed(1)} km')
              : (fr ? 'Segment ${context.i.dec((km * 10).round() / 10)} km' : 'Segment ${km.toStringAsFixed(1)} km');
    }
    setState(() => saving = true);
    final s = App.read(context);
    final sg = makeSegment(nm, part, from: widget.sid);
    (s.st['segments'] as List? ?? (s.st['segments'] = <dynamic>[])).add(sg);
    final n = await Gps.I.matchSegmentAll(sg);
    if (!mounted) return;
    toast(context, fr ? 'Segment créé · $n passage${n > 1 ? 's' : ''} trouvé${n > 1 ? 's' : ''}' : 'Segment created · $n effort${n > 1 ? 's' : ''} found');
    Navigator.pop(context);
    openSegment(context, sg['id'] as String);
  }

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    if (g == null) return ColoredBox(color: rc.bg, child: Center(child: CircularProgressIndicator(color: rc.accent)));
    final ll = [for (final x in p) LatLng(x.lat, x.lon)];
    final part = slice(p, d, r.start, r.end);
    final pl = [for (final x in part) LatLng(x.lat, x.lon)];
    final (avg, mx) = gradeOf(part);
    final e = smoothEle(part);
    final (up, _) = climb(e);
    final sec = timeAt(p, d, r.end) - timeAt(p, d, r.start);
    final k = kindOf(Gps.I.sessionById(widget.sid) ?? const {});
    final style = mapStyleOf(context.store, ll.first);
    final top = MediaQuery.of(context).padding.top;
    final prof = profile(g!, 160);

    return ColoredBox(
      color: rc.bg,
      child: Column(children: [
        Expanded(
          child: Stack(children: [
            FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCameraFit: CameraFit.bounds(bounds: LatLngBounds.fromPoints(ll), padding: EdgeInsets.fromLTRB(30, top + 70, 30, 30)),
                maxZoom: 19,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              ),
              children: [
                baseTiles(style),
                PolylineLayer(polylines: [
                  Polyline(points: ll, strokeWidth: 5, color: const Color(0xFF8E8E93)),
                  Polyline(points: pl, strokeWidth: 10, color: Colors.white),
                  Polyline(points: pl, strokeWidth: 6, color: const Color(0xFFFF5722)),
                ]),
                MarkerLayer(markers: [
                  Marker(point: pl.first, width: 22, height: 22, child: mapPin(const Color(0xFF34C759), size: 22)),
                  Marker(point: pl.last, width: 22, height: 22, child: const FinishFlag()),
                ]),
              ],
            ),
            mapCredit(style),
            Positioned(top: top + 8, left: 12, child: roundBtn(context, Icons.close_rounded, () => Navigator.maybePop(context))),
            Positioned(
              top: top + 14,
              left: 70,
              right: 70,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: rc.card.withValues(alpha: .95), borderRadius: BorderRadius.circular(14)),
                child: Text(fr ? 'Choisis le début et la fin' : 'Pick the start and the end',
                    textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, color: rc.label)),
              ),
            ),
          ]),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(color: rc.bg, boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x33000000))]),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 56,
              child: CustomPaint(
                  size: Size.infinite,
                  painter: ProfileP(prof, rc.label3, rc.label3, small: true, cursor: null),
                  foregroundPainter: _SelP(r.start / d.last, r.end / d.last, const Color(0xFFFF5722))),
            ),
            RangeSlider(
              values: r,
              min: 0,
              max: d.last,
              activeColor: const Color(0xFFFF5722),
              onChanged: (v) {
                if (v.end - v.start < 100) return;
                setState(() => r = v);
              },
            ),
            Row(children: [
              _nudgeBtns(context, fr ? 'Début' : 'Start', (m) => _nudge(true, m)),
              const Spacer(),
              _nudgeBtns(context, fr ? 'Fin' : 'End', (m) => _nudge(false, m)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _mini(context, '${i.dec(((r.end - r.start) / 10).round() / 100)} km', 'Distance'),
              _mini(context, gradeTxt(avg, fr), fr ? 'Pente moy.' : 'Avg grade'),
              _mini(context, '${up.round()} m', 'D+'),
              _mini(context, fmtDur(sec), paceOf(sec, (r.end - r.start) / 1000, k)),
            ]),
            if (mx >= 8)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(fr ? 'Pente maxi ${mx.toStringAsFixed(0)} % sur 100 m' : 'Max grade ${mx.toStringAsFixed(0)}% over 100 m',
                    style: TextStyle(fontSize: 12, color: rc.label2)),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: name,
              maxLength: 60,
              decoration: InputDecoration(
                hintText: fr ? 'Nom du segment (ex. Côte du château)' : 'Segment name (e.g. Castle hill)',
                counterText: '',
                filled: true,
                fillColor: rc.card,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            saving
                ? Center(child: Padding(padding: const EdgeInsets.all(8), child: CircularProgressIndicator(color: rc.accent)))
                : Btn(fr ? 'Créer le segment' : 'Create segment', _save),
          ]),
        ),
      ]),
    );
  }
}

Widget _nudgeBtns(BuildContext context, String l, void Function(double) f) {
  final rc = context.rc;
  Widget b(String t, double m) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => f(m),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: rc.accent)),
        ),
      );
  return Row(mainAxisSize: MainAxisSize.min, children: [
    b('−10 m', -10),
    Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
    b('+10 m', 10),
  ]);
}

class _SelP extends CustomPainter {
  final double a, b;
  final Color c;
  _SelP(this.a, this.b, this.c);
  @override
  void paint(Canvas cv, Size s) {
    cv.drawRect(Rect.fromLTRB(s.width * a, 0, s.width * b, s.height), Paint()..color = c.withValues(alpha: .25));
    final p = Paint()
      ..color = c
      ..strokeWidth = 2;
    cv.drawLine(Offset(s.width * a, 0), Offset(s.width * a, s.height), p);
    cv.drawLine(Offset(s.width * b, 0), Offset(s.width * b, s.height), p);
  }

  @override
  bool shouldRepaint(_SelP o) => o.a != a || o.b != b;
}


/* ---------------- fréquence cardiaque ---------------- */

const zoneColors = [Color(0xFF8E8E93), Color(0xFF2979FF), Color(0xFF34C759), Color(0xFFFF9500), Color(0xFFFF3B30)];

class HrZones extends StatelessWidget {
  final HrStats h;
  const HrZones(this.h, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final fr = context.i.lang == 'fr';
    final tot = h.zones.fold<double>(0, (a, b) => a + b);
    const names = [('Récup', 'Recovery'), ('Endurance', 'Endurance'), ('Tempo', 'Tempo'), ('Seuil', 'Threshold'), ('Max', 'Max')];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var z = 4; z >= 0; z--)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            SizedBox(
              width: 104,
              child: Text('Z${z + 1} ${fr ? names[z].$1 : names[z].$2}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: rc.label)),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (c, bc) => Stack(children: [
                  Container(height: 18, decoration: BoxDecoration(color: rc.fill, borderRadius: BorderRadius.circular(5))),
                  Container(
                    height: 18,
                    width: tot == 0 ? 0 : bc.maxWidth * h.zones[z] / tot,
                    decoration: BoxDecoration(color: zoneColors[z], borderRadius: BorderRadius.circular(5)),
                  ),
                ]),
              ),
            ),
            SizedBox(
              width: 76,
              child: Text('${fmtDur(h.zones[z])} · ${tot == 0 ? 0 : (h.zones[z] / tot * 100).round()} %',
                  textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: rc.label2)),
            ),
          ]),
        ),
      const SizedBox(height: 6),
      Text(
          fr
              ? 'Zones calculées sur une FC max de ${h.hrMax} (modifiable dans Réglages › Profil).'
              : 'Zones based on a max HR of ${h.hrMax} (change it in Settings › Profile).',
          style: TextStyle(fontSize: 12, color: rc.label3)),
    ]);
  }
}

class HrChartP extends CustomPainter {
  final List<Pt> p;
  final List<double> d;
  final HrStats h;
  final RC rc;
  final double? cursor;
  HrChartP(this.p, this.d, this.h, this.rc, {this.cursor});
  @override
  void paint(Canvas cv, Size s) {
    const left = 40.0, bottom = 18.0;
    final w = s.width - left, hh = s.height - bottom;
    final vals = [for (final x in p) x.hr];
    final ok = vals.whereType<int>().toList();
    if (ok.length < 3) return;
    final lo = math.max(40, ok.reduce(math.min) - 5).toDouble(), hi = (ok.reduce(math.max) + 5).toDouble();
    double y(num v) => hh - (v - lo) / (hi - lo) * hh;
    // bandes de zones
    for (var z = 0; z < 5; z++) {
      final a = h.hrMax * hrZonePct[z], b = z < 4 ? h.hrMax * hrZonePct[z + 1] : hi;
      if (b < lo || a > hi) continue;
      cv.drawRect(Rect.fromLTRB(left, y(math.min(b, hi)), left + w, y(math.max(a, lo))), Paint()..color = zoneColors[z].withValues(alpha: .08));
    }
    final path = Path();
    var on = false;
    for (var k = 0; k < p.length; k++) {
      final v = vals[k];
      if (v == null) {
        on = false;
        continue;
      }
      final o = Offset(left + d[k] / d.last * w, y(v));
      if (!on) {
        path.moveTo(o.dx, o.dy);
        on = true;
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    cv.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = const Color(0xFFFF3B30));
    final tp = TextPainter(textDirection: TextDirection.ltr);
    void txt(String t, Offset o) {
      tp.text = TextSpan(text: t, style: TextStyle(fontSize: 10, color: rc.label2, fontFamily: 'SpaceGrotesk'));
      tp.layout();
      tp.paint(cv, o);
    }

    txt('${hi.round()}', Offset.zero);
    txt('${lo.round()}', Offset(0, hh - 12));
    txt('${h.avg} moy', Offset(0, (y(h.avg) - 6).clamp(12, hh - 24)));
    if (cursor != null) {
      final cx = left + cursor! / d.last * w;
      cv.drawLine(Offset(cx, 0), Offset(cx, hh), Paint()
        ..color = rc.label
        ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(HrChartP o) => o.cursor != cursor || o.p != p;
}
