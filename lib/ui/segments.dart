/// Segments façon Strava : liste, page du segment avec record, classement de mes passages et progression.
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
import 'activity.dart';
import 'hike.dart';
import 'hike_map.dart';
import 'kit.dart';
import 'sheets.dart';

void openSegment(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => Scaffold(body: SegmentPage(id))));

String gradeTxt(num g, [bool fr = true]) {
  final v = '${g >= 0 ? '' : '−'}${g.abs().toStringAsFixed(1)} %';
  return fr ? v.replaceAll('.', ',') : v.replaceAll(' %', '%');
}

/// Couleur d'une pente : vert (plat) → jaune → orange → rouge (raide).
Color gradeColor(double g) {
  final a = g.abs();
  if (a < 3) return const Color(0xFF34C759);
  if (a < 6) return const Color(0xFFFFCC00);
  if (a < 9) return const Color(0xFFFF9500);
  if (a < 12) return const Color(0xFFFF3B30);
  return const Color(0xFF8E0000);
}

/* ---------------- liste (dans l'onglet Rando) ---------------- */

/// Contenu de l'onglet Rando › Segments.
List<Widget> segmentsPane(BuildContext context, String q) {
  final s = context.store;
  final i = context.i;
  final rc = context.rc;
  final fr = i.lang == 'fr';
  final lq = q.trim().toLowerCase();
  final segs = Gps.I.segments.where((x) => lq.isEmpty || '${x['name']}'.toLowerCase().contains(lq)).toList();
  String lastOf(J sg) {
    final l = Gps.I.effortsOn(sg).map((e) => e.date).toList()..sort();
    return l.isEmpty ? '${sg['created']}' : l.last;
  }

  segs.sort((a, b) {
    if (a['star'] == true && b['star'] != true) return -1;
    if (b['star'] == true && a['star'] != true) return 1;
    return lastOf(b).compareTo(lastOf(a));
  });
  final nGps = Gps.I.idx.values.where((v) => v is Map && v['none'] != true).length;
  final todo = s.sessions.where((x) => gpsCapable(x) && !Gps.I.idx.containsKey(x['id'])).length;

  return [
    ValueListenableBuilder<int>(
      valueListenable: Gps.I.tick,
      builder: (c, _, __) => CardBox(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.satellite_alt_rounded, color: rc.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  fr ? '$nGps séance${nGps > 1 ? 's' : ''} avec tracé GPS' : '$nGps session${nGps > 1 ? 's' : ''} with a GPS route',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: rc.label)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              Gps.I.syncing
                  ? (fr ? 'Récupération des tracés COROS… ${Gps.I.syncDone}/${Gps.I.syncTotal}' : 'Fetching COROS routes… ${Gps.I.syncDone}/${Gps.I.syncTotal}')
                  : todo > 0
                      ? (fr
                          ? "$todo séance${todo > 1 ? 's' : ''} COROS sans tracé. Récupère-les pour retrouver tes anciens passages sur les segments (COROS : 50 par jour)."
                          : '$todo COROS session${todo > 1 ? 's' : ''} without a route. Fetch them to find past efforts (COROS: 50 a day).')
                      : (fr ? 'Les nouvelles séances COROS arrivent avec leur tracé.' : 'New COROS sessions come with their route.'),
              style: TextStyle(fontSize: 13, color: rc.label2)),
          if (Gps.I.syncing) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
                value: Gps.I.syncTotal == 0 ? null : Gps.I.syncDone / Gps.I.syncTotal, color: rc.accent, backgroundColor: rc.fill),
          ] else if (todo > 0 && s.coros['on'] == true) ...[
            const SizedBox(height: 10),
            Btn(fr ? 'Récupérer les tracés (60 derniers jours)' : 'Fetch routes (last 60 days)', () async {
              final m = ScaffoldMessenger.of(context);
              final n = await Gps.I.syncRecent();
              toastM(m, fr ? '$n tracé${n > 1 ? 's' : ''} récupéré${n > 1 ? 's' : ''}' : '$n route${n > 1 ? 's' : ''} fetched');
            }, small: true),
          ],
        ]),
      ),
    ),
    const SizedBox(height: 10),
    if (segs.isEmpty)
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.add_road_rounded, size: 40, color: rc.accent),
          const SizedBox(height: 8),
          Text(fr ? 'Crée ton premier segment' : 'Create your first segment',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label)),
          const SizedBox(height: 6),
          Text(
              fr
                  ? "Une côte, une ligne droite, ton tour de stade… Ouvre une séance avec tracé (Journal › séance › carte) puis « Créer un segment ». Chaque fois que tu repasses dessus, ton temps est enregistré et classé : record, 2e, 3e…"
                  : 'A hill, a straight, your loop… Open a session with a route (Log › session › map) then “Create a segment”. Every time you pass it again, your time is recorded and ranked.',
              textAlign: TextAlign.center,
              style: TextStyle(color: rc.label2)),
        ]),
      ),
    for (final sg in segs) SegCard(sg),
  ];
}

