/// Forme et fatigue, meilleurs efforts GPS et « Ma carte » (toutes les sorties superposées).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../core/catalog.dart';
import '../core/features.dart' show J;
import '../core/fmt.dart';
import '../core/gps.dart';
import '../core/hike.dart';
import '../core/insights.dart';
import 'activity.dart';
import 'hike_map.dart';
import 'kit.dart';

/* ---------------- forme et fatigue ---------------- */

class FormCard extends StatelessWidget {
  const FormCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final ser = formSeries(s);
    if (ser.isEmpty) return const SizedBox();
    final f = ser.last;
    final (t, tip, c) = formStatus(f, fr);
    final col = [const Color(0xFF34C759), const Color(0xFFFF9500), const Color(0xFFFF3B30), const Color(0xFF2979FF)][c];
    Widget num(String v, String l, Color cc) => Expanded(
          child: Column(children: [
            Text(v, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cc)),
            Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Header(fr ? 'Forme et fatigue' : 'Fitness and fatigue'),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label))),
          ]),
          const SizedBox(height: 4),
          Text(tip, style: TextStyle(color: rc.label2)),
          const SizedBox(height: 14),
          Row(children: [
            num(f.ctl.round().toString(), fr ? 'Forme' : 'Fitness', const Color(0xFF2979FF)),
            num(f.atl.round().toString(), fr ? 'Fatigue' : 'Fatigue', const Color(0xFFE91E63)),
            num('${f.tsb >= 0 ? '+' : ''}${f.tsb.round()}', fr ? 'Fraîcheur' : 'Form', f.tsb >= 0 ? const Color(0xFF34C759) : const Color(0xFFFF9500)),
          ]),
          const SizedBox(height: 12),
          SizedBox(height: 150, child: CustomPaint(size: Size.infinite, painter: _FormP(ser, rc))),
          const SizedBox(height: 8),
          Text(
              fr
                  ? 'Forme : ta charge moyenne des 6 dernières semaines. Fatigue : celle des 7 derniers jours. Fraîcheur = forme − fatigue. La charge, ce sont les points de tes séances.'
                  : 'Fitness: your average load over 6 weeks. Fatigue: over 7 days. Form = fitness − fatigue. Load is your session points.',
              style: TextStyle(fontSize: 12, color: rc.label3)),
        ]),
      ),
    ]);
  }
}

class _FormP extends CustomPainter {
  final List<FormDay> d;
  final RC rc;
  _FormP(this.d, this.rc);
  @override
  void paint(Canvas cv, Size s) {
    if (d.length < 2) return;
    const bottom = 16.0;
    final h = s.height - bottom;
    var hi = 1.0, lo = 0.0;
    for (final x in d) {
      hi = math.max(hi, math.max(x.ctl, x.atl));
      lo = math.min(lo, x.tsb);
    }
    hi *= 1.1;
    double y(double v) => h - (v - lo) / (hi - lo) * h;
    double x(int k) => k / (d.length - 1) * s.width;
    // fraîcheur en barres
    final z = y(0);
    for (var k = 0; k < d.length; k++) {
      final v = d[k].tsb;
      cv.drawRect(Rect.fromLTRB(x(k) - 1, math.min(z, y(v)), x(k) + 1, math.max(z, y(v))),
          Paint()..color = (v >= 0 ? const Color(0xFF34C759) : const Color(0xFFFF9500)).withValues(alpha: .45));
    }
    cv.drawLine(Offset(0, z), Offset(s.width, z), Paint()
      ..color = rc.sep
      ..strokeWidth = 1);
    void line(double Function(FormDay) f, Color c) {
      final p = Path()..moveTo(x(0), y(f(d[0])));
      for (var k = 1; k < d.length; k++) {
        p.lineTo(x(k), y(f(d[k])));
      }
      cv.drawPath(p, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = c);
    }

    line((f) => f.atl, const Color(0xFFE91E63));
    line((f) => f.ctl, const Color(0xFF2979FF));
    final tp = TextPainter(textDirection: TextDirection.ltr);
    void txt(String t, Offset o) {
      tp.text = TextSpan(text: t, style: TextStyle(fontSize: 10, color: rc.label2, fontFamily: 'SpaceGrotesk'));
      tp.layout();
      tp.paint(cv, o);
    }

    txt('${d.first.d.day}/${d.first.d.month}', Offset(0, h + 3));
    txt('${d.last.d.day}/${d.last.d.month}', Offset(s.width - 28, h + 3));
  }

  @override
  bool shouldRepaint(_FormP o) => o.d != d;
}

/* ---------------- meilleurs efforts ---------------- */

/// Section des records GPS (onglet Progrès › Records).
class BestEffortsSection extends StatefulWidget {
  const BestEffortsSection({super.key});
  @override
  State<BestEffortsSection> createState() => _BestEffortsSectionState();
}

class _BestEffortsSectionState extends State<BestEffortsSection> {
  String? kind;

  @override
  void initState() {
    super.initState();
    Gps.I.ensureBest();
  }

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    return ValueListenableBuilder<int>(
      valueListenable: Gps.I.tick,
      builder: (c, _, __) {
        final kinds = Gps.I.bestKinds();
        if (kinds.isEmpty) return const SizedBox();
        final k = kind != null && kinds.contains(kind) ? kind! : kinds.first;
        final rows = [
          for (final dd in bestDists)
            if (Gps.I.bestList(dd, k).isNotEmpty) Gps.I.bestList(dd, k).first,
        ];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Header(fr ? 'Meilleurs efforts (GPS)' : 'Best efforts (GPS)'),
          if (kinds.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(children: [for (final x in kinds) ChipBtn(i.tr(Catalog.I.fx[x]?.name ?? x).split(' /').first, x == k, () => setState(() => kind = x))]),
            ),
          Group([
            for (final r in rows)
              Cell(
                lead: rankIcon(1, size: 22),
                title: bestLabel(r.dist, fr),
                sub: '${paceOf(r.sec, r.dist / 1000, k)} · ${i.dShort('${r.sess['date']}')}',
                trail: Text(fmtDur(r.sec), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
                onTap: () => openActivity(context, r.sess['id'] as String),
              ),
          ]),
        ]);
      },
    );
  }
}

