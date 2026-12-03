// Vérifie que la v3 (Dart) calcule exactement comme la v2 (JavaScript).
// Les attendus viennent de la v2 lancée sur 160 séances et 70 tests tirés au hasard,
// avec la date figée au 3 décembre 2026 à midi.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruck365/core/catalog.dart';
import 'package:ruck365/core/fmt.dart';
import 'package:ruck365/core/logic.dart';
import 'package:ruck365/core/store.dart';

void main() {
  Catalog.fromJson(jsonDecode(File('assets/data/catalog.json').readAsStringSync()) as Map<String, dynamic>);
  final fx = jsonDecode(File('test/fixtures/parity.json').readAsStringSync()) as Map<String, dynamic>;
  final now = DateTime(2026, 12, 3, 12);

  for (final sex in ['H', 'F']) {
    group('parité $sex', () {
      final exp = fx[sex] as Map<String, dynamic>;
      final st = mergeState(exp['state'] as Map<String, dynamic>);
      List<Map<String, dynamic>> l(String k) => [for (final x in st[k] as List) (x as Map).cast<String, dynamic>()];

      test('score', () {
        final t = totals(l('sessions'), now);
        final e = exp['totals'] as Map<String, dynamic>;
        expect(t.year, e['year']);
        expect(t.month, e['month']);
        expect(t.week, e['week']);
        (e['per'] as Map<String, dynamic>).forEach((id, v) {
          expect(t.per[id]!, closeTo((v as num).toDouble(), 0.002), reason: id);
        });
      });

      test('série et totaux', () {
        expect(streak(l('sessions'), now), exp['streak']);
        final s = sums(l('sessions'));
        final e = exp['sums'] as Map<String, dynamic>;
        expect(s.n, e['n']);
        expect(s.km, closeTo((e['km'] as num).toDouble(), 1e-6));
        expect(s.pu, closeTo((e['pu'] as num).toDouble(), 1e-6));
        expect(s.tr, closeTo((e['tr'] as num).toDouble(), 1e-6));
      });

      test('Prêt ? pour chaque poste', () {
        final e = exp['ready'] as Map<String, dynamic>;
        for (final p in Catalog.I.profiles) {
          final r = readiness(p, sex, l('tests'), now);
          final x = e[p.id] as Map<String, dynamic>;
          expect(r.pc, x['pc'], reason: '${p.id} pc');
          expect(r.ok, x['ok'], reason: '${p.id} ok');
          expect(r.lvl, x['lvl'], reason: '${p.id} lvl');
          expect(r.pr?.c.k, x['pr'], reason: '${p.id} pr');
          final xc = x['crit'] as List;
          for (var i = 0; i < r.crit.length; i++) {
            final c = r.crit[i], y = xc[i] as Map<String, dynamic>;
            expect(c.c.k, y['k']);
            expect(c.v, y['v'] == null ? null : (y['v'] as num).toDouble(), reason: '${p.id} ${c.c.k} v');
            expect(c.lvl, y['lvl'], reason: '${p.id} ${c.c.k} lvl');
            expect(c.pc, closeTo((y['pc'] as num).toDouble(), 0.002), reason: '${p.id} ${c.c.k} pc');
            if (y['gap'] == null) {
              expect(c.gap, isNull);
            } else {
              expect(c.gap!, closeTo((y['gap'] as num).toDouble(), 0.002));
            }
          }
        }
      });

      test('médailles', () {
        final b = badgeList(st, sex, now);
        final e = exp['badges'] as List;
        expect(b.length, e.length);
        for (var i = 0; i < b.length; i++) {
          final y = e[i] as List;
          expect(b[i].id, y[0]);
          expect(b[i].on, y[1], reason: b[i].id);
          expect(b[i].v, closeTo((y[2] as num).toDouble(), 1e-6), reason: b[i].id);
        }
      });
    });
  }

  test('formats', () {
    expect(isoWeek(DateTime(2026, 12, 3)), '2026-W49');
    expect(isoWeek(DateTime(2027, 1, 1)), '2026-W53');
    expect(isoWeek(DateTime(2025, 12, 29)), '2026-W01');
    expect(parseTime('12:40'), 760);
    expect(parseTime("2h55'00"), 10500);
    expect(fmtTime(760), '12:40');
    expect(fmtTime(10500), '2:55:00');
    expect(fmtN(26797, 'fr'), '26 797');
    expect(fmtN(26797, 'en'), '26,797');
    expect(fmtDec(9.5, 'fr'), '9,5');
    expect(fmtDec(9, 'fr'), '9');
    expect(fmtDec2(5.05, 'en'), '5.05');
  });
}