class SegCard extends StatelessWidget {
  final J sg;
  const SegCard(this.sg, {super.key});
  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final all = Gps.I.effortsOn(sg);
    final kinds = {for (final e in all) e.kind};
    final pts = trackPts(sg);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: rc.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openSegment(context, sg['id'] as String),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 62,
                height: 62,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: rc.fill, borderRadius: BorderRadius.circular(12)),
                child: CustomPaint(painter: ShapeP(pts, const Color(0xFFFF5722))),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (sg['star'] == true) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.star_rounded, size: 17, color: Color(0xFFFFB300))),
                    Expanded(
                        child: Text('${sg['name']}',
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: rc.label))),
                  ]),
                  const SizedBox(height: 3),
                  Text('${i.dec(numOf(sg['km']))} km · ${gradeTxt(numOf(sg['grade']), fr)} · ${i.n(numOf(sg['up']))} m D+',
                      style: TextStyle(fontSize: 13, color: rc.label2)),
                  const SizedBox(height: 5),
                  if (all.isEmpty)
                    Text(fr ? 'Aucun passage' : 'No effort yet', style: TextStyle(fontSize: 13, color: rc.label3))
                  else
                    Wrap(spacing: 10, runSpacing: 2, children: [
                      for (final k in kinds.take(3))
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          rankIcon(1, size: 15),
                          const SizedBox(width: 3),
                          Text(
                              '${fmtDur(Gps.I.effortsOn(sg, kind: k).first.sec)}${kinds.length > 1 ? ' ${_kindName(context, k)}' : ''}',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: rc.label)),
                        ]),
                      Text('· ${all.length} passage${all.length > 1 ? 's' : ''}', style: TextStyle(fontSize: 13, color: rc.label2)),
                    ]),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: rc.label3),
            ]),
          ),
        ),
      ),
    );
  }
}

String _kindName(BuildContext context, String k) {
  final fx = Catalog.I.fx[k];
  return fx == null ? k : context.i.tr(fx.name).toLowerCase();
}

/* ---------------- page du segment ---------------- */

class SegmentPage extends StatefulWidget {
  final String id;
  const SegmentPage(this.id, {super.key});
  @override
  State<SegmentPage> createState() => _SegmentPageState();
}

class _SegmentPageState extends State<SegmentPage> {
  String? kind;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final sg = Gps.I.segments.where((x) => x['id'] == widget.id).firstOrNull;
    if (sg == null) return RPage(title: '', back: 'Segments', children: const []);
    final pts = trackPts(sg);
    final ll = [for (final x in pts) LatLng(x.lat, x.lon)];
    final all = Gps.I.effortsOn(sg);
    final kinds = <String>[];
    for (final e in all) {
      if (!kinds.contains(e.kind)) kinds.add(e.kind);
    }
    // type par défaut : celui où il y a le plus de passages
    kinds.sort((a, b) => all.where((e) => e.kind == b).length.compareTo(all.where((e) => e.kind == a).length));
    final k = kind != null && kinds.contains(kind) ? kind : (kinds.isEmpty ? null : kinds.first);
    final list = k == null ? <Effort>[] : Gps.I.effortsOn(sg, kind: k);
    final pr = list.firstOrNull;
    final km = numOf(sg['km']).toDouble();
    final style = mapStyleOf(s, ll.isEmpty ? null : ll.first);
    final top = MediaQuery.of(context).padding.top;
    final byDate = [...list]..sort((a, b) => a.date.compareTo(b.date));
    final last = byDate.lastOrNull;

