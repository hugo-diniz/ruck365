// Plan jusqu'à la date des tests : phases, contenu, contre-temps, pause, validation automatique.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruck365/core/catalog.dart';
import 'package:ruck365/core/content.dart';
import 'package:ruck365/core/fmt.dart';
import 'package:ruck365/core/plan.dart';
import 'package:ruck365/core/store.dart';

Store mk({List<int> days = const [1, 3, 5, 6], Map<String, dynamic>? gear, int weeksBack = 0, String track = 'inf'}) {
  final s = Store();
  s.st['me']['goal'] = track;
  s.st['mode'] = 'mil';
  final now = DateTime.now();
  Plan.create(s, {
    'target': isoDate(now.add(const Duration(days: 33 * 7 + 3))),
    'kind': 'tests',
    'level': 1,
    'days': days,
    'dur': 60,
    'gear': gear ?? {'bar': true, 'gym': false, 'pool': false, 'bag': true, 'kg': 15},
    'inj': <String>[],
    'track': track,
  });
  if (weeksBack > 0) s.st['plan']['start'] = isoDate(mondayOf(now).subtract(Duration(days: 7 * weeksBack)));
  return s;
}

void main() {
  Catalog.fromJson(jsonDecode(File('assets/data/catalog.json').readAsStringSync()) as Map<String, dynamic>);
  Content.fromJson(jsonDecode(File('assets/data/content.json').readAsStringSync()) as Map<String, dynamic>,
      jsonDecode(File('assets/data/moves.json').readAsStringSync()) as Map<String, dynamic>);

  test('phases jusqu\'à la date, bilan au départ, affûtage avant le jour J', () {
    final pl = Plan(mk());
    expect(pl.targetWeek, inInclusiveRange(32, 34));
    expect(pl.phaseOf(0), 'fond');
    expect(pl.phaseOf(pl.lastNormal), 'spe');
    expect(pl.phaseOf(pl.targetWeek - 1), 'taper');
    expect(pl.phaseOf(pl.targetWeek), 'day');
    expect(pl.week(0).bilan, 'start');
    // au moins 3 bilans sur le plan
    var n = 0;
    for (var w = 0; w <= pl.lastNormal; w++) {
      if (pl.week(w, withCarry: false).bilan != null) n++;
    }
    expect(n, greaterThanOrEqualTo(3));
  });

  test('une séance par jour dispo, clés uniques, jours choisis', () {
    final pl = Plan(mk(days: [2, 4, 6, 7]));
    for (final w in [0, 5, 12, 20, 28]) {
      final wk = pl.week(w, withCarry: false);
      expect(wk.sessions.length, 4, reason: 'semaine $w');
      expect(wk.sessions.map((x) => x.key).toSet().length, 4);
      for (final x in wk.sessions) {
        expect([2, 4, 6, 7], contains(x.date.weekday));
      }
    }
    // semaine chargée : 2 séances clés
    pl.setBusy(3, true);
    final b = pl.week(3, withCarry: false);
    expect(b.sessions.length, 2);
    expect(b.sessions.every((x) => x.keyS), isTrue);
  });

  test('matériel : sans barre ni salle, pas de tractions ni de poulie', () {
    final pl = Plan(mk(gear: {'bar': false, 'gym': false, 'pool': false, 'bag': false, 'kg': 0}));
    for (var w = 0; w <= pl.lastNormal; w++) {
      for (final x in pl.week(w, withCarry: false).sessions) {
        for (final it in x.items) {
          expect(['tra', 'trs', 'trx', 'pou', 'poux'], isNot(contains(it[0])), reason: '${x.key} ${it[0]}');
        }
      }
    }
  });

  test('séance clé ratée la semaine passée : reprise cette semaine', () {
    final s = mk(weeksBack: 1);
    final pl = Plan(s);
    final prev = pl.week(0, withCarry: false);
    expect(prev.sessions.where((x) => x.keyS && x.state == 'missed'), isNotEmpty);
    final cur = pl.week(1);
    expect(cur.sessions.where((x) => x.carried), isNotEmpty);
    expect(cur.sessions.length, lessThanOrEqualTo(4));
  });

  test('pause de 10 jours : semaine de reprise et plan resserré', () {
    final s = mk(weeksBack: 3);
    final pl = Plan(s);
    final before = pl.posOf(pl.lastNormal);
    s.st['plan']['pause'] = {'from': isoDate(DateTime.now().subtract(const Duration(days: 10))), 'why': 'sick'};
    expect(pl.paused, isTrue);
    pl.resume();
    expect(pl.paused, isFalse);
    final segs = Plan(s).segs;
    expect(segs.last['rep'], greaterThanOrEqualTo(10));
    final w = (segs.last['w'] as num).toInt();
    expect(Plan(s).week(w, withCarry: false).reprise, isTrue);
    // on finit toujours le programme à temps
    expect(Plan(s).posOf(Plan(s).lastNormal), closeTo(before, 1e-9));
  });

  test('validation automatique par une course enregistrée', () {
    final s = mk(weeksBack: 1);
    final pl = Plan(s);
    final run = pl.week(1, withCarry: false).sessions.firstWhere((x) => x.cat == 'run', orElse: () => pl.week(0, withCarry: false).sessions.firstWhere((x) => x.cat == 'run'));
    (s.st['sessions'] as List).add({
      'id': 'c1',
      'date': isoDate(run.date),
      'title': 'Footing · COROS',
      'efforts': [
        {'t': 'course', 'km': 9, 'min': 60}
      ],
      'ext': 'coros:1',
    });
    expect(pl.autoMatch(), isTrue);
    final again = Plan(s).week(run.week, withCarry: false).sessions.firstWhere((x) => x.key == run.key);
    expect(again.state, 'done');
  });

  test('début : prochain lundi par défaut, choix d\'un autre lundi', () {
    final s = mk();
    s.st['plan'] = null;
    Plan.create(s, {'target': '2027-08-02', 'days': [1, 3, 5], 'level': 1});
    final pl = Plan(s);
    expect(pl.start.weekday, 1);
    expect(pl.start, Plan.nextMonday());
    if (DateTime.now().weekday != 1) {
      expect(pl.notStarted, isTrue);
      final x = pl.nextSession()!;
      expect(x.date.isBefore(pl.start), isFalse);
      expect(x.state, 'todo');
    }
    // changer le début repart de zéro (anciens reports effacés)
    pl.move(pl.week(0).sessions.first, pl.start.add(const Duration(days: 1)));
    Plan.create(s, {'start': '2027-01-06', 'target': '2027-08-02', 'days': [1, 3, 5], 'level': 1});
    expect(isoDate(Plan(s).start), '2027-01-04');
    expect((s.st['plan']['moves'] as Map).isEmpty, isTrue);
  });

  test('fêtes : pas de séance les 24, 25, 31 déc. et 1er janv., semaines allégées', () {
    final s = mk();
    s.st['plan'] = null;
    Plan.create(s, {'start': '2026-12-21', 'target': '2027-08-02', 'days': [1, 3, 4, 5, 6], 'level': 1, 'fetes': true});
    final pl = Plan(s);
    for (final w in [0, 1]) {
      final wk = pl.week(w, withCarry: false);
      expect(wk.busy, isTrue, reason: 'semaine $w');
      expect(wk.sessions.length, 2);
      for (final x in wk.sessions) {
        expect(['2026-12-24', '2026-12-25', '2026-12-31', '2027-01-01'], isNot(contains(isoDate(x.date))));
      }
    }
    expect(pl.week(2, withCarry: false).busy, isFalse);
  });

  test('migration : plan v1 sans séance validée → prochain lundi, rappels activés', () {
    final s = mk(weeksBack: 1);
    s.st['plan']['v'] = 1;
    (s.notif['prog'] as Map)['on'] = false;
    Plan.migrate(s);
    expect(Plan(s).start, Plan.nextMonday());
    expect(s.st['plan']['v'], 3);
    expect((s.notif['prog'] as Map)['on'], isTrue);
  });

  test('notifications : datées, futures, avec boutons, sautées une fois faites', () {
    final s = mk(weeksBack: 1);
    final pl = Plan(s);
    final n = pl.notifs();
    expect(n, isNotEmpty);
    expect(n.length, lessThanOrEqualTo(80));
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(n.every((e) => (e['at'] as int) > now), isTrue);
    expect(n.map((e) => e['rc']).toSet().length, n.length);
    final sess = n.where((e) => '${e['skip']}'.startsWith('plan:')).toList();
    if (sess.isNotEmpty) {
      expect((sess.first['actions'] as List).length, 3);
      // une fois faite, la séance passe dans les clés à sauter
      final key = '${sess.first['skip']}'.substring(5);
      (s.st['sessions'] as List).add({'id': 'z', 'date': isoDate(DateTime.now()), 'title': 'x', 'efforts': [{'t': 'pompes', 'reps': 10}], 'prog': key});
      expect(Plan(s).doneKeys(), contains(key));
    }
    // en pause : seulement « Ça va mieux ? »
    s.st['plan']['pause'] = {'from': isoDate(DateTime.now())};
    expect(Plan(s).notifs().every((e) => '${e['id']}'.startsWith('pz')), isTrue);
  });

  test('départ un samedi : la 1re semaine ne garde que les jours à partir du départ', () {
    final s = mk();
    s.st['plan'] = null;
    Plan.create(s, {'start': '2027-01-02', 'target': '2027-08-02', 'days': [1, 3, 5, 6, 7], 'level': 1, 'fetes': true});
    final pl = Plan(s);
    expect(isoDate(pl.first), '2027-01-02');
    expect(isoDate(pl.start), '2026-12-28');
    final w0 = pl.week(0, withCarry: false);
    expect(w0.sessions, isNotEmpty);
    expect(w0.sessions.length, lessThanOrEqualTo(2));
    for (final x in w0.sessions) {
      expect(x.date.isBefore(DateTime(2027, 1, 2)), isFalse, reason: isoDate(x.date));
    }
    // semaine suivante complète
    expect(pl.week(1, withCarry: false).sessions.length, 5);
  });
}
