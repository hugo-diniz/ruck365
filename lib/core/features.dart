/// Logique des modules : programme, routine pompes, corps et cardio, Ruck Me, défis,
/// classement, notifications et widget. Portée de la v2 sans changer les règles.
library;

import 'plan.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'catalog.dart';
import 'content.dart';
import 'fmt.dart';
import 'i18n.dart';
import 'logic.dart';
import 'store.dart';

typedef J = Map<String, dynamic>;

List<J> sessionsOf(Store s) => s.sessions;

/* =========================================================
   Programme sélection 12 semaines
   ========================================================= */

String _secTxt(num b, String lang) {
  final bi = b.toInt();
  return bi < 60 ? '$bi s' : '${bi ~/ 60} min${bi % 60 != 0 ? ' ${bi % 60} s' : ''}';
}

/// Texte de dosage d'un exercice (« 3 × 12 », « 20 min »…).
String pxDesc(String k, List a, String lang) {
  final fr = lang == 'fr';
  String n(int i) => i < a.length ? '${a[i]}' : '';
  num v(int i) => i < a.length && a[i] is num ? a[i] as num : 0;
  switch (k) {
    case 'foot':
    case 'rec':
    case 'tp':
      return '${n(0)} min';
    case 'sq':
    case 'row':
    case 'tra':
    case 'trs':
    case 'pi':
    case 'po':
    case 'mc':
    case 'ab':
    case 'bu':
      return '${n(0)} × ${n(1)}';
    case 'fe':
    case 'st':
      return '${n(0)} × ${n(1)} ${fr ? 'par jambe' : 'per leg'}';
    case 'ki':
      return '${n(0)} × ${_secTxt(v(1), lang)}';
    case 'gv':
      return '${n(0)} × ${n(1)} s';
    case 'gl':
      return '${n(0)} × ${n(1)} s ${fr ? 'de chaque côté' : 'each side'}';
    case 'trx':
      return fr ? '1 série max' : '1 max set';
    case 'pou':
      return '${n(0)} × ${n(1)}${a.length > 2 && a[2] != null && '${a[2]}'.isNotEmpty ? ' · ${a[2]}' : ''}';
    case 'poux':
      return '8–10 + 3 × 10';
    case 'fr':
      return '${n(0)} × (${n(1)} s ${fr ? 'rapide' : 'fast'} / ${n(2)} s ${fr ? 'marche' : 'walk'})';
    case 'nav':
      return '${n(0)} × (${v(1) < 60 ? '${n(1)} s' : '1 min'} / ${n(2)} s ${fr ? 'repos' : 'rest'})';
    case 'll':
      return fr
          ? "8 min, sans finir à l'échec (sinon 8 × 40 s rapide / 30 s marche)"
          : '8 min, not to failure (or 8 × 40 s fast / 30 s walk)';
    case 'llf':
      return fr ? 'selon ton niveau' : 'to your level';
    case 'sim':
      return fr ? "effort soutenu, stop avant l'explosion" : 'hard, stop before blowing up';
    case 'mob':
      return '10 min';
    case 'kim':
    case 'trt':
    case 'pot':
      return '1 × max';
    case 'llx':
      return '';
    case 'rk':
      return '${n(0)} km · ${n(1)} kg';
    case 'rkt':
      return fr ? 'chrono, objectif sous 3 h' : 'timed, aim under 3 h';
    case 'ivr':
      final on = v(1).toInt();
      final t = on >= 60 ? '${on ~/ 60} min${on % 60 != 0 ? ' ${on % 60} s' : ''}' : '$on s';
      return '${n(0)} × ($t ${fr ? 'vite' : 'fast'} / ${n(2)} s ${fr ? 'trot' : 'jog'})';
    case 'c8t':
      return fr ? 'à fond, sur terrain plat' : 'all out, flat course';
    case 'c3t':
      return fr ? 'à fond' : 'all out';
    case 'sw':
      return '${n(0)} m ${fr ? 'dont' : 'incl.'} ${n(1)} × 10 m ${fr ? 'apnée' : 'underwater'}';
    case 'swt':
      return fr ? 'conditions du test' : 'test conditions';
  }
  return '';
}

double _r1(num x) => jsRound(x * 10) / 10;

