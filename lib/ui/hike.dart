/// Onglet Rando : mes traces (GPX ou COROS) et fiche de trace avec carte, profil, km par km et météo.
library;

import 'insights_ui.dart';
import 'record.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../core/catalog.dart';
import '../core/coros.dart';
import '../core/features.dart' show J;
import '../core/fmt.dart';
import '../core/hike.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import '../core/offline.dart';
import '../core/store.dart';
import 'art.dart';
import 'hike_map.dart';
import 'kit.dart';
import 'segments.dart';
import 'sheets.dart';

/// Télécharge la carte hors ligne d'une trace en France (Plan IGN), en arrière-plan.
void autoOffline(J tr) {
  final p = trackPts(tr);
  if (p.isEmpty || tr['offline'] != null || !inFrance(LatLng(p.first.lat, p.first.lon))) return;
  unawaited(Offline.I.download(tr));
}

/// Bascule vers un onglet (fourni par l'écran principal).
void Function(String)? shellGo;

J hikeCfg(Store s) => (s.st['hike'] ??= <String, dynamic>{'kmh': 4.5, 'sort': 'date'}) as J;
double hikeKmh(Store s) => numOf(hikeCfg(s)['kmh']).clamp(2, 8).toDouble();
List<J> tracksOf(Store s) => [for (final t in (s.st['tracks'] ??= <dynamic>[]) as List) (t as Map).cast<String, dynamic>()];

/// Ajoute une trace lue dans un fichier GPX ; complète l'altitude si elle manque.
Future<J?> addGpx(Store s, String xml, I18n i, {void Function(String)? onMsg}) async {
  final g = parseGpx(xml);
  if (g == null) {
    onMsg?.call(i.fe("Ce fichier n'a pas de trace GPX lisible.", 'This file has no readable GPX track.'));
    return null;
  }
  final tr = makeTrack(g.name.isEmpty ? i.fe('Trace importée', 'Imported track') : g.name, g.pts);
  (s.st['tracks'] as List).add(tr);
  s.save();
  onMsg?.call(i.fe('Trace ajoutée : ${tr['name']}', 'Track added: ${tr['name']}'));
  autoOffline(tr);
  if (tr['ele'] == null) {
    try {
      if (await fillElevation(tr)) s.save();
    } catch (_) {}
  }
  return tr;
}

/// Trace d'une séance COROS : déjà récupérée, sinon demandée au serveur COROS.
Future<J?> coursesTrack(Store s, J sess, I18n i, {void Function(String)? onMsg}) async {
  for (final t in tracksOf(s)) {
    if (t['sid'] == sess['id']) return t;
  }
  if (!Coros.I.has || s.coros['on'] != true) {
    onMsg?.call(i.t('cxAppOnly'));
    return null;
  }
  onMsg?.call(i.fe('Récupération de la trace COROS…', 'Fetching the COROS track…'));
  final p = await Coros.I.trackOf(sess);
  if (p.length < 10) {
    onMsg?.call(i.fe("COROS n'a pas renvoyé de points GPS pour cette activité (détail dans le journal technique COROS).",
        'COROS returned no GPS points for this activity (details in the COROS technical log).'));
    return null;
  }
  final nm = '${sess['title'] ?? ''}'.replaceAll(' · COROS', '');
  final tr = makeTrack('$nm · ${i.dShort(sess['date'] as String)}', p, src: 'coros', date: sess['date'] as String?, sid: sess['id'] as String?);
  (s.st['tracks'] as List).add(tr);
  s.save();
  autoOffline(tr);
  return tr;
}

class HikeView extends StatefulWidget {
  const HikeView({super.key});
  @override
  State<HikeView> createState() => _HikeViewState();
}

class _HikeViewState extends State<HikeView> {
  bool search = false;
  String pane = 'tracks';
  String q = '';
  StreamSubscription? sub;

