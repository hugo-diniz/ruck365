// Aperçu web avec des données de démonstration (captures d'écran, essais sur navigateur).
// Pas utilisé par l'app Android, qui démarre par main.dart.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/catalog.dart';
import 'core/content.dart';
import 'dart:math' as math;

import 'core/fmt.dart';
import 'core/gps.dart';
import 'core/plan.dart';
import 'core/hike.dart';
import 'core/store.dart';
import 'main.dart';
import 'ui/kit.dart';

Map<String, dynamic> demoState() {
  final now = DateTime.now();
  String d(int back) => isoDate(DateTime(now.year, now.month, now.day - back));
  final ses = <Map<String, dynamic>>[];
  var n = 0;
  void add(int back, String title, List<Map<String, dynamic>> e, [int? rpe]) =>
      ses.add({'id': 'd${n++}', 'date': d(back), 'title': title, 'efforts': e, 'rpe': rpe, 'notes': ''});
  for (var w = 0; w < 30; w++) {
    add(w * 7 + 1, 'Ruck du matin', [
      {'t': 'ruck', 'km': 8 + w % 4, 'kg': 12, 'min': 90}
    ], 6);
    add(w * 7 + 3, 'Fractionné', [
      {'t': 'course', 'km': 6, 'min': 32},
      {'t': 'pompes', 'reps': 60}
    ], 7);
    if (w % 2 == 0) {
      add(w * 7 + 5, 'Haut du corps', [
        {'t': 'tractions', 'reps': 30},
        {'t': 'pompes', 'reps': 100},
        {'t': 'gainage', 's': 180}
      ], 8);
    }
  }
  return mergeState({
    'v': 2,
    'lang': 'fr',
    'me': {'name': 'Hugo', 'sex': 'H', 'age': 24, 'bw': 76, 'goal': 'inf'},
    'sessions': ses,
    'tests': [
      {'id': 't1', 'date': d(80), 'k': 'lucleger', 'v': 7.5},
      {'id': 't2', 'date': d(40), 'k': 'lucleger', 'v': 8.5},
      {'id': 't3', 'date': d(10), 'k': 'lucleger', 'v': 9},
      {'id': 't4', 'date': d(60), 'k': 'tractions', 'v': 7},
      {'id': 't5', 'date': d(12), 'k': 'tractions', 'v': 10},
      {'id': 't6', 'date': d(12), 'k': 'killy', 'v': 118},
    ],
    'advent': {'done': {'${now.year}-1': 'x', '${now.year}-2': 'y'}, 'kg': 10},
    'prog': {'on': true, 'start': d(20), 'run': 1, 'level': 1, 'track': 'inf'},
    'onboarded': true,
    'tracks': [demoTrack()],
    'notifAsked': true,
  });
}

/// Boucle de démonstration (~12 km, 600 m de dénivelé) autour de Saint-Antonin-Noble-Val.
Map<String, dynamic> demoTrack() {
  final p = <Pt>[];
  for (var k = 0; k <= 400; k++) {
    final a = k / 400 * 2 * math.pi;
    final r = .018 + .004 * math.sin(3 * a);
    p.add(Pt(44.15 + r * math.sin(a), 1.75 + r * 1.4 * math.cos(a), 160 + 250 * math.pow(math.sin(a / 2), 2) + 40 * math.sin(5 * a)));
  }
  return makeTrack('Boucle du Roc Deymié', p, date: isoDate(DateTime.now()));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Catalog.load();
  await Content.load();
  final store = Store()
    ..st = demoState()
    ..loaded = true
    ..fresh = false;
  final q = Uri.base.queryParameters;
  if (q['lang'] != null) store.st['lang'] = q['lang'];
  if (q['theme'] != null) store.st['theme'] = q['theme'];
  if (q['accent'] != null) store.st['accent'] = q['accent'];
  if (q['mode'] != null) store.st['mode'] = q['mode'];
  if (q['rank'] != null) (store.st['feat'] as Map)['rank'] = true;
  if (q['plan'] != null) {
    Plan.create(store, {
      'target': '2027-08-02',
      'kind': 'tests',
      'level': 1,
      'days': [1, 3, 5, 6],
      'dur': 60,
      'gear': {'bar': true, 'gym': false, 'pool': false, 'bag': true, 'kg': 15},
      'inj': <String>[],
      'track': 'inf',
    });
    final pl = Plan(store);
    store.st['plan']['start'] = isoDate(mondayOf(DateTime.now()).subtract(const Duration(days: 14)));
    // semaine 1 faite, une séance ratée la semaine dernière
    for (final x in Plan(store).week(0, withCarry: false).sessions) {
      (store.st['sessions'] as List).add({...pl.preset(x, 'fr'), 'id': 'pl${x.key}', 'date': isoDate(x.date), 'rpe': 6, 'notes': ''});
    }
    final w1 = Plan(store).week(1, withCarry: false).sessions;
    for (final x in w1.skip(1)) {
      (store.st['sessions'] as List).add({...pl.preset(x, 'fr'), 'id': 'pl${x.key}', 'date': isoDate(x.date), 'rpe': 6, 'notes': ''});
    }
  }
  if (q['fresh'] != null) {
    store.fresh = true;
    store.st['onboarded'] = false;
  }
  seedGps(store);
  runApp(App(store: store, child: const RuckApp()));
}

/// Trois sorties sur la même boucle de 7 km (allures différentes) et un segment sur la côte.
void seedGps(Store store) {
  Gps.I.store = store;
  final now = DateTime.now();
  final rnd = math.Random(7);
  List<Pt> run(double base) {
    final p = <Pt>[];
    var t = 0.0;
    Pt? prev;
    for (var k = 0; k <= 700; k++) {
      final a = k / 700 * 2 * math.pi;
      final r = .0105 + .0025 * math.sin(3 * a);
      final q = Pt(44.152 + r * math.sin(a) + (rnd.nextDouble() - .5) * 2e-5, 1.752 + r * 1.4 * math.cos(a) + (rnd.nextDouble() - .5) * 2e-5,
          170 + 120 * math.pow(math.sin(a / 2), 2) + 15 * math.sin(4 * a));
      if (prev != null) {
        final dd = distM(prev, q);
        final g = (q.ele! - prev.ele!) / math.max(dd, 1);
        // plus lent en montée
        t += dd * base * (1 + g * 6).clamp(.7, 2.2) / 1000;
      }
      p.add(Pt(q.lat, q.lon, q.ele, t.round()));
      prev = q;
    }
    return p;
  }

  final ses = store.st['sessions'] as List;
  final paces = [345.0, 330.0, 362.0];
  for (var n = 0; n < 3; n++) {
    final pts = run(paces[n]);
    final g = makeTrack('', pts, src: 'coros', sid: 'run$n');
    final km = numOf(g['km']);
    ses.add({
      'id': 'run$n',
      'date': isoDate(DateTime(now.year, now.month, now.day - n * 6)),
      'title': 'Footing du Roc · COROS',
      'efforts': [
        {'t': 'course', 'km': km, 'min': (numOf(g['dur']) / 60).round()}
      ],
      'rpe': 6,
      'notes': '',
      'ext': 'coros:demo$n',
    });
    Gps.I.seed('run$n', g);
  }
  final p0 = trackPts(Gps.I.mem('run0')!);
  final d0 = cumDist(p0);
  final sg = makeSegment('Côte du Roc', slice(p0, d0, 1200, 2600), from: 'run0');
  store.st['segments'] = [sg];
  Gps.I.matchSegmentAll(sg);
}