    Widget stat(String v, String l) => Expanded(
          child: Column(children: [
            Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label)),
            Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
          ]),
        );

    return ColoredBox(
      color: rc.bg,
      child: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * .38,
            child: ll.length < 2
                ? const SizedBox()
                : Stack(children: [
                    FlutterMap(
                      options: MapOptions(
                        initialCameraFit: CameraFit.bounds(bounds: LatLngBounds.fromPoints(ll), padding: EdgeInsets.fromLTRB(40, top + 60, 40, 40)),
                        maxZoom: 19,
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                      ),
                      children: [
                        baseTiles(style),
                        PolylineLayer(polylines: [
                          Polyline(points: ll, strokeWidth: 10, color: Colors.white),
                          Polyline(points: ll, strokeWidth: 6, color: const Color(0xFFFF5722)),
                        ]),
                        MarkerLayer(markers: [
                          Marker(point: ll.first, width: 22, height: 22, child: mapPin(const Color(0xFF34C759), size: 22)),
                          Marker(point: ll.last, width: 22, height: 22, child: const FinishFlag()),
                        ]),
                      ],
                    ),
                    mapCredit(style, bottom: 24),
                  ]),
          ),
          Container(
            decoration: BoxDecoration(color: rc.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
            transform: Matrix4.translationValues(0, -18, 0),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${sg['name']}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label)),
              const SizedBox(height: 2),
              Text(fr ? 'Créé le ${i.dShort('${sg['created']}')}' : 'Created ${i.dShort('${sg['created']}')}', style: TextStyle(color: rc.label2)),
              const SizedBox(height: 14),
              CardBox(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                child: Row(children: [
                  stat('${i.dec(km)} km', 'Distance'),
                  stat(gradeTxt(numOf(sg['grade']), fr), fr ? 'Pente moy.' : 'Avg grade'),
                  stat('${i.n(numOf(sg['up']))} m', 'D+'),
                  stat(sg['gmax'] != null && numOf(sg['gmax']) > 0 ? '${numOf(sg['gmax']).toStringAsFixed(0)} %' : '–', fr ? 'Pente maxi' : 'Max grade'),
                ]),
              ),
              if (trackPts(sg).any((x) => x.ele != null)) ...[
                const SizedBox(height: 10),
                CardBox(
                  padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
                  child: SizedBox(height: 120, child: CustomPaint(size: Size.infinite, painter: GradeProfileP(pts, rc))),
                ),
              ],
              if (kinds.length > 1) ...[
                const SizedBox(height: 14),
                Wrap(children: [for (final x in kinds) ChipBtn(i.tr(Catalog.I.fx[x]?.name ?? x), x == k, () => setState(() => kind = x))]),
              ],
              if (pr == null) ...[
                const SizedBox(height: 14),
                CardBox(
                  child: Text(
                      fr
                          ? "Pas encore de passage. Il apparaîtra dès qu'une séance avec tracé passera par ici (pense à récupérer tes tracés COROS dans Rando › Segments)."
                          : 'No effort yet. One will appear as soon as a session with a route goes through here.',
                      style: TextStyle(color: rc.label2)),
                ),
              ] else ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(colors: [Color(0xFFFFB300), Color(0xFFFF6F00)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  ),
                  child: Row(children: [
                    const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fr ? 'Ton record' : 'Your record', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                        Text(fmtDur(pr.sec), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.1)),
                        Text('${paceOf(pr.sec, (pr.b - pr.a) / 1000, pr.kind)} · ${i.dShort(pr.date)}',
                            style: const TextStyle(color: Colors.white, fontSize: 13)),
                      ]),
                    ),
                    Column(children: [
                      Text('${list.length}', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                      Text(fr ? 'passage${list.length > 1 ? 's' : ''}' : 'effort${list.length > 1 ? 's' : ''}',
                          style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ]),
                  ]),
                ),
                if (last != null && list.length > 1 && last != pr)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                    child: Text(
                        fr
                            ? 'Dernier passage (${i.dShort(last.date)}) : ${fmtDur(last.sec)}, à ${fmtDur(last.sec - pr.sec)} de ton record.'
                            : 'Last effort (${i.dShort(last.date)}): ${fmtDur(last.sec)}, ${fmtDur(last.sec - pr.sec)} off your record.',
                        style: TextStyle(color: rc.label2)),
                  ),
                if (byDate.length >= 3) ...[
                  Header(fr ? 'Progression' : 'Progress'),
                  CardBox(
                    padding: const EdgeInsets.fromLTRB(8, 14, 12, 8),
                    child: SizedBox(height: 130, child: CustomPaint(size: Size.infinite, painter: TrendP(byDate, pr, rc))),
                  ),
                ],
                Header(fr ? 'Mes passages' : 'My efforts'),
                Group([
                  for (var n = 0; n < list.length && n < 50; n++)
                    Cell(
                      lead: SizedBox(
                        width: 30,
                        child: n < 3
                            ? rankIcon(n + 1, size: 24)
                            : Text('${n + 1}', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: rc.label2)),
                      ),
                      titleW: Row(children: [
                        Text(fmtDur(list[n].sec), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
                        const SizedBox(width: 8),
                        Text(paceOf(list[n].sec, (list[n].b - list[n].a) / 1000, list[n].kind), style: TextStyle(fontSize: 13, color: rc.label2)),
                      ]),
                      sub: [
                        i.dShort(list[n].date),
                        if (list[n].kind == 'ruck' && ((list[n].sess['efforts'] as List).firstOrNull as Map?)?['kg'] != null)
                          '${i.dec(numOf(((list[n].sess['efforts'] as List).first as Map)['kg']))} kg',
                        if (n > 0) '+${fmtDur(list[n].sec - pr.sec)}',
                      ].join(' · '),
                      chevron: true,
                      onTap: () => openActivity(context, list[n].sess['id'] as String),
                    ),
                ]),
              ],
              const SizedBox(height: 18),
              Group([
                Cell(
                  lead: Icon(sg['star'] == true ? Icons.star_rounded : Icons.star_border_rounded, color: const Color(0xFFFFB300)),
                  title: sg['star'] == true ? (fr ? 'Retirer des favoris' : 'Unstar') : (fr ? 'Mettre en favori' : 'Star'),
                  onTap: () {
                    sg['star'] = sg['star'] != true;
                    s.save();
                    setState(() {});
                  },
                ),
                Cell(
                  lead: Icon(Icons.edit_outlined, color: rc.accent),
                  title: fr ? 'Renommer' : 'Rename',
                  onTap: () => _rename(context, sg),
                ),
                Cell(
                  lead: Icon(Icons.refresh_rounded, color: rc.accent),
                  title: fr ? 'Rechercher à nouveau mes passages' : 'Search my efforts again',
                  onTap: () async {
                    final n = await Gps.I.matchSegmentAll(sg);
                    if (!context.mounted) return;
                    setState(() {});
                    toast(context, fr ? '$n passage${n > 1 ? 's' : ''}' : '$n effort${n > 1 ? 's' : ''}');
                  },
                ),
                Cell(
                  lead: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF3B30)),
                  title: fr ? 'Supprimer le segment' : 'Delete segment',
                  titleColor: const Color(0xFFFF3B30),
                  onTap: () {
                    final l = s.st['segments'] as List;
                    final at = l.indexWhere((x) => (x as Map)['id'] == sg['id']);
                    if (at < 0) return;
                    final old = l.removeAt(at);
                    s.save();
                    Gps.I.tick.value++;
                    final m = ScaffoldMessenger.of(context);
                    Navigator.pop(context);
                    toastM(m, fr ? 'Segment supprimé' : 'Segment deleted', action: i.t('undo'), onAction: () {
                      l.insert(math.min(at, l.length), old);
                      s.save();
                      Gps.I.tick.value++;
                    });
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

  void _rename(BuildContext context, J sg) {
    final i = context.i;
    final c = TextEditingController(text: '${sg['name']}');
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(i.lang == 'fr' ? 'Renommer' : 'Rename'),
        content: TextField(controller: c, autofocus: true, maxLength: 60),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(i.t('cancel'))),
          TextButton(
              onPressed: () {
                if (c.text.trim().isNotEmpty) {
                  sg['name'] = c.text.trim();
                  App.read(context).save();
                  setState(() {});
                }
                Navigator.pop(d);
              },
              child: Text(i.t('save'))),
        ],
      ),
    );
  }
}