/// Effort enregistré pour un exercice (points, muscles, cardio).
J pxEffort(String k, List a) {
  num v(int i) => i < a.length && a[i] is num ? a[i] as num : 0;
  final x = v(0), b = v(1), c = v(2);
  switch (k) {
    case 'foot':
      return {'t': 'course', 'km': _r1(x / 6.5), 'min': x};
    case 'sq':
      return {'t': 'squats', 'reps': x * b};
    case 'fe':
    case 'st':
      return {'t': 'squats', 'reps': x * b * 2};
    case 'ki':
    case 'gv':
      return {'t': 'gainage', 's': x * b};
    case 'gl':
      return {'t': 'gainage', 's': x * b * 2};
    case 'row':
    case 'pou':
      return {'t': 'muscu', 'min': jsRound(x * 1.5)};
    case 'tra':
      return {'t': 'elastique', 'reps': x * b};
    case 'trs':
      return {'t': 'tractions', 'reps': x * b};
    case 'trx':
      return {'t': 'elastique', 'reps': 9};
    case 'poux':
      return {'t': 'muscu', 'min': 6};
    case 'pi':
    case 'po':
      return {'t': 'pompes', 'reps': x * b};
    case 'fr':
    case 'nav':
      return {'t': 'cardio', 'min': jsRound(x * (b + c) / 60)};
    case 'mc':
    case 'ab':
      return {'t': 'abdos', 'reps': x * b};
    case 'bu':
      return {'t': 'cardio', 'min': math.max(2, jsRound(x * b / 8))};
    case 'll':
      return {'t': 'cardio', 'min': 8};
    case 'llf':
    case 'sim':
      return {'t': 'cardio', 'min': 10};
    case 'rec':
      return {'t': 'marche', 'km': _r1(x / 12), 'min': x};
    case 'mob':
      return {'t': 'yoga', 'min': 10};
    case 'kim':
      return {'t': 'gainage', 's': 90};
    case 'llx':
      return {'t': 'cardio', 'min': 12};
    case 'trt':
      return {'t': 'tractions', 'reps': 5};
    case 'rk':
      return {'t': 'ruck', 'km': x, 'kg': b, 'min': jsRound(x * 11)};
    case 'rkt':
      return {'t': 'ruck', 'km': 15, 'kg': 15, 'min': 180};
    case 'tp':
      return {'t': 'course', 'km': _r1(x / 5), 'min': x};
    case 'ivr':
      return {'t': 'course', 'km': _r1(x * b / 60 / 4.3), 'min': jsRound(x * (b + c) / 60)};
    case 'c8t':
      return {'t': 'course', 'km': 8, 'min': 40};
    case 'c3t':
      return {'t': 'course', 'km': 3, 'min': 13};
    case 'sw':
      return {'t': 'natation', 'm': x};
    case 'swt':
      return {'t': 'natation', 'm': 200};
    case 'pot':
      return {'t': 'muscu', 'min': 5};
  }
  return {'t': 'autre', 'min': 10};
}

class Prog {
  final Store s;
  Prog(this.s);

  J? get p => s.prog;
  bool get on => s.mil && p?['on'] == true;
  int get level => p?['level'] == 2 ? 2 : 1;
  List<dynamic> get weeks => level == 2 ? Content.I.prog2 : Content.I.prog1;
  String get sex => s.me['sex'] == 'F' ? 'F' : 'H';

  Profile? get track {
    final id = p?['track'] as String?;
    if (id == null || id.isEmpty) return null;
    for (final x in Catalog.I.profiles) {
      if (x.id == id) return x;
    }
    return null;
  }

  List<String> specKinds([Profile? pr]) {
    pr ??= track;
    if (pr == null) return [];
    final ks = <String>{};
    for (final c in pr.crits(s.me['sex'] as String? ?? 'H')) {
      final k = Content.I.specKind[c.k];
      if (k != null) ks.add(k as String);
    }
    if (Content.I.specRuck.contains(pr.id)) ks.add('ruck');
    return [for (final k in ['ruck', 'run8', 'run3', 'swim']) if (ks.contains(k)) k];
  }

  List<List>? spec(int w) {
    final kk = specKinds();
    if (kk.isEmpty) return null;
    final k = kk[w % kk.length];
    final x = math.min(w, 10);
    final l2 = level == 2;
    int li(num a, num b) => jsRound(a + (b - a) * x / 10);
    int l5(num a, num b) => jsRound((a + (b - a) * x / 10) / 5) * 5;
    if (w == 11) {
      return [
        [{'ruck': 'rkt', 'run8': 'c8t', 'run3': 'c3t', 'swim': 'swt'}[k]!]
      ];
    }
    if (w == 7) {
      return [
        {
          'ruck': ['rk', 8, 10],
          'run8': ['tp', 20],
          'run3': ['ivr', 5, 60, 60],
          'swim': ['sw', 400, 2],
        }[k]!
      ];
    }
    if (k == 'ruck') {
      return [
        ['rk', li(l2 ? 8 : 5, 15), li(l2 ? 11 : 8, 15)],
        ['gv', 2, l5(30, 60)],
      ];
    }
    if (k == 'run8') {
      return w < 5
          ? [
              ['tp', l5(l2 ? 25 : 20, l2 ? 40 : 35)]
            ]
          : [
              ['ivr', li(4, 6), l5(180, 300), 120]
            ];
    }
    if (k == 'run3') {
      return [
        ['ivr', li(l2 ? 7 : 6, l2 ? 10 : 8), l5(60, 120), 60]
      ];
    }
    final a = (l2 ? 600 : 400) + ((l2 ? 1200 : 1000) - (l2 ? 600 : 400)) * x / 10;
    return [
      ['sw', jsRound(a / 50) * 50, li(3, 6)]
    ];
  }

  /// Séances de la semaine w : les 3 de base, plus la spécifique si une sélection est suivie.
  List<List<List>> sessionsOfWeek(int w) {
    final base = [
      for (final ss in (weeks[w] as Map)['s'] as List) [for (final it in ss as List) List.from(it as List)]
    ];
    final sp = spec(w);
    return sp == null ? base : [...base, sp];
  }

  List<List> items(int w, int i) => [
        for (final it in sessionsOfWeek(w)[i])
          if ((Content.I.px[it[0]] as Map)['sex'] == null || (Content.I.px[it[0]] as Map)['sex'] == sex) it
      ];

  String key(int w, int i) => '${level == 2 ? 'l2' : ''}w${w + 1}s${i + 1}';

  Map<String, J> done() {
    final m = <String, J>{};
    for (final x in s.sessions) {
      final k = x['prog'];
      if (k is String && !m.containsKey(k)) m[k] = x;
    }
    return m;
  }

  ({int n, int tot, int pc}) progress() {
    final d = done();
    var n = 0, tot = 0;
    for (var w = 0; w < weeks.length; w++) {
      final ss = sessionsOfWeek(w);
      for (var i = 0; i < ss.length; i++) {
        tot++;
        if (d.containsKey(key(w, i))) n++;
      }
    }
    return (n: n, tot: tot, pc: tot == 0 ? 0 : jsRound(n / tot * 100));
  }

