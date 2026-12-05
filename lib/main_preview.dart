// Aperçu web avec des données de démonstration (captures d'écran, essais sur navigateur).
// Pas utilisé par l'app Android, qui démarre par main.dart.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/catalog.dart';
import 'core/content.dart';
import 'dart:math' as math;

import 'core/fmt.dart';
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
  if (q['fresh'] != null) {
    store.fresh = true;
    store.st['onboarded'] = false;
  }
  runApp(App(store: store, child: const RuckApp()));
}