  @override
  void initState() {
    super.initState();
    // fichier choisi dans le sélecteur Android, ou GPX ouvert depuis une autre app
    sub = Native.I.events.listen((e) async {
      if (e.$1 != 'gpxFile' || !mounted) return;
      final s = App.read(context);
      final tr = await addGpx(s, '${e.$2}', I18n(s.lang), onMsg: (m) => mounted ? toast(context, m) : null);
      if (tr != null && mounted) openTrack(context, tr['id'] as String);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!Native.I.available) return;
      final x = await native.invokeMethod<String>('initialGpx').catchError((_) => null);
      if (x != null && x.isNotEmpty && mounted) {
        final s = App.read(context);
        final tr = await addGpx(s, x, I18n(s.lang), onMsg: (m) => mounted ? toast(context, m) : null);
        if (tr != null && mounted) {
          shellGo?.call('hike');
          openTrack(context, tr['id'] as String);
        }
      }
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  void _add() {
    final i = context.i;
    final s = context.store;
    openSheet(context, (c) {
      final rc = c.rc;
      final cx = s.sessions
          .where((x) =>
              '${x['ext'] ?? ''}'.startsWith('coros:') &&
              x['routine'] == null &&
              const ['rando', 'marche', 'ruck', 'trail', 'course'].contains(((x['efforts'] as List).firstOrNull as Map?)?['t']) &&
              !tracksOf(s).any((t) => t['sid'] == x['id']))
          .toList()
        ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar(i.fe('Ajouter une trace', 'Add a track'), right: i.t('done'), onRight: () => Navigator.pop(c)),
          const SizedBox(height: 8),
          if (s.f('gps')) Group([
            Cell(
              lead: Icon(Icons.fiber_manual_record_rounded, color: const Color(0xFFFF3B30)),
              title: i.fe('Enregistrer une sortie GPS', 'Record a GPS outing'),
              sub: i.fe('Avec le GPS du téléphone, écran verrouillé compris', 'With your phone GPS, even screen locked'),
              chevron: true,
              onTap: () {
                Navigator.pop(c);
                startRecord(context);
              },
            ),
          ]),
          const SizedBox(height: 12),
          Group([
            Cell(
              lead: Icon(Icons.file_open_outlined, color: rc.accent),
              title: i.fe('Importer un fichier GPX', 'Import a GPX file'),
              sub: i.fe('Visorando, IGN Rando, AllTrails, Komoot…', 'Visorando, AllTrails, Komoot…'),
              chevron: true,
              onTap: () {
                Navigator.pop(c);
                if (!Native.I.available) {
                  toast(context, i.t('cxAppOnly'));
                  return;
                }
                Native.I.call('pickGpx');
              },
            ),
          ]),
          Header(i.fe('Mes activités COROS', 'My COROS activities')),
          if (s.coros['on'] != true)
            Text(i.fe('Connecte ta montre dans Réglages › COROS pour reprendre le tracé de tes randos et rucks.',
                    'Connect your watch in Settings › COROS to reuse the route of your hikes and rucks.'),
                style: TextStyle(color: rc.label2))
          else if (cx.isEmpty)
            Text(i.fe('Toutes tes sorties COROS ont déjà leur trace, ou aucune rando, marche, course ou ruck importée.',
                    'All your COROS outings already have their track, or none imported yet.'),
                style: TextStyle(color: rc.label2))
          else
            Group([
              for (final x in cx.take(30))
                Cell(
                  title: '${x['title']}'.replaceAll(' · COROS', ''),
                  sub: '${i.dShort(x['date'] as String)} · ${i.dec(numOf(((x['efforts'] as List).first as Map)['km']))} km',
                  trail: Icon(Icons.download_rounded, color: rc.accent),
                  onTap: () async {
                    final m = ScaffoldMessenger.of(context);
                    Navigator.pop(c);
                    final tr = await coursesTrack(s, x, i, onMsg: (t) => toastM(m, t));
                    if (tr != null && mounted) openTrack(context, tr['id'] as String);
                  },
                ),
            ]),
        ]),
      );
    });
  }

  void _settings() {
    final i = context.i;
    openSheet(context, (c) {
      return StatefulBuilder(builder: (c, set) {
        final s = c.store;
        final rc = c.rc;
        final v = hikeKmh(s);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SheetBar(i.fe('Réglages rando', 'Hiking settings'), right: i.t('done'), onRight: () => Navigator.pop(c)),
            const SizedBox(height: 8),
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(i.fe('Vitesse moyenne sur le plat', 'Average speed on the flat'), style: TextStyle(fontSize: 17, color: rc.label))),
                  Text('${i.dec(v)} km/h', style: TextStyle(fontWeight: FontWeight.w700, color: rc.accent)),
                ]),
                Slider(
                  value: v,
                  min: 2,
                  max: 8,
                  divisions: 12,
                  activeColor: rc.accent,
                  onChanged: (x) {
                    hikeCfg(s)['kmh'] = x;
                    s.save();
                    set(() {});
                  },
                ),
                Text(
                    i.fe('Durée estimée = distance ÷ vitesse, + 1 h par 600 m de montée et 1 h par 1 200 m de descente. Avec un sac lourd, baisse la vitesse.',
                        'Estimated time = distance ÷ speed, + 1 h per 600 m of climb and 1 h per 1,200 m of descent. With a heavy pack, lower the speed.'),
                    style: TextStyle(fontSize: 13, color: rc.label2)),
              ]),
            ),
          ]),
        );
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final sort = '${hikeCfg(s)['sort'] ?? 'date'}';
    final all = tracksOf(s);
    final lq = q.trim().toLowerCase();
    final list = all.where((t) => lq.isEmpty || '${t['name']}'.toLowerCase().contains(lq)).toList()
      ..sort((a, b) {
        if (a['fav'] == true && b['fav'] != true) return -1;
        if (b['fav'] == true && a['fav'] != true) return 1;
        return switch (sort) {
          'km' => numOf(b['km']).compareTo(numOf(a['km'])),
          'up' => numOf(b['up']).compareTo(numOf(a['up'])),
          'name' => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()),
          _ => '${b['date'] ?? b['added']}'.compareTo('${a['date'] ?? a['added']}'),
        };
      });
    final km = all.fold<double>(0, (a, t) => a + numOf(t['km'])), up = all.fold<double>(0, (a, t) => a + numOf(t['up']));
    if (pane == 'segs' && !s.f('segs') || pane == 'heat' && !s.f('heat')) pane = 'tracks';
    final segs = pane != 'tracks';
    return RPage(
      title: i.fe('Rando', 'Hiking'),
      actions: [
        if (pane != 'heat') IconBtn(Icons.search_rounded, i.fe('Rechercher', 'Search'), () => setState(() => search = !search)),
        if (!segs) PopupMenuButton<String>(
          tooltip: i.fe('Trier', 'Sort'),
          icon: Icon(Icons.swap_vert_rounded, size: 27, color: rc.accent),
          onSelected: (v) {
            hikeCfg(s)['sort'] = v;
            s.save();
          },
          itemBuilder: (_) => [
            for (final (k, l) in [
              ('date', i.fe('Plus récentes', 'Newest')),
              ('km', i.fe('Plus longues', 'Longest')),
              ('up', i.fe('Plus de dénivelé', 'Most climb')),
              ('name', i.fe('Nom', 'Name')),
            ])
              CheckedPopupMenuItem(value: k, checked: sort == k, child: Text(l)),
          ],
        ),
        if (!segs) IconBtn(Icons.tune_rounded, i.fe('Réglages', 'Settings'), _settings),
        if (!segs) IconBtn(Icons.add_rounded, i.fe('Ajouter', 'Add'), _add),
      ],
      children: [
        if (s.f('segs') || s.f('heat'))
          Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Seg<String>([
            ('tracks', i.fe('Traces', 'Tracks')),
            if (s.f('segs')) ('segs', 'Segments'),
            if (s.f('heat')) ('heat', i.fe('Ma carte', 'My map')),
          ], pane, (v) => setState(() => pane = v)),
        ),
        if (search && pane != 'heat')
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(12)),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => q = v),
              style: TextStyle(fontSize: 16, color: rc.label),
              decoration: InputDecoration(
                  icon: Icon(Icons.search, color: rc.label3),
                  hintText: segs ? i.fe('Nom du segment', 'Segment name') : i.fe('Nom de la trace', 'Track name'),
                  border: InputBorder.none,
                  hintStyle: TextStyle(color: rc.label3)),
            ),
          ),
        if (pane == 'segs') ...segmentsPane(context, q),
        if (pane == 'heat') const HeatPane(),
        if (!segs && all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text(
                '${i.fe('${all.length} trace${all.length > 1 ? 's' : ''}', '${all.length} track${all.length > 1 ? 's' : ''}')} · ${i.dec(km)} km · ${i.n(up)} m D+',
                style: TextStyle(color: rc.label2)),
          ),
        if (!segs && all.isEmpty)
          CardBox(
            child: Column(children: [
              EmptyIl('walker', i.fe('Ta première trace', 'Your first track'),
                  i.fe('Importe un GPX (Visorando, IGN, AllTrails…) ou reprends le tracé de tes randos COROS : carte, dénivelé, profil, km par km, durée estimée et météo.',
                      'Import a GPX or reuse your COROS hikes: map, climb, profile, km by km, estimated time and weather.')),
              Btn(i.fe('Ajouter une trace', 'Add a track'), _add),
            ]),
          ),
        if (!segs)
          for (final t in list) TrackCard(t),
      ],
    );
  }
}