  int weekNow() {
    final d = done();
    for (var w = 0; w < weeks.length; w++) {
      final ss = sessionsOfWeek(w);
      for (var i = 0; i < ss.length; i++) {
        if (!d.containsKey(key(w, i))) return w;
      }
    }
    return weeks.length - 1;
  }

  ({int w, int i})? next() {
    final d = done(), w = weekNow();
    final ss = sessionsOfWeek(w);
    for (var i = 0; i < ss.length; i++) {
      if (!d.containsKey(key(w, i))) return (w: w, i: i);
    }
    return null;
  }

  List<String> bilanKeys() {
    final b = ['lucleger', s.me['sex'] == 'F' ? 'poulie' : 'tractions', 'killy'];
    final pr = track;
    if (pr != null) {
      for (final c in pr.crits(s.me['sex'] as String? ?? 'H')) {
        if (Content.I.specKind[c.k] != null && !b.contains(c.k)) b.add(c.k);
      }
    }
    return b;
  }

  String testKey(String k) {
    final pr = track;
    final ks = pr == null ? <String>[] : [for (final c in pr.crits(s.me['sex'] as String? ?? 'H')) c.k];
    if (k == 'c3k') return ks.contains('c2400') ? 'c2400' : 'c3000';
    if (k == 'swim') return ks.contains('nageCCPG') ? 'nageCCPG' : 'nage100';
    return k;
  }

  J? testAt(String k, String from, bool last) {
    final rs = s.tests.where((r) => r['k'] == k && (r['date'] as String).compareTo(from) >= 0).toList()
      ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    if (rs.isEmpty) return null;
    return last ? rs.last : rs.first;
  }

  void start([int? lv]) {
    final g = Catalog.I.profile(s.me['goal'] as String? ?? '');
    final old = p;
    final tr0 = old != null && old['track'] != null ? old['track'] : (specKinds(g).isNotEmpty ? g.id : '');
    s.st['prog'] = <String, dynamic>{
      'on': true,
      'start': isoDate(DateTime.now()),
      'run': ((old?['run'] as num?) ?? 0) + 1,
      'level': lv ?? level,
      'track': tr0,
    };
    final days = ((s.notif['prog'] as Map)['days'] as List);
    if ((tr0 as String).isNotEmpty && days.length < 4 && !days.contains(6)) days.add(6);
    s.save();
  }

  String sessTitle(int w, int i, String lang) =>
      '${lang == 'fr' ? 'Programme' : 'Program'} S${w + 1} · ${tr(Content.I.psn[i], lang)}';

  bool tired() {
    final h = s.coros['h'] as Map?;
    return s.coros['on'] == true &&
        h != null &&
        h['rec'] != null &&
        (h['rec'] as num) < 50 &&
        DateTime.now().millisecondsSinceEpoch - ((h['at'] as num?) ?? 0) < 18 * 3600000;
  }

  static List light(List a) => [
        for (var j = 0; j < a.length; j++)
          a[j] is! num
              ? a[j]
              : (j == 0 && a.length > 1 ? math.max(1, jsRound((a[j] as num) * 2 / 3)) : jsRound((a[j] as num) * .8))
      ];

  /// Séance pré-remplie : mêmes types d'effort additionnés.
  J preset(int w, int i, String lang, {bool lite = false}) {
    final m = <J>[];
    for (final it in items(w, i)) {
      final a = it.sublist(1);
      final e = pxEffort(it[0] as String, lite ? light(a) : a);
      final x = m.where((y) => y['t'] == e['t']).firstOrNull;
      if (x == null) {
        m.add(<String, dynamic>{...e});
        continue;
      }
      e.forEach((f, v) {
        if (f != 't') x[f] = numOf(x[f]) + numOf(v);
      });
    }
    for (final e in m) {
      for (final f in e.keys.toList()) {
        if (e[f] is num) {
          final r = jsRound((e[f] as num) * 10) / 10;
          e[f] = r == r.roundToDouble() ? r.toInt() : r;
        }
      }
    }
    return {
      'title': sessTitle(w, i, lang) + (lite ? (lang == 'fr' ? ' (allégée)' : ' (light)') : ''),
      'efforts': m,
      'prog': key(w, i),
    };
  }

  /// Étapes de course envoyables à la montre (footing, fractionné, navettes, tempo, intervalles).
  List<J>? runSteps(int w, int i, String lang) {
    final its = items(w, i).where((it) => Content.I.runItems.contains(it[0])).toList();
    if (its.isEmpty) return null;
    String lab(String fr, String en) => lang == 'fr' ? fr : en;
    final out = <J>[];
    for (final it in its) {
      final k = it[0] as String;
      final a = [for (final x in it.sublist(1)) x is num ? x.toInt() : 0];
      if (k == 'foot') out.add({'kind': 'work', 'sec': a[0] * 60, 'label': lab('Footing facile', 'Easy run')});
      if (k == 'tp') {
        out.addAll([
          {'kind': 'warmup', 'sec': 600, 'label': lab('Échauffement', 'Warm-up')},
          {'kind': 'work', 'sec': a[0] * 60, 'label': 'Tempo'},
          {'kind': 'cooldown', 'sec': 300, 'label': lab('Retour au calme', 'Cool-down')},
        ]);
      }
      if (k == 'fr' || k == 'nav' || k == 'ivr') {
        out.add({'kind': 'warmup', 'sec': 480, 'label': lab('Échauffement', 'Warm-up')});
        for (var r = 0; r < a[0]; r++) {
          out.add({
            'kind': 'work',
            'sec': a[1],
            'label': lab(k == 'ivr' ? 'Allure course' : 'Rapide', k == 'ivr' ? 'Race pace' : 'Fast')
          });
          if (a.length > 2 && a[2] > 0) {
            out.add({'kind': 'rest', 'sec': a[2], 'label': lab(k == 'ivr' ? 'Trot' : 'Récup', 'Recovery')});
          }
        }
        out.add({'kind': 'cooldown', 'sec': 300, 'label': lab('Retour au calme', 'Cool-down')});
      }
    }
    return out;
  }
}

