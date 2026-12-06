/// Enregistrer une sortie avec le GPS du téléphone (sans montre), écran verrouillé compris.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../core/catalog.dart';
import '../core/features.dart' show J;
import '../core/fmt.dart';
import '../core/gps.dart';
import '../core/hike.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import 'activity.dart';
import 'hike_map.dart';
import 'kit.dart';

const recKinds = ['ruck', 'course', 'marche', 'rando', 'trail', 'velo'];

const _kindIcons = {
  'ruck': Icons.backpack_rounded,
  'course': Icons.directions_run_rounded,
  'marche': Icons.directions_walk_rounded,
  'rando': Icons.hiking_rounded,
  'trail': Icons.terrain_rounded,
  'velo': Icons.directions_bike_rounded,
};

J? recOf(Store s) => s.st['rec'] is Map ? (s.st['rec'] as Map).cast<String, dynamic>() : null;

/// Points enregistrés par le service (files/rec.csv), temps en secondes depuis [t0] ms.
List<Pt> parseRec(String csv, int t0) {
  final out = <Pt>[];
  for (final l in csv.split('\n')) {
    final v = l.split(',');
    if (v.length < 4) continue;
    final t = int.tryParse(v[0]), la = double.tryParse(v[1]), lo = double.tryParse(v[2]);
    if (t == null || la == null || lo == null) continue;
    final alt = v.length > 4 ? double.tryParse(v[4]) : null;
    out.add(Pt(la, lo, alt, ((t - t0) / 1000).round()));
  }
  return out;
}

String recTitle(String kind, DateTime at, I18n i) {
  final fr = i.lang == 'fr';
  final n = i.tr(Catalog.I.fx[kind]?.name ?? kind).split(' /').first;
  final h = at.hour;
  if (fr) return '$n ${h < 11 ? 'du matin' : h < 14 ? 'du midi' : h < 18 ? "de l'après-midi" : 'du soir'}';
  return '${h < 11 ? 'Morning' : h < 14 ? 'Lunch' : h < 18 ? 'Afternoon' : 'Evening'} ${n.toLowerCase()}';
}

/* ---------------- bouton d'accueil ---------------- */

class RecordButton extends StatelessWidget {
  const RecordButton({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final rc = context.rc;
    final fr = context.i.lang == 'fr';
    final r = recOf(s);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: r != null ? const Color(0xFFFF3B30) : rc.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => r != null ? openRecord(context) : startRecord(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: r != null ? Colors.white : rc.accent, shape: BoxShape.circle),
                child: Icon(r != null ? Icons.fiber_manual_record_rounded : Icons.play_arrow_rounded,
                    color: r != null ? const Color(0xFFFF3B30) : rc.onAccent, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r != null ? (fr ? 'Sortie en cours' : 'Outing in progress') : (fr ? 'Démarrer une sortie GPS' : 'Start a GPS outing'),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: r != null ? Colors.white : rc.label)),
                  Text(
                      r != null
                          ? (fr ? 'Touchez pour revenir à la sortie' : 'Tap to go back to it')
                          : (fr ? 'Ruck, course, marche… avec le GPS du téléphone' : 'Ruck, run, walk… with your phone GPS'),
                      style: TextStyle(fontSize: 13, color: r != null ? Colors.white.withValues(alpha: .9) : rc.label2)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: r != null ? Colors.white : rc.label3),
            ]),
          ),
        ),
      ),
    );
  }
}

void openRecord(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Scaffold(body: RecordPage())));

/* ---------------- choix de l'activité ---------------- */

