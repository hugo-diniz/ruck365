/// Calculs : score, séries, records, niveau « Prêt ? » et médailles.
/// Copie fidèle de la v2 ; vérifiée par test/parity_test.dart.
library;

import 'dart:math' as math;

import 'catalog.dart';
import 'fmt.dart';

const dailyCap = 300.0, weekBonus = .10, weekMin = 3;

class Totals {
  final int year, month, week;
  final String wk, mo;
  final int y;
  final Map<String, double> per;
  final Map<String, WeekAgg> weeks;
  Totals(this.year, this.month, this.week, this.wk, this.mo, this.y, this.per, this.weeks);
}

class WeekAgg {
  int n = 0;
  double p = 0, bonus = 0;
  String first;
  WeekAgg(this.first);
}

int _cmpDate(Map a, Map b) => (a['date'] as String).compareTo(b['date'] as String);

/// Points par séance (plafond de 300 pts par type et par jour, moitié au-delà) et bonus de semaine.
(Map<String, double>, Map<String, WeekAgg>) scoreAll(List<Map<String, dynamic>> sessions) {
  final used = <String, double>{}, per = <String, double>{};
  final sorted = [...sessions]..sort(_cmpDate);
  for (final s in sorted) {
    double tot = 0;
    for (final e in (s['efforts'] as List)) {
      final m = e as Map;
      if (!Catalog.I.fx.containsKey(m['t'])) continue;
      final raw = fxPts(m);
      final k = '${s['date']}${m['t']}';
      final u = used[k] ?? 0;
      final full = math.max(0.0, math.min(raw, dailyCap - u));
      used[k] = u + raw;
      tot += full + (raw - full) / 2;
    }
    per[s['id'] as String] = tot;
  }
  final weeks = <String, WeekAgg>{};
  for (final s in sorted) {
    final w = isoWeek(parseDate(s['date'] as String));
    final o = weeks.putIfAbsent(w, () => WeekAgg(s['date'] as String));
    o.n++;
    o.p += per[s['id']]!;
  }
  for (final o in weeks.values) {
    o.bonus = o.n >= weekMin ? o.p * weekBonus : 0;
  }
  return (per, weeks);
}

Totals totals(List<Map<String, dynamic>> sessions, DateTime now) {
  final y = now.year, wk = isoWeek(now), mo = '$y-${pad2(now.month)}';
  final (per, weeks) = scoreAll(sessions);
  double year = 0, month = 0, week = 0;
  for (final s in sessions) {
    final p = per[s['id']] ?? 0;
    final d = s['date'] as String;
    if (d.startsWith('$y-')) year += p;
    if (d.startsWith(mo)) month += p;
    if (isoWeek(parseDate(d)) == wk) week += p;
  }
  weeks.forEach((w, o) {
    if (o.first.startsWith('$y-')) year += o.bonus;
    if (o.first.startsWith(mo)) month += o.bonus;
    if (w == wk) week += o.bonus;
  });
  return Totals(jsRound(year), jsRound(month), jsRound(week), wk, mo, y, per, weeks);
}

int streak(List<Map<String, dynamic>> sessions, DateTime now) {
  final set = {for (final s in sessions) isoWeek(parseDate(s['date'] as String))};
  var n = 0;
  var d = DateTime(now.year, now.month, now.day, 12);
  if (!set.contains(isoWeek(d))) d = d.subtract(const Duration(days: 7));
  while (set.contains(isoWeek(d))) {
    n++;
    d = DateTime(d.year, d.month, d.day - 7, 12);
  }
  return n;
}

class Sums {
  double km = 0, pu = 0, tr = 0;
  int n = 0;
}

Sums sums(List<Map<String, dynamic>> sessions, [bool Function(Map<String, dynamic>)? f]) {
  final r = Sums();
  for (final s in sessions) {
    if (f != null && !f(s)) continue;
    r.n++;
    for (final e in s['efforts'] as List) {
      final m = e as Map;
      if (m['t'] == 'ruck') r.km += numOf(m['km']);
      if (m['t'] == 'pompes') r.pu += numOf(m['reps']);
      if (m['t'] == 'tractions' || m['t'] == 'elastique') r.tr += numOf(m['reps']);
    }
  }
  return r;
}

/// Meilleur résultat des 12 derniers mois.
Map<String, dynamic>? best(List<Map<String, dynamic>> tests, String k, DateTime now) {
  final d = Catalog.I.tests[k]!;
  final cut = isoDate(now.subtract(const Duration(days: 365)));
  Map<String, dynamic>? b;
  for (final r in tests) {
    if (r['k'] != k || (r['date'] as String).compareTo(cut) < 0) continue;
    final v = numOf(r['v']);
    if (b == null || (d.up ? v > numOf(b['v']) : v < numOf(b['v']))) b = r;
  }
  return b;
}

String catOf(Map s) {
  final by = <String, double>{};
  for (final e in s['efforts'] as List) {
    final m = e as Map;
    final c = Catalog.I.cat[m['t']] ?? 'other';
    by[c] = (by[c] ?? 0) + (Catalog.I.fx.containsKey(m['t']) ? fxPts(m) : 0);
  }
  var b = 'other';
  double mx = -1;
  by.forEach((c, v) {
    if (v > mx) {
      mx = v;
      b = c;
    }
  });
  return b;
}

class CritEval {
  final Crit c;
  final Map<String, dynamic>? b;
  final double? v;
  final int? lvl; // null non testé, -1 sous le minimum, 0 minimum, 1 bon, 2 très bon
  final double pc;
  final double? gap;
  CritEval(this.c, this.b, this.v, this.lvl, this.pc, this.gap);
}