/// Préréglage du minuteur depuis un exercice du programme.
J? tmFromItem(String kk, List a, String lang) {
  int v(int i) => i < a.length && a[i] is num ? (a[i] as num).toInt() : 0;
  final fr = lang == 'fr';
  final lw = tr((Content.I.px[kk] as Map?)?['n'], lang);
  if (kk == 'fr') return {'mode': 'int', 'n': v(0), 'on': v(1), 'off': v(2)};
  if (kk == 'ivr') return {'mode': 'int', 'n': v(0), 'on': v(1), 'off': v(2), 'lr': fr ? 'Trot' : 'Jog'};
  if (kk == 'nav') {
    return {'mode': 'int', 'n': v(0), 'on': v(1), 'off': v(2), 'lw': fr ? 'Navettes' : 'Shuttles', 'lr': fr ? 'Repos' : 'Rest'};
  }
  if (kk == 'ki' || kk == 'gv' || kk == 'gl') {
    return {'mode': 'hold', 'n': kk == 'gl' ? v(0) * 2 : v(0), 'on': v(1), 'off': 45, 'lw': kk == 'gl' ? (fr ? 'Côté' : 'Side') : lw};
  }
  if (kk == 'll' || kk == 'llf' || kk == 'llx' || kk == 'sim') return {'mode': 'll'};
  return null;
}

/* =========================================================
   Routine pompes
   ========================================================= */

({J? am, J? pm}) rtDone(Store s, String date) {
  J? am, pm;
  for (final x in s.sessions) {
    if (x['date'] != date) continue;
    if (x['routine'] == 'am' && am == null) am = x;
    if (x['routine'] == 'pm' && pm == null) pm = x;
  }
  return (am: am, pm: pm);
}

List<String> rtFullDays(Store s) {
  final by = <String, Set<String>>{};
  for (final x in s.sessions) {
    final r = x['routine'];
    if (r is String) (by[x['date'] as String] ??= {}).add(r);
  }
  return [for (final e in by.entries) if (e.value.contains('am') && e.value.contains('pm')) e.key];
}

int rtStreak(Store s) {
  final full = rtFullDays(s).toSet();
  var d = DateTime.now();
  if (!full.contains(isoDate(d))) d = DateTime(d.year, d.month, d.day - 1);
  var n = 0;
  while (full.contains(isoDate(d))) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

/* =========================================================
   Corps (charge musculaire) et cardio
   ========================================================= */

Map<String, double> muscleLoad(Store s, String mode) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final out = {for (final m in Content.I.mus) m as String: 0.0};
  final days = mode == '72' ? 4 : int.parse(mode);
  for (final x in s.sessions) {
    final t = parseDate(x['date'] as String).millisecondsSinceEpoch + 18 * 3600000;
    final age = math.max(0, (now - t) / 3600000);
    if (age > days * 24) continue;
    final f = mode == '72' ? math.exp(-age / 48) : 1.0;
    final rf = math.max(.6, math.min(1.5, ((x['rpe'] as num?) ?? 6) / 6));
    for (final e in x['efforts'] as List) {
      final m = e as Map;
      final w = Content.I.mw[m['t']] as Map?;
      if (!Catalog.I.fx.containsKey(m['t']) || w == null) continue;
      final v = fxPts(m) * numOf(Content.I.norm[m['t']] ?? 1);
      w.forEach((k, c) => out[k as String] = out[k]! + v * numOf(c) * f * rf);
    }
  }
  return out;
}

double heatT(double v, String mode) {
  final h = [for (final x in Content.I.hth[mode] as List) numOf(x)];
  final a = h[0], b = h[1], c = h[2];
  if (v <= 0) return 0;
  if (v >= c) return 1;
  if (v < a) return .25 * v / a;
  if (v < b) return .25 + .35 * (v - a) / (b - a);
  return .6 + .4 * (v - b) / (c - b);
}

double cardioMin(Map e) {
  final t = e['t'];
  double g(String k) => numOf(e[k]);
  final cm = Content.I.cardioMinK[t];
  if (cm != null) return g('min') != 0 ? g('min') : g('km') * numOf(cm);
  if (['cardio', 'rameur', 'corde', 'combat', 'sportco', 'skifond', 'ski', 'pagaie'].contains(t)) return g('min');
  if (t == 'velo' && g('km') == 0) return g('min');
  if (t == 'course') return g('min') != 0 ? g('min') : g('km') * 6;
  if (t == 'ruck') return g('min') != 0 ? g('min') : g('km') * 11;
  if (t == 'velo') return g('km') * 3;
  if (t == 'natation') return g('m') / 100 * 2.5;
  return 0;
}

class CardioStats {
  final double? ratio;
  final List<({String w, int m})> weeks;
  final int avg, cur;
  final String zone;
  CardioStats(this.ratio, this.weeks, this.avg, this.cur, this.zone);
}