void openTrack(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => Scaffold(body: TrackPage(id))));

/* ---------------- carte de la liste ---------------- */

class TrackCard extends StatelessWidget {
  final J t;
  const TrackCard(this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final pts = trackPts(t);
    final prof = profile(t, 60);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: rc.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openTrack(context, t['id'] as String),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 62,
                  height: 62,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: rc.fill, borderRadius: BorderRadius.circular(12)),
                  child: CustomPaint(painter: ShapeP(pts, rc.accent)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: rc.label)),
                    const SizedBox(height: 2),
                    Text(
                        '${t['loop'] == true ? i.fe('Boucle', 'Loop') : i.fe('Aller simple', 'One way')}${t['src'] == 'coros' ? ' · COROS' : ''}${t['date'] != null ? ' · ${i.dShort('${t['date']}')}' : ''}',
                        style: TextStyle(fontSize: 13, color: rc.label2)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 12, children: [
                      _stat(Icons.straighten_rounded, '${i.dec(numOf(t['km']))} km', rc),
                      if (t['up'] != null) _stat(Icons.trending_up_rounded, '${i.n(numOf(t['up']))} m', rc),
                      if (t['down'] != null) _stat(Icons.trending_down_rounded, '${i.n(numOf(t['down']))} m', rc),
                    ]),
                  ]),
                ),
                Column(children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      t['fav'] = t['fav'] != true;
                      s.save();
                    },
                    icon: Icon(t['fav'] == true ? Icons.star_rounded : Icons.star_border_rounded, color: t['fav'] == true ? const Color(0xFFFFB300) : rc.label3),
                  ),
                  trackMenu(context, t),
                ]),
              ]),
              if (prof.length > 2) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SizedBox(height: 38, child: CustomPaint(size: Size.infinite, painter: ProfileP(prof, rc.accent, rc.label3, small: true))),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