CritEval evalCrit(Crit c, List<Map<String, dynamic>> tests, DateTime now) {
  final d = Catalog.I.tests[c.k]!;
  final b = best(tests, c.k, now);
  final double? v = b == null ? null : numOf(b['v']);
  bool meets(double? x) => v != null && (x == null || (d.up ? v >= x : v <= x));
  int? lvl = v == null ? null : -1;
  for (var i = 0; i < 3; i++) {
    if (meets(c.th[i])) {
      lvl = i;
    } else {
      break;
    }
  }
  double pc = 0;
  if (v != null) {
    final th = [for (var i = 0; i < 3; i++) c.th[i] ?? (i == 0 ? v : null)];
    const stops = [60.0, 80.0, 100.0];
    if (lvl == 2) {
      pc = 100;
    } else if (lvl == -1) {
      final m = th[0]!;
      pc = math.max(0.0, math.min(59.0, d.up ? 60 * v / m : 60 * m / v));
    } else {
      final l = lvl!;
      final a = th[l]!, z = th[l + 1]!;
      final f = d.up ? (v - a) / (z - a) : (a - v) / (a - z);
      pc = stops[l] + (stops[l + 1] - stops[l]) * math.max(0.0, math.min(1.0, f));
    }
  }
  double? gap;
  final l2 = lvl;
  if (v != null && l2 != null && l2 < 2) {
    final target = c.th[l2 + 1];
    if (target != null) gap = d.up ? target - v : v - target;
  }
  return CritEval(c, b, v, lvl, pc, gap);
}

class Readiness {
  final Profile p;
  final List<CritEval> crit;
  final int pc;
  final bool ok;
  final int lvl;
  final int tested;
  final int below;
  final CritEval? pr;
  Readiness(this.p, this.crit, this.pc, this.ok, this.lvl, this.tested, this.below, this.pr);
  bool get complete => tested == crit.length;
}

Readiness readiness(Profile p, String sex, List<Map<String, dynamic>> tests, DateTime now) {
  final crit = [for (final c in p.crits(sex)) evalCrit(c, tests, now)];
  final tested = crit.where((c) => c.v != null).length;
  final pc = jsRound(crit.fold<double>(0, (a, c) => a + c.pc) / crit.length);
  var ok = false;
  var lvl = -1;
  if (tested == crit.length && crit.every((c) => c.lvl! >= 0)) {
    lvl = crit.map((c) => c.lvl!).reduce(math.min);
    ok = true;
  }
  final below = crit.where((c) => c.lvl == -1).length;
  CritEval? pr;
  for (final c in crit) {
    if (c.v == null) {
      pr = c;
      break;
    }
  }
  if (pr == null) {
    // premier critère au plus bas pourcentage (comme un tri stable)
    for (final c in crit) {
      if (c.lvl! < 2 && (pr == null || c.pc < pr.pc)) pr = c;
    }
  }
  return Readiness(p, crit, pc, ok, lvl, tested, below, pr);
}

class BadgeInfo {
  final String id, fam, lab;
  final dynamic name;
  final bool on;
  final double v, g;
  BadgeInfo(this.id, this.name, this.on, this.v, this.g, this.fam, this.lab);
}

List<BadgeInfo> badgeList(Map<String, dynamic> st, String sex, DateTime now) {
  final ss = [for (final s in st['sessions'] as List) (s as Map).cast<String, dynamic>()];
  final ts = [for (final s in st['tests'] as List) (s as Map).cast<String, dynamic>()];
  final a = sums(ss), sk = streak(ss, now);
  final nAd = ((st['advent'] as Map?)?['done'] as Map?)?.length ?? 0;
  final rdy = Catalog.I.profiles.any((p) => readiness(p, sex, ts, now).ok);
  BadgeInfo b(String id, dynamic n, num v, num g, String fam, String lab) =>
      BadgeInfo(id, n, v >= g, math.min(v, g).toDouble(), g.toDouble(), fam, lab);
  Map<String, String> m(String fr, String en) => {'fr': fr, 'en': en};
  return [
    b('1', m('Première séance', 'First session'), a.n, 1, 's', '1'),
    b('10', m('10 séances', '10 sessions'), a.n, 10, 's', '10'),
    b('50', m('50 séances', '50 sessions'), a.n, 50, 's', '50'),
    b('100', m('100 séances', '100 sessions'), a.n, 100, 's', '100'),
    b('50k', m('50 km de ruck', '50 km rucked'), a.km, 50, 'r', '50'),
    b('250k', m('250 km de ruck', '250 km rucked'), a.km, 250, 'r', '250'),
    b('1Mk', m('1 000 km de ruck', '1,000 km rucked'), a.km, 1000, 'r', '1K'),
    b('1Kp', m('1 000 pompes', '1,000 push-ups'), a.pu, 1000, 'p', '1K'),
    b('10K', m('10 000 pompes', '10,000 push-ups'), a.pu, 10000, 'p', '10K'),
    b('500', m('500 tractions', '500 pull-ups'), a.tr, 500, 't', '500'),
    b('4S', m("4 semaines d'affilée", '4-week streak'), sk, 4, 'w', '4'),
    b('12S', m("12 semaines d'affilée", '12-week streak'), sk, 12, 'w', '12'),
    b('52S', m('Une année sans trou', '52-week streak'), sk, 52, 'w', '52'),
    b('24', m('Avent complet', 'Full Advent'), nAd, 24, 'a', '24'),
    b('OK', m('Prêt pour un objectif', 'Ready for a goal'), rdy ? 1 : 0, 1, 'o', '✓'),
    b('T5', m('5 tests enregistrés', '5 tests logged'), ts.length, 5, 'x', '5'),
  ];
}