CardioStats cardioStats(Store s) {
  final now = DateTime.now();
  final d0 = isoDate(now);
  String back(int n) => isoDate(DateTime(now.year, now.month, now.day - n));
  final a7 = back(6), c35 = back(34);
  double acute = 0, chronic = 0;
  final wk = <String, double>{};
  for (final x in s.sessions) {
    final mins = (x['efforts'] as List).fold<double>(0, (a, e) => a + cardioMin(e as Map));
    if (mins == 0) continue;
    final load = mins * ((x['rpe'] as num?) ?? 6);
    final d = x['date'] as String;
    if (d.compareTo(a7) >= 0 && d.compareTo(d0) <= 0) {
      acute += load;
    } else if (d.compareTo(c35) >= 0 && d.compareTo(a7) < 0) {
      chronic += load;
    }
    final w = isoWeek(parseDate(d));
    wk[w] = (wk[w] ?? 0) + mins;
  }
  chronic /= 4;
  final ratio = chronic > 0 ? acute / chronic : null;
  final weeks = [
    for (var i = 0; i < 8; i++)
      () {
        final w = isoWeek(DateTime(now.year, now.month, now.day - 7 * (7 - i)));
        return (w: w, m: jsRound(wk[w] ?? 0));
      }()
  ];
  final avg = jsRound(weeks.take(7).fold<int>(0, (a, x) => a + x.m) / 7);
  final zone = ratio == null
      ? 'NA'
      : ratio < .8
          ? 'Low'
          : ratio <= 1.3
              ? 'Ok'
              : ratio <= 1.5
                  ? 'Warn'
                  : 'High';
  return CardioStats(ratio, weeks, avg, weeks[7].m, zone);
}

/* =========================================================
   Ruck Me : banque fictive, défis de la semaine
   ========================================================= */

class ChalR {
  final J c;
  final double v;
  final bool done;
  final String d;
  ChalR(this.c, this.v, this.done, this.d);
}

double _chalVal(Store s, String id, List<J> ss, List<String> ds, Map<String, double> per) {
  double sumE(bool Function(Map) f, String k) {
    double a = 0;
    for (final x in ss) {
      for (final e in x['efforts'] as List) {
        if (f(e as Map)) a += numOf(e[k]);
      }
    }
    return a;
  }

  switch (id) {
    case 'pu':
      return sumE((e) => e['t'] == 'pompes', 'reps');
    case 'se':
      return ss.length.toDouble();
    case 'km':
      return jsRound(sumE((e) => ['ruck', 'course', 'trail', 'marche', 'rando'].contains(e['t']), 'km') * 10) / 10;
    case 'rt':
      return ds.where((d) {
        final r = rtDone(s, d);
        return r.am != null && r.pm != null;
      }).length.toDouble();
    case 'pg':
      return ss.where((x) => x['prog'] != null).length.toDouble();
    case 'pl':
      return jsRound(sumE((e) => e['t'] == 'gainage', 's') / 60).toDouble();
    case 'pt':
      return jsRound(ss.fold<double>(0, (a, x) => a + (per[x['id']] ?? 0))).toDouble();
  }
  return 0;
}

List<ChalR> chalWeek(Store s, String wk, Map<String, double> per) {
  final n = int.parse(wk.split('-W')[1]) + int.parse(wk.substring(0, 4)) * 53;
  final all = Content.I.chal;
  final pick = <J>[];
  for (var k = 0; pick.length < 3; k++) {
    final c = all[(n * 7 + k * 3) % all.length] as J;
    if (!pick.contains(c)) pick.add(c);
  }
  final ss = s.sessions.where((x) => isoWeek(parseDate(x['date'] as String)) == wk).toList();
  final ds = {for (final x in ss) x['date'] as String}.toList();
  return [
    for (final c in pick)
      () {
        final v = _chalVal(s, c['id'] as String, ss, ds, per);
        final done = v >= numOf(c['g']);
        final dates = [for (final x in ss) x['date'] as String]..sort();
        return ChalR(c, v, done, done && dates.isNotEmpty ? dates.last : '');
      }()
  ];
}

String chalName(J c, String lang) => tr(c['n'], lang).replaceAll('{g}', fmtN(numOf(c['g']), lang));

class WalletState {
  final List<J> e;
  final double earned, bal, sav;
  final int done, card, mood;
  final J? next;
  final double left, pct;
  final bool prem;
  WalletState(this.e, this.earned, this.bal, this.sav, this.done, this.next, this.left, this.pct, this.card, this.mood,
      this.prem);
}

class Wallet {
  final Store s;
  Wallet(this.s);
  J get w => s.wallet;

  void init(String lang) {
    if (w['perks'] == null) {
      w['perks'] = [for (final p in Content.I.defPerks) <String, dynamic>{...(p as Map), 'id': uid()}];
    }
    for (final k in w['perks'] as List) {
      (k as Map)['e'] ??= '🎁';
      k['tier'] ??= 0;
    }
    w['miles'] ??= [for (final m in Content.I.miles) <String, dynamic>{...(m as Map)}];
    final goals = (w['goals'] as List?) ?? [];
    if (goals.isNotEmpty) {
      final sum = goals.fold<double>(0, (a, g) => a + numOf((g as Map)['s']));
      if (sum != 0) {
        (w['mv'] as List).add(<String, dynamic>{
          'id': uid(),
          'd': isoDate(DateTime.now()),
          'l': I18n(lang).t('rmMovedTo'),
          'a': 0,
          'sv': sum,
          'k': 'g'
        });
      }
      w['goals'] = [];
    }
    w['prem'] ??= false;
    w['lastDone'] ??= -1;
  }