Widget _stat(IconData ic, String v, RC rc) => Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(ic, size: 15, color: rc.label2),
      const SizedBox(width: 3),
      Text(v, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: rc.label)),
    ]);

Widget trackMenu(BuildContext context, J t) {
  final s = context.store;
  final i = context.i;
  return PopupMenuButton<String>(
    icon: Icon(Icons.more_vert_rounded, color: context.rc.label3),
    onSelected: (v) {
      if (v == 'rename') {
        final c = TextEditingController(text: '${t['name']}');
        showDialog(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(i.fe('Renommer', 'Rename')),
            content: TextField(controller: c, autofocus: true, maxLength: 80),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: Text(i.t('cancel'))),
              TextButton(
                  onPressed: () {
                    if (c.text.trim().isNotEmpty) {
                      t['name'] = c.text.trim();
                      s.save();
                    }
                    Navigator.pop(d);
                  },
                  child: Text(i.t('save'))),
            ],
          ),
        );
      }
      if (v == 'share') Native.I.call('share', [toGpx('${t['name']}', trackPts(t))]);
      if (v == 'delete') {
        final l = s.st['tracks'] as List;
        final k = l.indexWhere((x) => (x as Map)['id'] == t['id']);
        if (k < 0) return;
        final old = l.removeAt(k);
        s.save();
        toast(context, i.fe('Trace supprimée', 'Track deleted'), action: i.t('undo'), onAction: () {
          l.insert(math.min(k, l.length), old);
          s.save();
        });
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: 'rename', child: Text(i.fe('Renommer', 'Rename'))),
      PopupMenuItem(value: 'share', child: Text(i.fe('Partager le GPX', 'Share GPX'))),
      PopupMenuItem(value: 'delete', child: Text(i.fe('Supprimer', 'Delete'))),
    ],
  );
}

/* ---------------- fiche de la trace ---------------- */

class TrackPage extends StatefulWidget {
  final String id;
  const TrackPage(this.id, {super.key});
  @override
  State<TrackPage> createState() => _TrackPageState();
}