/// Meilleurs efforts d'une activité, avec la médaille s'il s'agit d'un record.
class ActivityBest extends StatelessWidget {
  final String sid;
  final String? kind;
  const ActivityBest(this.sid, this.kind, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final v = Gps.I.idx[sid];
    final be = v is Map && v['be'] is Map ? (v['be'] as Map) : const {};
    if (be.isEmpty || kind == null) return const SizedBox();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Header(fr ? 'Meilleurs efforts' : 'Best efforts'),
      Group([
        for (final dd in bestDists)
          if (be['$dd'] != null)
            () {
              final l = Gps.I.bestList(dd, kind!);
              final r = l.indexWhere((x) => x.sess['id'] == sid) + 1;
              final sec = numOf(be['$dd']).toDouble();
              return Cell(
                lead: rankIcon(r, size: 22),
                title: bestLabel(dd, fr),
                sub: [
                  paceOf(sec, dd / 1000, kind),
                  if (r >= 1 && r <= 3 && l.length > 1) rankLabel(r, l.length, fr) else if (r > 1) '+${fmtDur(sec - l.first.sec)} ${fr ? 'sur ton record' : 'vs PR'}',
                ].join(' · '),
                trail: Text(fmtDur(sec), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
              );
            }(),
      ]),
    ]);
  }
}

/* ---------------- ma carte ---------------- */

/// Toutes les sorties GPS sur une carte (Rando › Carte).
class HeatPane extends StatefulWidget {
  const HeatPane({super.key});
  @override
  State<HeatPane> createState() => _HeatPaneState();
}

class _HeatPaneState extends State<HeatPane> {
  String per = 'year';
  String? kind;
  List<(J, J)>? data;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    final now = DateTime.now();
    final from = switch (per) {
      'month' => isoDate(now.subtract(const Duration(days: 30))),
      'year' => isoDate(DateTime(now.year - 1, now.month, now.day)),
      _ => null,
    };
    final x = await Gps.I.loadAll(kind: kind, from: from);
    if (mounted) {
      setState(() {
        data = x;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final s = context.store;
    final lines = <Polyline>[];
    final all = <LatLng>[];
    var km = 0.0, up = 0.0;
    for (final (_, g) in data ?? const <(J, J)>[]) {
      final p = trackPts(g);
      final step = math.max(1, p.length ~/ 400);
      final ll = [for (var k = 0; k < p.length; k += step) LatLng(p[k].lat, p[k].lon)];
      if (ll.length < 2) continue;
      lines.add(Polyline(points: ll, strokeWidth: 3, color: const Color(0xFFFF3D00).withValues(alpha: .38)));
      all.addAll([ll.first, ll.last]);
      km += numOf(g['km']);
      up += numOf(g['up']);
    }
    final kinds = <String>{for (final e in Gps.I.idx.keys) if (Gps.I.sessionById(e) != null) kindOf(Gps.I.sessionById(e)!) ?? ''}..remove('');
    final style = mapStyleOf(s, all.isEmpty ? null : all.first);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Seg<String>([('month', fr ? '30 jours' : '30 days'), ('year', fr ? '12 mois' : '12 months'), ('all', fr ? 'Tout' : 'All')], per, (v) {
        per = v;
        _load();
      }),
      if (kinds.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(children: [
            ChipBtn(fr ? 'Toutes' : 'All', kind == null, () {
              kind = null;
              _load();
            }),
            for (final k in gpsKinds)
              if (kinds.contains(k))
                ChipBtn(i.tr(Catalog.I.fx[k]?.name ?? k).split(' /').first, kind == k, () {
                  kind = k;
                  _load();
                }),
          ]),
        ),
      const SizedBox(height: 10),
      Text(
          loading
              ? (fr ? 'Chargement…' : 'Loading…')
              : (fr
                  ? '${lines.length} sortie${lines.length > 1 ? 's' : ''} · ${i.dec((km * 10).round() / 10)} km · ${i.n(up)} m D+'
                  : '${lines.length} outing${lines.length > 1 ? 's' : ''} · ${i.dec((km * 10).round() / 10)} km · ${i.n(up)} m climb'),
          style: TextStyle(color: rc.label2)),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .55,
          child: all.length < 2
              ? ColoredBox(
                  color: rc.card,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                          loading
                              ? ''
                              : (fr
                                  ? 'Aucune sortie avec tracé sur cette période. Enregistre une sortie GPS ou récupère tes tracés COROS (Segments).'
                                  : 'No outing with a route in this period.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: rc.label2)),
                    ),
                  ),
                )
              : Stack(children: [
                  FlutterMap(
                    key: ValueKey('$per$kind${lines.length}'),
                    options: MapOptions(
                      initialCameraFit: CameraFit.bounds(bounds: LatLngBounds.fromPoints(all), padding: const EdgeInsets.all(30)),
                      maxZoom: 18,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                    ),
                    children: [baseTiles(style), PolylineLayer(polylines: lines)],
                  ),
                  mapCredit(style),
                ]),
        ),
      ),
    ]);
  }
}