  List<J> ledger(String lang, DateTime now) {
    final i = I18n(lang);
    final (per, weeks) = scoreAll(s.sessions);
    final e = <J>[];
    for (final x in s.sessions) {
      e.add({'d': x['date'], 'l': (x['title'] as String?)?.isNotEmpty == true ? x['title'] : i.t('eSession'), 'a': jsRound(per[x['id']] ?? 0), 'k': 's', 'c': catOf(x)});
      if (x['advent'] != null) {
        e.add({'d': x['date'], 'l': i.t('eAdvent', {'n': '${x['advent']}'.split('-')[1]}), 'a': 100, 'k': 'a'});
      }
    }
    weeks.forEach((wk, o) {
      if (o.bonus != 0) {
        e.add({'d': o.first, 'l': i.t('eBonus', {'w': int.parse(wk.split('-W')[1])}), 'a': jsRound(o.bonus), 'k': 'w'});
      }
    });
    final byK = <String, double>{};
    final ts = [...s.tests]..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    for (final r in ts) {
      final d = Catalog.I.tests[r['k']];
      if (d == null) continue;
      final v = numOf(r['v']);
      final b = byK[r['k']];
      if (b != null && (d.up ? v > b : v < b)) {
        e.add({'d': r['date'], 'l': i.t('eRecord', {'n': tr(d.name, lang)}), 'a': 250, 'k': 'r'});
      }
      if (b == null || (d.up ? v > b : v < b)) byK[r['k'] as String] = v;
    }
    for (final d in rtFullDays(s)) {
      e.add({'d': d, 'l': i.t('eRoutine'), 'a': 50, 'k': 't'});
    }
    final wks = {for (final x in s.sessions) isoWeek(parseDate(x['date'] as String))};
    for (final wk in wks) {
      for (final r in chalWeek(s, wk, per)) {
        if (r.done) {
          e.add({'d': r.d, 'l': (lang == 'fr' ? 'Défi : ' : 'Challenge: ') + chalName(r.c, lang), 'a': 200, 'k': 'c'});
        }
      }
    }
    for (final b in badgeList(s.st, s.me['sex'] as String? ?? 'H', now)) {
      if (b.on) e.add({'d': '', 'l': i.t('eBadge', {'n': tr(b.name, lang)}), 'a': 500, 'k': 'b'});
    }
    for (final m in w['mv'] as List) {
      final x = m as Map;
      e.add({'d': x['d'], 'l': x['l'], 'a': numOf(x['a']), 'sv': numOf(x['sv']), 'k': x['k'], 'id': x['id'], 'e': x['e']});
    }
    return e;
  }

  WalletState state(String lang, [DateTime? now]) {
    init(lang);
    final e = ledger(lang, now ?? DateTime.now());
    final earned = e.where((x) => x['id'] == null).fold<double>(0, (a, x) => a + numOf(x['a']));
    final bal = e.fold<double>(0, (a, x) => a + numOf(x['a']));
    final sav = math.max(0.0, e.fold<double>(0, (a, x) => a + numOf(x['sv'])));
    final miles = w['miles'] as List;
    var done = 0;
    for (final m in miles) {
      if (sav >= numOf((m as Map)['a'])) done++;
    }
    final next = done < miles.length ? miles[done] as J : null;
    final pr = Content.I.prem;
    final prem = sav >= numOf(pr['on']) ? true : (sav < numOf(pr['keep']) ? false : w['prem'] == true);
    if (prem != w['prem']) {
      w['prem'] = prem;
    }
    final card = done >= 2 ? math.min(4, done) : (prem ? 1 : 0);
    final mood = done >= 4 ? 5 : (done >= 1 ? done + 1 : (prem ? 1 : 0));
    final pct = next != null ? math.max(0.0, math.min(100.0, sav / numOf(next['a']) * 100)) : 100.0;
    return WalletState(e, earned, bal, sav, done, next, next != null ? numOf(next['a']) - sav : 0.0, pct, card, mood, prem);
  }

  String money(num n) {
    final c = w['cur'] == '€' ? '€' : r'$';
    final v = fmtN(n.abs(), s.lang);
    return (n < 0 ? '−' : '') + (c == r'$' ? '\$$v' : '$v €');
  }

  String cardName(int i) {
    final l = (Content.I.cardn[s.lang] ?? Content.I.cardn['fr']) as List;
    return l[i] as String;
  }
}

/* =========================================================
   Classement par code (sans serveur)
   ========================================================= */