class _TrackPageState extends State<TrackPage> {
  List<Wx?>? wx;
  bool wxErr = false;
  double? touchKm;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (wx == null && !wxErr) _wx();
  }

  Future<void> _wx() async {
    final s = App.read(context);
    final t = tracksOf(s).where((x) => x['id'] == widget.id).firstOrNull;
    if (t == null) return;
    try {
      final w = await weather(t, hikeKmh(s), DateTime.now());
      if (mounted) setState(() => wx = w);
    } catch (_) {
      if (mounted) setState(() => wxErr = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final t = tracksOf(s).where((x) => x['id'] == widget.id).firstOrNull;
    if (t == null) return RPage(title: '', back: i.fe('Rando', 'Hiking'), children: const []);
    final pts = trackPts(t);
    final ll = [for (final p in pts) LatLng(p.lat, p.lon)];
    final prof = profile(t);
    final sp = splits(t);
    final eta = etaH(t, hikeKmh(s));
    final dur = (t['dur'] as num?)?.toInt();
    final maxUp = sp.isEmpty ? 1.0 : math.max(1.0, sp.map((x) => x.up).reduce(math.max));
    final fr = i.lang == 'fr';
    final mapH = MediaQuery.of(context).size.height * .42;
    final style = mapStyleOf(s, ll.isEmpty ? null : ll.first);

    LatLng? cursor;
    if (touchKm != null && pts.length > 1) {
      final d = cumDist(pts);
      var k = 0;
      while (k < d.length - 1 && d[k] < touchKm! * 1000) {
        k++;
      }
      cursor = ll[k];
    }

    Widget statCol(IconData ic, String v, String l) => Expanded(
          child: Column(children: [
            Icon(ic, size: 18, color: rc.accent),
            const SizedBox(height: 4),
            Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label)),
            Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
          ]),
        );

    return ColoredBox(
      color: rc.bg,
      child: Stack(children: [
        ListView(padding: EdgeInsets.zero, children: [
          SizedBox(
            height: mapH,
            child: ll.length < 2
                ? const SizedBox()
                : Stack(children: [
                    FlutterMap(
                      options: MapOptions(
                        initialCameraFit: CameraFit.bounds(
                            bounds: LatLngBounds.fromPoints(ll), padding: EdgeInsets.fromLTRB(30, MediaQuery.of(context).padding.top + 60, 30, 30)),
                        maxZoom: 19,
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                      ),
                      children: [
                        baseTiles(style),
                        PolylineLayer(polylines: [
                          Polyline(points: ll, strokeWidth: 7, color: Colors.white.withValues(alpha: .85)),
                          Polyline(points: ll, strokeWidth: 4, color: rc.accent),
                        ]),
                        MarkerLayer(markers: [
                          Marker(point: ll.first, width: 20, height: 20, child: _dot(const Color(0xFF34C759))),
                          if (t['loop'] != true) Marker(point: ll.last, width: 20, height: 20, child: _dot(const Color(0xFFFF3B30))),
                          if (cursor != null) Marker(point: cursor, width: 18, height: 18, child: _dot(rc.label)),
                        ]),
                      ],
                    ),
                    mapCredit(style, bottom: 24),
                    Positioned(
                      right: 12,
                      bottom: 44,
                      child: roundBtn(context, Icons.layers_outlined, () => pickMapStyle(context, () => setState(() {})),
                          tip: fr ? 'Fond de carte' : 'Map style'),
                    ),
                  ]),
          ),
          Container(
            decoration: BoxDecoration(color: rc.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
            transform: Matrix4.translationValues(0, -18, 0),
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${t['name']}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label)),
              const SizedBox(height: 2),
              Text(
                  '${t['loop'] == true ? i.fe('Boucle', 'Loop') : i.fe('Aller simple', 'One way')}${t['emin'] != null ? ' · ${i.n(numOf(t['emin']))}–${i.n(numOf(t['emax']))} m' : ''}',
                  style: TextStyle(color: rc.label2)),
              const SizedBox(height: 14),
              CardBox(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                child: Row(children: [
                  statCol(Icons.straighten_rounded, '${i.dec(numOf(t['km']))} km', fr ? 'Distance' : 'Distance'),
                  statCol(Icons.trending_up_rounded, '${i.n(numOf(t['up']))} m', 'D+'),
                  statCol(Icons.trending_down_rounded, '${i.n(numOf(t['down']))} m', 'D−'),
                  statCol(Icons.schedule_rounded, dur != null ? fmtH(dur / 3600) : fmtH(eta), dur != null ? (fr ? 'Durée' : 'Time') : (fr ? 'Durée estimée' : 'Est. time')),
                ]),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52), backgroundColor: rc.accent),
                onPressed: () {
                  if (!Native.I.available) {
                    toast(context, i.t('cxAppOnly'));
                    return;
                  }
                  autoOffline(t);
                  openNav(context, t['id'] as String);
                },
                icon: const Icon(Icons.navigation_rounded),
                label: Text(fr ? 'Lancer la navigation' : 'Start navigation', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: rc.accent),
                    onPressed: () => asSessionPick(context, t, numOf(t['km']).toDouble(), ((dur ?? (eta * 3600)) / 60).round()),
                    icon: const Icon(Icons.add_task_rounded),
                    label: Text(fr ? 'En séance' : 'Log it'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: rc.accent),
                    onPressed: () => Native.I.call('share', [toGpx('${t['name']}', pts)]),
                    icon: const Icon(Icons.ios_share_rounded),
                    label: Text(fr ? 'Partager GPX' : 'Share GPX'),
                  ),
                ),
              ]),
              Header(fr ? 'Carte hors ligne' : 'Offline map'),
              OfflineCard(t),
              Header(fr ? "Météo si tu pars maintenant" : 'Weather if you leave now'),
              CardBox(
                child: wx == null
                    ? Text(wxErr ? (fr ? 'Météo indisponible (pas de réseau ?)' : 'Weather unavailable (offline?)') : (fr ? 'Chargement…' : 'Loading…'),
                        style: TextStyle(color: rc.label2))
                    : Row(children: [
                        for (var k = 0; k < 3; k++)
                          Expanded(
                            child: Column(children: [
                              Text([fr ? 'Départ' : 'Start', fr ? 'Mi-parcours' : 'Midway', fr ? 'Arrivée' : 'Finish'][k],
                                  style: TextStyle(fontSize: 12, color: rc.label2)),
                              const SizedBox(height: 4),
                              Text(k < wx!.length && wx![k] != null ? wxIcon(wx![k]!.code) : '–', style: const TextStyle(fontSize: 26)),
                              Text(k < wx!.length && wx![k] != null ? '${wx![k]!.temp.round()}°' : '',
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
                              Text(k < wx!.length && wx![k] != null ? '💧 ${wx![k]!.rain} %' : '', style: TextStyle(fontSize: 12, color: rc.label2)),
                            ]),
                          ),
                      ]),
              ),
              if (prof.length > 2) ...[
                Header(fr ? 'Profil' : 'Elevation profile'),
                CardBox(
                  padding: const EdgeInsets.fromLTRB(8, 14, 14, 8),
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => _touch(context, d.localPosition.dx, prof),
                    onTapDown: (d) => _touch(context, d.localPosition.dx, prof),
                    onHorizontalDragEnd: (_) => setState(() => touchKm = null),
                    child: SizedBox(height: 170, child: CustomPaint(size: Size.infinite, painter: ProfileP(prof, rc.accent, rc.label3, cursor: touchKm))),
                  ),
                ),
                if (touchKm != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                        '${i.dec(touchKm!)} km · ${i.n(prof.reduce((a, b) => (a.$1 - touchKm!).abs() < (b.$1 - touchKm!).abs() ? a : b).$2)} m',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: rc.label2)),
                  ),
              ],
              if (sp.length > 1) ...[
                Header(fr ? 'Kilomètre par kilomètre' : 'Kilometre by kilometre'),
                CardBox(
                  child: Column(children: [
                    for (final x in sp)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          SizedBox(width: 52, child: Text('km ${x.km}', style: TextStyle(fontSize: 13, color: rc.label2))),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (c, bc) => Stack(children: [
                                Container(height: 22, decoration: BoxDecoration(color: rc.fill, borderRadius: BorderRadius.circular(6))),
                                Container(
                                  height: 22,
                                  width: math.max(6, bc.maxWidth * x.up / maxUp),
                                  decoration: BoxDecoration(
                                      color: Color.lerp(const Color(0xFF34C759), const Color(0xFFFF9500), (x.up / maxUp).clamp(0, 1))!.withValues(alpha: .85),
                                      borderRadius: BorderRadius.circular(6)),
                                ),
                                if (x.sec != null)
                                  Positioned(
                                    left: 8,
                                    top: 3,
                                    child: Text('${x.sec! ~/ 60}:${pad2(x.sec! % 60)} min/km',
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                                  ),
                              ]),
                            ),
                          ),
                          SizedBox(
                              width: 70,
                              child: Text('+${x.up.round()} / −${x.down.round()}',
                                  textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: rc.label2))),
                        ]),
                      ),
                  ]),
                ),
              ],
            ]),
          ),
        ]),
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 12,
          child: Material(
            color: rc.card,
            shape: const CircleBorder(),
            elevation: 2,
            child: IconButton(onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_back_rounded, color: rc.label)),
          ),
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          right: 12,
          child: Material(color: rc.card, shape: const CircleBorder(), elevation: 2, child: trackMenu(context, t)),
        ),
      ]),
    );
  }

  void _touch(BuildContext context, double x, List<(double, double)> prof) {
    final w = context.size?.width ?? 300;
    final mx = prof.last.$1;
    setState(() => touchKm = (x / (w - 54)).clamp(0, 1) * mx);
  }

}