/* ---------------- dessins ---------------- */

/// Profil du segment, coloré selon la pente tous les 50 m.
class GradeProfileP extends CustomPainter {
  final List<Pt> p;
  final RC rc;
  GradeProfileP(this.p, this.rc);
  @override
  void paint(Canvas cv, Size s) {
    final r = resample(p, 25);
    final d = cumDist(r), e = smoothEle(r);
    if (r.length < 2 || e.any((x) => x.isNaN)) return;
    const left = 36.0, bottom = 16.0;
    final w = s.width - left, h = s.height - bottom;
    var mn = e.reduce(math.min), mx = e.reduce(math.max);
    final pad = math.max(5.0, (mx - mn) * .15);
    mn -= pad;
    mx += pad;
    Offset at(int k) => Offset(left + d[k] / d.last * w, (1 - (e[k] - mn) / (mx - mn)) * h);
    for (var k = 0; k < r.length - 1; k += 2) {
      final j = math.min(k + 2, r.length - 1);
      final g = d[j] == d[k] ? 0.0 : (e[j] - e[k]) / (d[j] - d[k]) * 100;
      final path = Path()
        ..moveTo(at(k).dx, h)
        ..lineTo(at(k).dx, at(k).dy);
      for (var x = k + 1; x <= j; x++) {
        path.lineTo(at(x).dx, at(x).dy);
      }
      path
        ..lineTo(at(j).dx, h)
        ..close();
      cv.drawPath(path, Paint()..color = gradeColor(g).withValues(alpha: .85));
    }
    final tp = TextPainter(textDirection: TextDirection.ltr);
    void txt(String t, Offset o) {
      tp.text = TextSpan(text: t, style: TextStyle(fontSize: 10, color: rc.label2, fontFamily: 'SpaceGrotesk'));
      tp.layout();
      tp.paint(cv, o);
    }

    txt('${(mx - pad).round()} m', Offset.zero);
    txt('${(mn + pad).round()} m', Offset(0, h - 12));
    txt('${(d.last / 1000).toStringAsFixed(2)} km', Offset(left + w - 44, h + 3));
  }

