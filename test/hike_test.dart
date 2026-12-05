import 'package:flutter_test/flutter_test.dart';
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