void asSessionPick(BuildContext context, J t, double km, int min, {List<Pt>? gps}) {
    final i = context.i;
    final s = App.read(context);
    final fr = i.lang == 'fr';
    openSheet(context, (c) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar(fr ? 'Quel type de sortie ?' : 'What kind of outing?', right: i.t('cancel'), onRight: () => Navigator.pop(c)),
          const SizedBox(height: 8),
          Group([
            for (final k in const ['rando', 'ruck', 'marche', 'trail', 'course'])
              if (Catalog.I.fx.containsKey(k))
                Cell(
                  title: i.tr(Catalog.I.fx[k]!.name),
                  chevron: true,
                  onTap: () {
                    final nav = Navigator.of(c);
                    final outer = nav.context;
                    nav.pop();
                    final e = <String, dynamic>{'t': k, 'km': (km * 100).round() / 100, 'min': min};
                    if (k == 'ruck') e['kg'] = s.coros['kg'] ?? s.advent['kg'] ?? 10;
                    sessionSheet(outer, null, preset: {'title': '${t['name']}', 'efforts': [e], if (gps != null && gps.length > 10) '_gps': gps});
                  },
                ),
          ]),
        ]),
      );
    });
  }

class OfflineCard extends StatelessWidget {
  final J t;
  const OfflineCard(this.t, {super.key});
  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final p = trackPts(t);
    final fr0 = p.isNotEmpty && inFrance(LatLng(p.first.lat, p.first.lon));
    return ValueListenableBuilder<Map<String, DlState>>(
      valueListenable: Offline.I.progress,
      builder: (c, m, _) {
        final d = m[t['id']];
        final off = t['offline'] as Map?;
        Widget line(IconData ic, Color col, String a, String b) => Row(children: [
              Icon(ic, color: col),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: rc.label)),
                  Text(b, style: TextStyle(fontSize: 13, color: rc.label2)),
                ]),
              ),
            ]);
        List<Widget> body;
        if (!Offline.I.usable) {
          body = [line(Icons.cloud_off_rounded, rc.label3, fr ? "Dans l'app Android" : 'In the Android app', fr ? 'La carte se télécharge pour le hors-ligne.' : 'The map downloads for offline use.')];
        } else if (!fr0) {
          body = [
            line(Icons.cloud_off_rounded, rc.label3, fr ? 'Hors de France' : 'Outside France',
                fr ? "Seule la carte IGN (France) peut être téléchargée d'avance ; ailleurs, la carte vient du réseau." : 'Only the IGN map (France) can be downloaded ahead; elsewhere the map needs a network.')
          ];
        } else if (d != null && d.running) {
          body = [
            line(Icons.downloading_rounded, rc.accent, fr ? 'Téléchargement de la carte…' : 'Downloading the map…', '${d.done} / ${d.total}'),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: d.total == 0 ? null : d.done / d.total, minHeight: 6, color: rc.accent, backgroundColor: rc.fill),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Offline.I.cancel(t['id'] as String), child: Text(i.t('cancel'))),
            ),
          ];
        } else if (off != null) {
          body = [
            line(Icons.offline_pin_rounded, const Color(0xFF34C759), fr ? 'Disponible hors ligne' : 'Available offline',
                '${fr ? 'Plan IGN' : 'IGN map'} · ${fmtMo(numOf(off['bytes']).toInt())}${d?.err != null ? (fr ? ' · incomplète (réseau)' : ' · incomplete (network)') : ''}'),
            if (d?.err != null || numOf(off['n']) < numOf(off['of']) * .95)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => Offline.I.download(t), child: Text(fr ? 'Compléter' : 'Complete')),
              ),
          ];
        } else {
          final n = tilesFor(p).length;
          body = [
            line(Icons.cloud_download_outlined, rc.accent, fr ? 'Pas encore téléchargée' : 'Not downloaded yet',
                fr ? 'Plan IGN autour de la trace, environ ${fmtMo(n * 22000)}' : 'IGN map around the track, about ${fmtMo(n * 22000)}'),
            const SizedBox(height: 10),
            Btn(fr ? 'Télécharger pour le hors-ligne' : 'Download for offline', () => Offline.I.download(t), small: true),
          ];
        }
        return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body));
      },
    );
  }
}

