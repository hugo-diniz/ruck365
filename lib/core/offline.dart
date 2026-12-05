/// Cartes hors ligne : tuiles téléchargées autour d'une trace, rangées dans files/tiles/<fond>/<z>/<x>/<y>.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'features.dart' show J;
import 'hike.dart';
import 'store.dart';

/// Fonds qu'on a le droit de télécharger d'avance (l'IGN l'autorise ; OpenStreetMap et
/// OpenTopoMap l'interdisent dans leurs conditions d'usage).
const offlineStyles = {
  'ign': 'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&STYLE=normal&TILEMATRIXSET=PM'
      '&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&LAYER=GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2&FORMAT=image/png',
  'sat': 'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&STYLE=normal&TILEMATRIXSET=PM'
      '&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}&LAYER=ORTHOIMAGERY.ORTHOPHOTOS&FORMAT=image/jpeg',
};

/// Zoom maximum téléchargé : au-delà la carte agrandit le niveau 16 (≈ 2 m par pixel).
const offlineMaxZ = 16, offlineMinZ = 10;

String? tilesRoot;

String tilePath(String style, int z, int x, int y) => '$tilesRoot/tiles/$style/$z/$x/$y';

(int, int) tileOf(double lat, double lon, int z) {
  final n = 1 << z;
  final x = ((lon + 180) / 360 * n).floor().clamp(0, n - 1);
  final r = lat * math.pi / 180;
  final y = ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor().clamp(0, n - 1);
  return (x, y);
}

/// Tuiles à télécharger : un couloir autour de la trace (± 1 tuile aux zooms fins),
/// toute l'emprise aux zooms larges.
List<(int, int, int)> tilesFor(List<Pt> p) {
  final out = <(int, int, int)>{};
  if (p.isEmpty) return [];
  var a = p.first.lat, b = p.first.lat, c = p.first.lon, d = p.first.lon;
  for (final q in p) {
    a = math.min(a, q.lat);
    b = math.max(b, q.lat);
    c = math.min(c, q.lon);
    d = math.max(d, q.lon);
  }
  for (var z = offlineMinZ; z <= offlineMaxZ; z++) {
    if (z <= 13) {
      final (x0, y0) = tileOf(b, c, z);
      final (x1, y1) = tileOf(a, d, z);
      for (var x = x0 - 1; x <= x1 + 1; x++) {
        for (var y = y0 - 1; y <= y1 + 1; y++) {
          out.add((z, x, y));
        }
      }
    } else {
      for (final q in p) {
        final (x, y) = tileOf(q.lat, q.lon, z);
        for (var dx = -1; dx <= 1; dx++) {
          for (var dy = -1; dy <= 1; dy++) {
            out.add((z, x + dx, y + dy));
          }
        }
      }
    }
  }
  return out.toList();
}

class DlState {
  final int done, total;
  final bool running;
  final String? err;
  const DlState(this.done, this.total, this.running, [this.err]);
}

class Offline {
  static final Offline I = Offline._();
  Offline._();

  Store? store;

  /// Avancement des téléchargements en cours, par id de trace.
  final progress = ValueNotifier<Map<String, DlState>>({});
  final _stop = <String>{};

  bool get usable => !kIsWeb && tilesRoot != null;

  bool running(String id) => progress.value[id]?.running == true;

  /// Télécharge la carte d'une trace (fond IGN). Silencieux si déjà fait ou hors de France.
  Future<void> download(J tr, {String style = 'ign'}) async {
    final s = store;
    final id = tr['id'] as String;
    if (!usable || s == null || running(id) || !offlineStyles.containsKey(style)) return;
    final pts = trackPts(tr);
    final list = tilesFor(pts);
    var done = 0, fails = 0, bytes = 0;
    void set(bool run, [String? err]) => progress.value = {...progress.value, id: DlState(done, list.length, run, err)};
    set(true);
    _stop.remove(id);
    final cli = HttpClient()
      ..userAgent = 'Ruck365/3 (fr.ruck365.app)'
      ..connectionTimeout = const Duration(seconds: 15);
    var k = 0;
    Future<void> worker() async {
      while (k < list.length && !_stop.contains(id)) {
        final (z, x, y) = list[k++];
        final f = File(tilePath(style, z, x, y));
        try {
          if (await f.exists()) {
            bytes += await f.length();
          } else {
            final url = offlineStyles[style]!.replaceAll('{z}', '$z').replaceAll('{x}', '$x').replaceAll('{y}', '$y');
            final rq = await cli.getUrl(Uri.parse(url));
            final rs = await rq.close().timeout(const Duration(seconds: 30));
            final data = await rs.fold<BytesBuilder>(BytesBuilder(copy: false), (b, c) => b..add(c));
            if (rs.statusCode == 200 && data.length > 0) {
              await f.parent.create(recursive: true);
              await f.writeAsBytes(data.takeBytes());
              bytes += await f.length();
            } else if (rs.statusCode != 404) {
              fails++;
            }
          }
        } catch (_) {
          fails++;
        }
        done++;
        if (done % 8 == 0) set(true);
      }
    }

    await Future.wait([for (var w = 0; w < 6; w++) worker()]);
    cli.close(force: true);
    final stopped = _stop.remove(id);
    if (!stopped) {
      tr['offline'] = <String, dynamic>{'style': style, 'n': done - fails, 'of': list.length, 'bytes': bytes, 'at': DateTime.now().toIso8601String()};
      s.save();
    }
    set(false, fails > list.length / 10 ? 'net' : null);
  }

  void cancel(String id) => _stop.add(id);

  /// Taille totale des cartes téléchargées (octets).
  Future<int> size() async {
    if (!usable) return 0;
    final d = Directory('$tilesRoot/tiles');
    if (!await d.exists()) return 0;
    var n = 0;
    await for (final e in d.list(recursive: true, followLinks: false)) {
      if (e is File) n += await e.length();
    }
    return n;
  }

  /// Supprime toutes les cartes hors ligne.
  Future<void> clear() async {
    for (final id in progress.value.keys) {
      if (running(id)) cancel(id);
    }
    final s = store;
    if (s != null) {
      for (final t in (s.st['tracks'] as List? ?? const [])) {
        (t as Map).remove('offline');
      }
      s.save();
    }
    if (!usable) return;
    final d = Directory('$tilesRoot/tiles');
    if (await d.exists()) await d.delete(recursive: true);
    progress.value = {};
  }
}

String fmtMo(int b) => b < 1e6 ? '${(b / 1e3).round()} ko' : '${(b / 1e6).toStringAsFixed(b < 1e7 ? 1 : 0)} Mo';
