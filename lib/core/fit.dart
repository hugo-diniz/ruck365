/// Lecteur minimal de fichiers FIT (Garmin/COROS) : extrait les points GPS des messages « record ».
library;

import 'dart:typed_data';

import 'hike.dart';

/// Points (lat, lon, altitude, secondes depuis le début) d'un fichier FIT. Liste vide si illisible.
List<Pt> parseFit(Uint8List b) {
  final out = <Pt>[];
  if (b.length < 14) return out;
  final hs = b[0];
  if (hs < 12 || b.length < hs || String.fromCharCodes(b.sublist(8, 12)) != '.FIT') return out;
  final bd = ByteData.sublistView(b);
  final dataSize = bd.getUint32(4, Endian.little);
  final end = (hs + dataSize).clamp(0, b.length);
  var i = hs;

  final defs = <int, _Def>{};
  int? t0;
  var lastTs = 0;

  while (i < end) {
    final h = b[i++];
    if ((h & 0x80) != 0) {
      // en-tête compressé (horodatage relatif) : message de données
      final local = (h >> 5) & 0x3;
      final off = h & 0x1f;
      final d = defs[local];
      if (d == null) return out;
      var ts = (lastTs & ~0x1f) + off;
      if (off < (lastTs & 0x1f)) ts += 0x20;
      lastTs = ts;
      i = _data(bd, i, d, out, (t) => t0 ??= t, ts, (t) => lastTs = t, () => t0);
      if (i < 0) return out;
      continue;
    }
    final local = h & 0x0f;
    if ((h & 0x40) != 0) {
      // message de définition
      final dev = (h & 0x20) != 0;
      if (i + 5 > end) return out;
      final big = b[i + 1] == 1;
      final glob = bd.getUint16(i + 2, big ? Endian.big : Endian.little);
      final n = b[i + 4];
      i += 5;
      final f = <(int, int, int)>[];
      for (var k = 0; k < n; k++) {
        if (i + 3 > end) return out;
        f.add((b[i], b[i + 1], b[i + 2]));
        i += 3;
      }
      var devSize = 0;
      if (dev) {
        final nd = b[i++];
        for (var k = 0; k < nd; k++) {
          devSize += b[i + 1];
          i += 3;
        }
      }
      defs[local] = _Def(glob, big, f, devSize);
    } else {
      final d = defs[local];
      if (d == null) return out;
      i = _data(bd, i, d, out, (t) => t0 ??= t, null, (t) => lastTs = t, () => t0);
      if (i < 0) return out;
    }
  }
  return out;
}

class _Def {
  final int glob, devSize;
  final bool big;
  final List<(int, int, int)> f; // (numéro, taille, type de base)
  _Def(this.glob, this.big, this.f, this.devSize);
  int get size => f.fold(0, (a, x) => a + x.$2) + devSize;
}

const _semi = 180 / 2147483648.0;

int _data(ByteData bd, int i, _Def d, List<Pt> out, void Function(int) first, int? cts, void Function(int) setTs, int? Function() t0) {
  if (i + d.size > bd.lengthInBytes) return -1;
  if (d.glob != 20) return i + d.size; // seul « record » nous intéresse
  final e = d.big ? Endian.big : Endian.little;
  int? lat, lon, ts = cts, hr;
  double? alt;
  var p = i;
  for (final (num, sz, _) in d.f) {
    switch (num) {
      case 0 when sz == 4:
        final v = bd.getInt32(p, e);
        if (v != 0x7fffffff) lat = v;
      case 1 when sz == 4:
        final v = bd.getInt32(p, e);
        if (v != 0x7fffffff) lon = v;
      case 2 when sz == 2:
        final v = bd.getUint16(p, e);
        if (v != 0xffff && alt == null) alt = v / 5 - 500;
      case 78 when sz == 4:
        final v = bd.getUint32(p, e);
        if (v != 0xffffffff) alt = v / 5 - 500;
      case 3 when sz == 1:
        final v = bd.getUint8(p);
        if (v != 0xff && v > 25) hr = v;
      case 253 when sz == 4:
        final v = bd.getUint32(p, e);
        if (v != 0xffffffff) ts = v;
    }
    p += sz;
  }
  if (ts != null) {
    setTs(ts);
    first(ts);
  }
  if (lat != null && lon != null) {
    final la = lat * _semi, lo = lon * _semi;
    if (la.abs() <= 90 && lo.abs() <= 180 && !(la == 0 && lo == 0)) {
      final s0 = t0();
      out.add(Pt(la, lo, alt, ts != null && s0 != null ? ts - s0 : null)..hr = hr);
    }
  }
  return i + d.size;
}