Widget _dot(Color c) => Container(
      decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
    );

/* ---------------- dessins ---------------- */

/// Forme de la trace (vignette de la liste).
class ShapeP extends CustomPainter {
  final List<Pt> p;
  final Color c;
  ShapeP(this.p, this.c);
  @override
  void paint(Canvas cv, Size s) {
    if (p.length < 2) return;
    var a = p.first.lat, b = p.first.lat, x = p.first.lon, y = p.first.lon;
    for (final q in p) {
      a = math.min(a, q.lat);
      b = math.max(b, q.lat);
      x = math.min(x, q.lon);
      y = math.max(y, q.lon);
    }
    final k = math.cos((a + b) / 2 * math.pi / 180);
    final w = math.max((y - x) * k, 1e-9), h = math.max(b - a, 1e-9);
    final sc = math.min(s.width / w, s.height / h);
    final ox = (s.width - w * sc) / 2, oy = (s.height - h * sc) / 2;
    final path = Path();
    final step = math.max(1, p.length ~/ 300);
    for (var i = 0; i < p.length; i += step) {
      final o = Offset(ox + (p[i].lon - x) * k * sc, oy + (b - p[i].lat) * sc);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    cv.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeJoin = StrokeJoin.round
          ..color = c);
    final f = p.first;
    cv.drawCircle(Offset(ox + (f.lon - x) * k * sc, oy + (b - f.lat) * sc), 3.2, Paint()..color = const Color(0xFF34C759));
  }