void startRecord(BuildContext context) {
  final s = App.read(context);
  final i = context.i;
  final fr = i.lang == 'fr';
  if (!Native.I.available) {
    toast(context, i.t('cxAppOnly'));
    return;
  }
  if (recOf(s) != null) {
    openRecord(context);
    return;
  }
  var kind = '${(s.st['recLast'] as Map?)?['kind'] ?? 'ruck'}';
  var kg = numOf((s.st['recLast'] as Map?)?['kg'] ?? s.coros['kg'] ?? 10).toDouble();
  openSheet(context, (c) {
    return StatefulBuilder(builder: (c, set) {
      final rc = c.rc;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar(fr ? 'Nouvelle sortie' : 'New outing', right: i.t('cancel'), onRight: () => Navigator.pop(c)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
            children: [
              for (final k in recKinds)
                Material(
                  color: kind == k ? rc.accent : rc.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => set(() => kind = k),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(_kindIcons[k], size: 30, color: kind == k ? rc.onAccent : rc.accent),
                      const SizedBox(height: 4),
                      Text(i.tr(Catalog.I.fx[k]?.name ?? k).split(' /').first,
                          style: TextStyle(fontWeight: FontWeight.w600, color: kind == k ? rc.onAccent : rc.label)),
                    ]),
                  ),
                ),
            ],
          ),
          if (kind == 'ruck') ...[
            const SizedBox(height: 14),
            CardBox(
              child: Row(children: [
                Expanded(child: Text(fr ? 'Poids du sac' : 'Pack weight', style: TextStyle(fontSize: 17, color: rc.label))),
                IconButton(onPressed: () => set(() => kg = math.max(0, kg - 1)), icon: Icon(Icons.remove_circle_outline, color: rc.accent)),
                SizedBox(
                    width: 64,
                    child: Text('${i.dec(kg)} kg', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label))),
                IconButton(onPressed: () => set(() => kg = math.min(60, kg + 1)), icon: Icon(Icons.add_circle_outline, color: rc.accent)),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          Text(
              fr
                  ? "Le suivi continue écran verrouillé, téléphone en poche. Une notification « Sortie en cours » reste affichée pendant l'enregistrement."
                  : 'Tracking keeps going with the screen locked. A “Outing in progress” notification stays while recording.',
              style: TextStyle(fontSize: 13, color: rc.label2)),
          const SizedBox(height: 14),
          Btn(fr ? 'Démarrer' : 'Start', () {
            final now = DateTime.now();
            s.st['recLast'] = <String, dynamic>{'kind': kind, 'kg': kg};
            s.st['rec'] = <String, dynamic>{
              'kind': kind,
              if (kind == 'ruck') 'kg': kg,
              'start': now.millisecondsSinceEpoch,
              'title': recTitle(kind, now, i),
              'pz': 0,
            };
            s.save();
            Native.I.call('locStart', ['${s.st['rec']['title']}', true, s.f('voice'), s.lang, kind]);
            Navigator.pop(c);
            openRecord(context);
          }),
        ]),
      );
    });
  });
}

/* ---------------- écran d'enregistrement ---------------- */

