import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruck365/core/fit.dart';
import 'package:ruck365/core/hike.dart';

void main() {
  test('encodage des points aller-retour', () {
    final p = [Pt(44.15, 1.75, 200), Pt(44.14321, 1.74012, 230), Pt(-33.9, 151.2), Pt(44.15, 1.75)];
    final q = decodePts(encodePts(p));
    for (var k = 0; k < p.length; k++) {
      expect(q[k].lat, closeTo(p[k].lat, 1e-5));
      expect(q[k].lon, closeTo(p[k].lon, 1e-5));
    }
  });
  test('fichier FIT COROS lu', () {
    final p = parseFit(fakeFit(20));
    expect(p.length, 20);
    expect(p.first.lat, closeTo(44.15, 1e-6));
    expect(p.first.lon, closeTo(1.75, 1e-6));
    expect(p[3].ele, closeTo(303, .01));
    expect(p[3].t, 15);
  });
  test('GPX lu et stats', () {
    const x = '<gpx><trk><name>Test &amp; co</name><trkseg>'
        '<trkpt lat="44.0" lon="1.0"><ele>100</ele></trkpt>'
        '<trkpt lat="44.009" lon="1.0"><ele>150</ele></trkpt>'
        '<trkpt lat="44.0" lon="1.0"><ele>100</ele></trkpt>'
        '</trkseg></trk></gpx>';
    final g = parseGpx(x)!;
    expect(g.name, 'Test & co');
    final tr = makeTrack(g.name, g.pts);
    expect((tr['km'] as num).toDouble(), closeTo(2.0, .05));
    expect(tr['loop'], true);
  });
}

/// Fichier FIT minimal : une définition « record » puis [n] points.
Uint8List fakeFit(int n) {
  final body = BytesBuilder();
  body.add([0x40, 0, 0, 20, 0, 4, 253, 4, 0x86, 0, 4, 0x85, 1, 4, 0x85, 2, 2, 0x84]);
  for (var k = 0; k < n; k++) {
    final d = ByteData(15)
      ..setUint8(0, 0)
      ..setUint32(1, 1000000000 + k * 5, Endian.little)
      ..setInt32(5, ((44.15 + k * 1e-4) / 180 * 2147483648).round(), Endian.little)
      ..setInt32(9, ((1.75 - k * 1e-4) / 180 * 2147483648).round(), Endian.little)
      ..setUint16(13, ((300 + k) + 500) * 5, Endian.little);
    body.add(d.buffer.asUint8List());
  }
  final data = body.takeBytes();
  final h = ByteData(14)
    ..setUint8(0, 14)
    ..setUint8(1, 0x20)
    ..setUint16(2, 2100, Endian.little)
    ..setUint32(4, data.length, Endian.little);
  final hb = h.buffer.asUint8List()..setRange(8, 12, '.FIT'.codeUnits);
  return Uint8List.fromList([...hb, ...data, 0, 0]);
}