  @override
  bool shouldRepaint(ShapeP o) => o.p != p || o.c != c;
}

/// Profil d'altitude (aire dégradée + courbe).
class ProfileP extends CustomPainter {
  final List<(double, double)> d;
  final Color c, lab;
  final bool small;
  final double? cursor;
  ProfileP(this.d, this.c, this.lab, {this.small = false, this.cursor});
  @override
  void paint(Canvas cv, Size s) {
    if (d.length < 2) return;
    final left = small ? 0.0 : 40.0, bottom = small ? 0.0 : 18.0;
    final w = s.width - left, h = s.height - bottom;
    var mn = d.first.$2, mx = d.first.$2;
    for (final x in d) {
      mn = math.min(mn, x.$2);
      mx = math.max(mx, x.$2);
    }
    final pad = math.max(10.0, (mx - mn) * .1);
    mn -= pad;
    mx += pad;
    final km = d.last.$1 == 0 ? 1 : d.last.$1;
    Offset at((double, double) p) => Offset(left + p.$1 / km * w, (1 - (p.$2 - mn) / (mx - mn)) * h);
    final line = Path()..moveTo(at(d.first).dx, at(d.first).dy);
    for (final p in d.skip(1)) {
      line.lineTo(at(p).dx, at(p).dy);
    }
    final area = Path.from(line)
      ..lineTo(left + w, h)
      ..lineTo(left, h)
      ..close();
    cv.drawPath(area, Paint()..shader = LinearGradient(colors: [c.withValues(alpha: .35), c.withValues(alpha: .02)], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(Rect.fromLTWH(0, 0, s.width, h)));
    cv.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = small ? 1.6 : 2.2
          ..color = c);
    if (!small) {
      final tp = TextPainter(textDirection: TextDirection.ltr);
      void txt(String t, Offset o) {
        tp.text = TextSpan(text: t, style: TextStyle(fontSize: 10, color: lab, fontFamily: 'SpaceGrotesk'));
        tp.layout();
        tp.paint(cv, o);
      }

      txt('${(mx - pad).round()} m', const Offset(0, 0));
      txt('${(mn + pad).round()} m', Offset(0, h - 12));
      txt('0', Offset(left, h + 4));
      txt('${km.toStringAsFixed(1)} km', Offset(left + w - 36, h + 4));
      if (cursor != null) {
        final x = left + cursor! / km * w;
        cv.drawLine(Offset(x, 0), Offset(x, h), Paint()..color = lab..strokeWidth = 1);
      }
    }
  }

  @override
  bool shouldRepaint(ProfileP o) => o.d != d || o.c != c || o.cursor != cursor;
}