class RecordPage extends StatefulWidget {
  const RecordPage({super.key});
  @override
  State<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends State<RecordPage> {
  final map = MapController();
  StreamSubscription? sub;
  Timer? tick;
  List<Pt> pts = [];
  LatLng? pos;
  double acc = 0, heading = double.nan;
  bool follow = true, mapReady = false, denied = false, gpsOff = false, saving = false;

  @override
  void initState() {
    super.initState();
    sub = Native.I.events.listen(_event);
    tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    final r = recOf(App.read(context));
    if (r != null) {
      // relance le suivi s'il s'est arrêté (app fermée par le système) sans effacer la sortie
      Native.I.call('locStart', ['${r['title']}', false, App.read(context).f('voice'), App.read(context).lang, '${r['kind']}']);
      _reload();
    }
  }

  @override
  void dispose() {
    sub?.cancel();
    tick?.cancel();
    Native.I.call('compassStop');
    super.dispose();
  }

  J? get rec => recOf(App.read(context));

  Future<void> _reload() async {
    final r = rec;
    if (r == null) return;
    final csv = await Native.I.str('trkRead');
    if (!mounted) return;
    setState(() => pts = parseRec(csv, numOf(r['start']).toInt()));
  }

  void _event((String, dynamic) e) {
    if (!mounted) return;
    switch (e.$1) {
      case 'resume':
        _reload();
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
        final p = LatLng(double.parse(v[0]), double.parse(v[1]));
        acc = double.parse(v[2]);
        gpsOff = false;
        final first = pos == null;
        pos = p;
        final r = rec;
        // même filtre que le service : précis, au moins 3 m du point précédent, pas en pause
        if (r != null && r['pAt'] == null && acc <= 25) {
          final q = Pt(p.latitude, p.longitude, v.length > 5 ? double.tryParse(v[5]) : null,
              (((v.length > 6 ? int.tryParse(v[6]) : null) ?? DateTime.now().millisecondsSinceEpoch) - numOf(r['start']).toInt()) ~/ 1000);
          if (pts.isEmpty || distM(pts.last, q) >= 3) pts.add(q);
        }
        if (follow && mapReady) map.move(p, first ? 16.5 : map.camera.zoom);
        setState(() {});
    }
  }

  int _elapsed(J r) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final pz = numOf(r['pz']).toInt() + (r['pAt'] != null ? now - numOf(r['pAt']).toInt() : 0);
    return math.max(0, (now - numOf(r['start']).toInt() - pz) ~/ 1000);
  }

  void _pause() {
    final s = App.read(context);
    final r = recOf(s)!;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (r['pAt'] == null) {
      r['pAt'] = now;
      Native.I.call('trkPause', [true]);
    } else {
      r['pz'] = numOf(r['pz']) + now - numOf(r['pAt']);
      r.remove('pAt');
      Native.I.call('trkPause', [false]);
    }
    s.st['rec'] = r;
    s.save();
    setState(() {});
  }