String rankHash(String str) {
  var h = 2166136261;
  for (final r in str.runes) {
    final c = r > 0xFFFF ? ((r - 0x10000) >> 10) + 0xD800 : r;
    h ^= c;
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h.toRadixString(36);
}

num _int(num v) => v == v.roundToDouble() ? v.toInt() : v;

J myObj(Store s) {
  final now = DateTime.now();
  final t0 = totals(s.sessions, now);
  final ys = sums(s.sessions, (x) => (x['date'] as String).startsWith('${t0.y}-'));
  if ((s.me['id'] as String? ?? '').isEmpty) {
    s.me['id'] = uid();
    s.save();
  }
  return {
    'n': (s.me['name'] as String?)?.isNotEmpty == true ? s.me['name'] : (s.lang == 'fr' ? 'Moi' : 'Me'),
    'id': s.me['id'],
    'u': isoDate(now),
    'y': t0.y,
    'ys': t0.year,
    'wk': t0.wk,
    'ws': t0.week,
    'mo': t0.mo,
    'ms': t0.month,
    'km': jsRound(ys.km),
    'pu': _int(ys.pu),
    'tr': _int(ys.tr),
    'sk': streak(s.sessions, now),
    'bd': badgeList(s.st, s.me['sex'] as String? ?? 'H', now).where((b) => b.on).length,
  };
}

String myCode(Store s) {
  final j = jsonEncode(myObj(s));
  return 'R365.${base64Url.encode(utf8.encode(j)).replaceAll('=', '')}.${rankHash(j)}';
}

/// Lit le code d'un ami ; lève une erreur lisible si le code est faux.
J readCode(String c, I18n i) {
  c = c.trim().replaceAll(RegExp(r'\s+'), '');
  final m = RegExp(r'R365\.([A-Za-z0-9_-]+)\.([a-z0-9]+)').firstMatch(c);
  if (m == null) throw i.t('badCode');
  String j;
  try {
    var b = m.group(1)!;
    while (b.length % 4 != 0) {
      b += '=';
    }
    j = utf8.decode(base64Url.decode(b));
  } catch (_) {
    throw i.t('badCode');
  }
  if (rankHash(j) != m.group(2)) throw i.t('brokenCode');
  final o = jsonDecode(j);
  if (o is! Map || o['n'] is! String || o['id'] is! String || o['ys'] is! num) throw i.t('badCode');
  final r = Map<String, dynamic>.from(o);
  r['wk'] = '${r['wk'] ?? ''}'.replaceAll('-S', '-W');
  final n = r['n'] as String;
  r['n'] = n.length > 24 ? n.substring(0, 24) : n;
  return r;
}

/* =========================================================
   Notifications (plan pour Reminders.java) et widget
   ========================================================= */

(int, int) hmOf(dynamic v) {
  final p = '${v ?? ''}'.split(':');
  final h = p.isNotEmpty ? int.tryParse(p[0]) : null;
  final m = p.length > 1 ? int.tryParse(p[1]) : null;
  return (h ?? 18, m ?? 0);
}

int dayMask(List? a) => (a ?? []).fold<int>(0, (m, d) => m | (1 << (d as num).toInt()));

/// Jours avec au moins une séance dans la semaine (la routine pompes compte comme un jour, pas comme 2 séances).
int weekDays(Store s, [DateTime? d]) {
  final wk = isoWeek(d ?? DateTime.now());
  return {for (final x in s.sessions) if (isoWeek(parseDate(x['date'] as String)) == wk) x['date']}.length;
}

int dayGoal(Store s) => ((s.st['dayGoal'] as num?) ?? 5).toInt().clamp(1, 7);

int weekCount(Store s, [DateTime? d]) {
  final wk = isoWeek(d ?? DateTime.now());
  return s.sessions.where((x) => isoWeek(parseDate(x['date'] as String)) == wk).length;
}

List<J> notifPlan(Store s) {
  final i = I18n(s.lang);
  final p = <J>[], r = s.routine, n = s.notif, rem = s.m('rem');
  if (rem['on'] == true) {
    p.add({'id': 'daily', 'rc': 1, 'h': rem['h'], 'm': rem['m'], 'days': 127, 'ch': 'rappels', 'title': i.t('remTitle'), 'body': i.t('remBody'), 'skip': 'active', 'go': 'home'});
  }
  if (r['on'] == true && r['rem'] == true) {
    for (final (sl, rc) in [('am', 2), ('pm', 3)]) {
      final (h, m) = hmOf(r[sl]);
      p.add({
        'id': 'rt_$sl',
        'rc': rc,
        'h': h,
        'm': m,
        'days': 127,
        'ch': 'routine',
        'title': i.t(sl == 'am' ? 'rtNotifAm' : 'rtNotifPm', {'n': r['n']}),
        'body': i.t('rtNotifBody'),
        'skip': sl,
        'go': 'home'
      });
    }
  }
  final pg = Prog(s);
  final pln = Plan(s);
  final nx = pg.on && !pln.on ? pg.next() : null;
  final np = n['prog'] as Map;
  final px = pln.on && !pln.paused ? pln.nextSession() : null;
  if (np['on'] == true && px != null) {
    final (h, m) = hmOf(np['t']);
    final fr = s.lang == 'fr';
    p.add({
      'id': 'prog',
      'rc': 4,
      'h': h,
      'm': m,
      'days': dayMask([for (final d in pln.days) d % 7]),
      'ch': 'prog',
      'title': fr ? 'Séance du plan' : 'Plan session',
      'body': '${px.title(s.lang)} · J-${daysBetween(DateTime.now(), pln.target)}${fr ? '. Pas le temps ? Ouvre la séance › Contre-temps.' : '. No time? Open it › Setback.'}',
      'skip': 'prog',
      'go': 'prog'
    });
  }
  if (np['on'] == true && nx != null) {
    final (h, m) = hmOf(np['t']);
    final b = (pg.weeks[nx.w] as Map)['b'];
    p.add({
      'id': 'prog',
      'rc': 4,
      'h': h,
      'm': m,
      'days': dayMask(np['days'] as List?),
      'ch': 'prog',
      'title': i.t('nProgT'),
      'body': i.t('nProgB', {'w': nx.w + 1, 'i': nx.i + 1, 'n': tr(Content.I.psn[nx.i], s.lang)}) + (b != null ? i.t('nBilan') : ''),
      'skip': 'prog',
      'go': 'prog'
    });
  }
  final na = n['advent'] as Map?;
  if (na != null && na['on'] == true && s.f('advent')) {
    final (h, m) = hmOf(na['t']);
    p.add({
      'id': 'advent',
      'rc': 6,
      'h': h,
      'm': m,
      'days': 127,
      'ch': 'avent',
      'month': 12,
      'dmax': 24,
      'title': i.fe("Défi de l'Avent", 'Advent challenge'),
      'body': i.fe("Ta porte du jour t'attend dans Ruck 365.", "Today's door is waiting in Ruck 365."),
      'skip': 'advent',
      'go': 'advent'
    });
  }
  final nw = n['week'] as Map;
  if (nw['on'] == true) {
    final (h, m) = hmOf(nw['t']);
    p.add({
      'id': 'week',
      'rc': 5,
      'h': h,
      'm': m,
      'days': 1 << ((nw['day'] as num?) ?? 6).toInt(),
      'ch': 'week',
      'title': i.t('nWeekT'),
      'body': i.fe("Il te manque des jours d'entraînement pour atteindre tes ${dayGoal(s)} jours cette semaine.",
          'You still need training days to hit your ${dayGoal(s)} days this week.'),
      'skip': 'week',
      'go': 'home'
    });
  }
  return p;
}

J notifState(Store s) {
  final now = DateTime.now();
  final d = isoDate(now);
  final r = rtDone(s, d);
  return {
    'date': d,
    'active': s.sessions.any((x) => x['date'] == d),
    'am': r.am != null,
    'pm': r.pm != null,
    'prog': s.sessions.any((x) => x['date'] == d && x['prog'] != null),
    'week': isoWeek(now),
    'weekOk': weekDays(s) >= dayGoal(s),
    'advent': (s.advent['done'] as Map).containsKey('${now.year}-${now.day}') || now.month != 12,
  };
}

J widgetData(Store s) {
  final now = DateTime.now();
  final d = isoDate(now);
  final r = rtDone(s, d);
  final t0 = totals(s.sessions, now);
  final pg = Prog(s);
  final nx = pg.on ? pg.next() : null;
  final acc = Catalog.I.accents.firstWhere((a) => a.id == s.st['accent'], orElse: () => Catalog.I.accents.first);
  final i = I18n(s.lang);
  final w = <String, dynamic>{
    'accent': '#${(acc.dark & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
    'date': d,
    'am': r.am != null,
    'pm': r.pm != null,
    'n': s.routine['n'],
    'week': '${weekDays(s)}/${dayGoal(s)} ${i.fe('j', 'd')} · ${fmtN(t0.week, s.lang)} ${i.t('pts')}',
    'next': nx != null ? '${i.fe('Prochaine', 'Next')} : S${nx.w + 1} · ${tr(Content.I.psn[nx.i], s.lang)}' : '',
  };
  if (s.routine['on'] != true) w['am'] = w['pm'] = true;
  return w;
}


/* =========================================================
   Défi de l'Avent : la porte compte ce qui a déjà été fait ce jour-là
   ========================================================= */

/// Objectif d'une porte : km de ruck, pompes, tractions (élastique ou strictes), tractions strictes.
Map<String, num> adventTarget(int n) {
  final r = Content.I.r24[n - 1] as Map;
  final ad = Content.I.ad[n - 1] as List;
  final v = (r['v'] as Map?) ?? (ad.length > 3 ? ad[3] as Map : const {});
  return {for (final e in v.entries) '${e.key}': e.value as num};
}

/// Ce qui a été fait le jour donné (hors séances créées par une porte).
Map<String, num> adventDoneOn(Store s, String date) {
  double km = 0, p = 0, t = 0, st = 0;
  for (final x in s.sessions) {
    if (x['date'] != date || (x['advent'] != null && x['adventLink'] != true)) continue;
    for (final e in x['efforts'] as List) {
      final m = e as Map;
      if (m['t'] == 'ruck') km += numOf(m['km']);
      if (m['t'] == 'pompes') p += numOf(m['reps']);
      if (m['t'] == 'tractions') {
        t += numOf(m['reps']);
        st += numOf(m['reps']);
      }
      if (m['t'] == 'elastique') t += numOf(m['reps']);
    }
  }
  return {'km': km, 'p': p, 't': t, 's': st};
}

/// Ce qu'il reste à faire pour la porte (0 partout = porte remplie par les séances du jour).
Map<String, num> adventLeft(Store s, int n, String date) {
  final tg = adventTarget(n), dn = adventDoneOn(s, date);
  return {for (final e in tg.entries) e.key: math.max(0, e.value - (dn[e.key] ?? 0))};
}

/// Séance du jour la plus riche en points (celle à laquelle on rattache la porte).
J? adventBestSession(Store s, String date) {
  final (per, _) = scoreAll(s.sessions);
  J? best;
  for (final x in s.sessions) {
    if (x['date'] != date || x['advent'] != null) continue;
    if (best == null || (per[x['id']] ?? 0) > (per[best['id']] ?? 0)) best = x;
  }
  return best;
}

/// Rattache la porte à une séance existante (pas de nouvelle séance).
void adventLink(Store s, int n, J x) {
  final key = '${DateTime.now().year}-$n';
  x['advent'] = key;
  x['adventLink'] = true;
  (s.advent['done'] as Map)[key] = x['id'];
}

/// Valide toute seule les portes de décembre déjà remplies par les séances du jour.
List<int> adventAuto(Store s, [DateTime? now]) {
  final d = now ?? DateTime.now();
  if (d.month != 12) return [];
  final done = s.advent['done'] as Map;
  final out = <int>[];
  for (var n = 1; n <= math.min(24, d.day); n++) {
    final key = '${d.year}-$n';
    final r = Content.I.r24[n - 1] as Map;
    if (done.containsKey(key) || r['test'] == 1) continue;
    final tg = adventTarget(n);
    if (tg.isEmpty) continue;
    final date = isoDate(DateTime(d.year, 12, n));
    if (adventLeft(s, n, date).values.every((v) => v <= 0)) {
      final x = adventBestSession(s, date);
      if (x != null) {
        adventLink(s, n, x);
        out.add(n);
      }
    }
  }
  return out;
}