  @override
  bool shouldRepaint(GradeProfileP o) => o.p != p;
}

/// Temps de chaque passage dans l'ordre des dates ; le record en or.
class TrendP extends CustomPainter {
  final List<Effort> l;
  final Effort pr;
  final RC rc;
  TrendP(this.l, this.pr, this.rc);
  @override
  void paint(Canvas cv, Size s) {
    if (l.length < 2) return;
    const left = 44.0, bottom = 16.0;
    final w = s.width - left - 8, h = s.height - bottom - 8;
    var mn = l.map((e) => e.sec).reduce(math.min), mx = l.map((e) => e.sec).reduce(math.max);
    final pad = math.max(2.0, (mx - mn) * .15);
    mn -= pad;
    mx += pad;
    // plus rapide = plus haut
    Offset at(int k) => Offset(left + 4 + k / (l.length - 1) * w, 4 + (l[k].sec - mn) / (mx - mn) * h);
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var k = 1; k < l.length; k++) {
      path.lineTo(at(k).dx, at(k).dy);
    }
    cv.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = rc.accent.withValues(alpha: .6));
    for (var k = 0; k < l.length; k++) {
      final isPr = identical(l[k], pr);
      cv.drawCircle(at(k), isPr ? 6 : 4, Paint()..color = isPr ? const Color(0xFFFFB300) : rc.accent);
    }
    final tp = TextPainter(textDirection: TextDirection.ltr);
    void txt(String t, Offset o) {
      tp.text = TextSpan(text: t, style: TextStyle(fontSize: 10, color: rc.label2, fontFamily: 'SpaceGrotesk'));
      tp.layout();
      tp.paint(cv, o);
    }

    txt(fmtDur(mn + pad), const Offset(0, 0));
    txt(fmtDur(mx - pad), Offset(0, h - 6));
  }

  @override
  bool shouldRepaint(TrendP o) => o.l != l;
}

/// Ouvre la fiche d'une séance depuis la liste des passages.
void openSession(BuildContext context, J sess) => sessionSheet(context, sess);