  Future<void> _finish() async {
    final s = App.read(context);
    final i = context.i;
    final fr = i.lang == 'fr';
    final r = rec;
    if (r == null) return;
    final km = pts.length > 1 ? cumDist(pts).last / 1000 : 0.0;
    final ok = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(fr ? 'Terminer la sortie ?' : 'Finish the outing?'),
        content: Text(fr ? '${i.dec((km * 100).round() / 100)} km en ${fmtDur(_elapsed(r))}.' : '${i.dec((km * 100).round() / 100)} km in ${fmtDur(_elapsed(r))}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, 'drop'), child: Text(fr ? 'Supprimer' : 'Discard', style: const TextStyle(color: Color(0xFFFF3B30)))),
          TextButton(onPressed: () => Navigator.pop(d), child: Text(fr ? 'Continuer' : 'Keep going')),
          if (km >= .05) FilledButton(onPressed: () => Navigator.pop(d, 'save'), child: Text(fr ? 'Enregistrer' : 'Save')),
        ],
      ),
    );
    if (ok == null || !mounted) return;
    if (ok == 'drop') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(fr ? 'Supprimer cette sortie ?' : 'Discard this outing?'),
          content: Text(fr ? 'Le tracé enregistré sera perdu.' : 'The recorded route will be lost.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(i.t('cancel'))),
            TextButton(onPressed: () => Navigator.pop(d, true), child: Text(fr ? 'Supprimer' : 'Discard')),
          ],
        ),
      );
      if (sure != true || !mounted) return;
      Native.I.call('trkStop');
      s.st.remove('rec');
      s.save();
      Navigator.pop(context);
      return;
    }
    setState(() => saving = true);
    Native.I.call('trkStop');
    await _reload();
    final kind = '${r['kind']}';
    final dur = _elapsed(r);
    final sid = uid();
    final p = [...pts];
    final km2 = p.length > 1 ? cumDist(p).last / 1000 : 0.0;
    final eff = <String, dynamic>{'t': kind, 'km': (km2 * 100).round() / 100, 'min': math.max(1, (dur / 60).round())};
    if (kind == 'ruck') eff['kg'] = r['kg'] ?? 10;
    final start = DateTime.fromMillisecondsSinceEpoch(numOf(r['start']).toInt());
    final sess = <String, dynamic>{
      'id': sid,
      'date': isoDate(start),
      'title': '${r['title']}',
      'efforts': [eff],
      'rpe': null,
      'notes': '',
      'ext': 'gps:phone',
    };
    s.upsert('sessions', sess);
    s.st.remove('rec');
    s.save();
    if (p.length >= 2) await Gps.I.put(sid, p, src: 'phone', dem: true);
    if (!mounted) return;
    final prs = Gps.I.effortsOf(sid).where((e) {
      final rk = Gps.I.rankOf(e);
      return rk.$1 == 1 && rk.$2 > 1;
    }).toList();
    final m = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    nav.pop();
    if (p.length >= 2) nav.push(MaterialPageRoute(builder: (_) => Scaffold(body: ActivityPage(sid))));
    toastM(
        m,
        prs.isNotEmpty
            ? (fr ? '🏆 Record sur « ${prs.first.seg['name']} » !' : '🏆 Record on “${prs.first.seg['name']}”!')
            : (fr ? 'Sortie enregistrée' : 'Outing saved'));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final r = recOf(s);
    if (r == null) {
      return ColoredBox(
        color: rc.bg,
        child: Center(
          child: saving ? CircularProgressIndicator(color: rc.accent) : Text(fr ? 'Aucune sortie en cours' : 'No outing in progress', style: TextStyle(color: rc.label2)),
        ),
      );
    }
    final kind = '${r['kind']}';
    final ride = kind == 'velo';
    final paused = r['pAt'] != null;
    final top = MediaQuery.of(context).padding.top;
    final ll = [for (final x in pts) LatLng(x.lat, x.lon)];
    final d = pts.length > 1 ? cumDist(pts) : <double>[0];
    final km = d.last / 1000;
    final el = _elapsed(r);
    // allure actuelle : 30 dernières secondes
    var cur = 0.0;
    if (pts.length > 2 && !paused) {
      var k = pts.length - 1;
      while (k > 0 && (pts.last.t ?? 0) - (pts[k].t ?? 0) < 30) {
        k--;
      }
      final dt = (pts.last.t ?? 0) - (pts[k].t ?? 0);
      if (dt > 5 && DateTime.now().millisecondsSinceEpoch - numOf(r['start']).toInt() - (pts.last.t ?? 0) * 1000 < 20000) {
        cur = (d.last - d[k]) / dt; // m/s
      }
    }
    final avg = el > 0 && km > 0 ? el / km : 0.0; // s/km
    final e = pts.length > 2 ? smoothEle(pts) : <double>[];
    final up = e.length > 2 && !e.any((x) => x.isNaN) ? climb(e).$1 : 0.0;
    final style = mapStyleOf(s, pos ?? (ll.isEmpty ? null : ll.first));

    Widget big(String v, String l, {double size = 30}) => Expanded(
          child: Column(children: [
            Text(v, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: rc.label, fontFeatures: const [FontFeature.tabularFigures()])),
            Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
          ]),
        );

    String? banner;
    if (denied) {
      banner = fr ? 'Autorise la localisation (Réglages Android › Applis › Ruck 365).' : 'Allow location access.';
    } else if (gpsOff) {
      banner = fr ? 'Active la localisation du téléphone.' : 'Turn on location.';
    } else if (pos == null) {
      banner = fr ? 'Recherche du signal GPS…' : 'Looking for GPS…';
    } else if (paused) {
      banner = fr ? 'En pause' : 'Paused';
    }

    return Stack(children: [
      Column(children: [
        Expanded(
          child: Stack(children: [
            FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCenter: pos ?? (ll.isNotEmpty ? ll.last : const LatLng(46.6, 2.4)),
                initialZoom: pos != null || ll.isNotEmpty ? 16 : 5,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                onMapReady: () => mapReady = true,
                onPositionChanged: (cam, gesture) {
                  if (gesture && follow) setState(() => follow = false);
                },
              ),
              children: [
                baseTiles(style),
                PolylineLayer(polylines: [
                  if (ll.length > 1) Polyline(points: ll, strokeWidth: 8, color: Colors.white.withValues(alpha: .9)),
                  if (ll.length > 1) Polyline(points: ll, strokeWidth: 5, color: const Color(0xFFFF5722)),
                ]),
                MarkerLayer(markers: [
                  if (ll.isNotEmpty) Marker(point: ll.first, width: 18, height: 18, child: mapPin(const Color(0xFF34C759), size: 18)),
                  if (pos != null)
                    Marker(
                      point: pos!,
                      width: 26,
                      height: 26,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E88E5),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                          boxShadow: const [BoxShadow(blurRadius: 6, color: Color(0x55000000))],
                        ),
                      ),
                    ),
                ]),
              ],
            ),
            mapCredit(style),
            Positioned(top: top + 8, left: 12, child: roundBtn(context, Icons.keyboard_arrow_down_rounded, () => Navigator.maybePop(context), tip: fr ? 'Réduire' : 'Minimise')),
            Positioned(
              top: top + 8,
              right: 12,
              child: Column(children: [
                roundBtn(context, Icons.layers_outlined, () => pickMapStyle(context, () => setState(() {})), tip: fr ? 'Fond de carte' : 'Map style'),
                const SizedBox(height: 10),
                roundBtn(context, follow ? Icons.my_location_rounded : Icons.location_searching_rounded, () {
                  setState(() => follow = true);
                  if (pos != null && mapReady) map.move(pos!, math.max(map.camera.zoom, 15.5));
                }, color: follow ? rc.accent : null),
              ]),
            ),
            if (banner != null)
              Positioned(
                top: top + 14,
                left: 70,
                right: 70,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: paused ? const Color(0xFFFF9500) : rc.accent, borderRadius: BorderRadius.circular(14)),
                  child: Text(banner, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ),
          ]),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(12, 16, 12, 16 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(color: rc.bg, boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x33000000))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Icon(_kindIcons[kind], color: rc.accent, size: 18),
              const SizedBox(width: 6),
              Expanded(
                  child: Text('${r['title']}${kind == 'ruck' ? ' · ${i.dec(numOf(r['kg']))} kg' : ''}',
                      style: TextStyle(fontWeight: FontWeight.w600, color: rc.label2))),
              if (pos != null) Text('GPS ± ${acc.round()} m', style: TextStyle(fontSize: 12, color: acc > 25 ? const Color(0xFFFF9500) : rc.label3)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              big(fmtDur(el), fr ? 'Durée' : 'Time', size: 38),
              big(i.dec((km * 100).round() / 100), 'km', size: 38),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              big(ride ? (cur > 0 ? (cur * 3.6).toStringAsFixed(1) : '–') : (cur > .3 ? fmtPace(1000 / cur) : '–'),
                  ride ? 'km/h' : (fr ? 'Allure /km' : 'Pace /km'), size: 24),
              big(ride ? (avg > 0 ? (3600 / avg).toStringAsFixed(1) : '–') : (avg > 0 ? fmtPace(avg) : '–'),
                  ride ? (fr ? 'km/h moy.' : 'avg km/h') : (fr ? 'Allure moy.' : 'Avg pace'), size: 24),
              big('${up.round()} m', 'D+', size: 24),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56), backgroundColor: paused ? const Color(0xFF34C759) : const Color(0xFFFF9500)),
                  onPressed: saving ? null : _pause,
                  icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                  label: Text(paused ? (fr ? 'Reprendre' : 'Resume') : 'Pause', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56), backgroundColor: const Color(0xFFFF3B30)),
                  onPressed: saving ? null : _finish,
                  icon: saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.stop_rounded),
                  label: Text(fr ? 'Terminer' : 'Finish', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    ]);
  }
}
