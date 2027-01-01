/// Plan d'entraînement jusqu'à une date d'objectif (tests de sélection), construit sur le
/// programme 12 semaines (mêmes exercices, mêmes séances, mêmes bilans), étiré ou resserré
/// selon le temps disponible, et géré de façon agile (report, version courte, semaine chargée,
/// déplacement, pause maladie et reprise progressive, rattrapage, validation automatique).
library;

import 'dart:math' as math;

import 'catalog.dart';
import 'content.dart';
import 'features.dart';
import 'fmt.dart';
import 'i18n.dart';
import 'store.dart';

/* ---------------- dates ---------------- */

DateTime day0(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime mondayOf(DateTime d) => day0(d).subtract(Duration(days: d.weekday - 1));
int daysBetween(DateTime a, DateTime b) => day0(b).difference(day0(a)).inHours ~/ 24;

/* ---------------- semaines modèles ---------------- */

/// Une semaine du programme 12 semaines : niveau, numéro (0..11), et un coefficient de progression
/// pour les cycles répétés.
class Tpl {
  final int lv, w;
  final double bump;
  const Tpl(this.lv, this.w, [this.bump = 1]);
  Map get week => ((lv == 2 ? Content.I.prog2 : Content.I.prog1)[w]) as Map;
  String? get bilan => week['b'] as String?;
}

/// Enchaînement des semaines modèles selon le niveau de départ :
/// débutant = niveau 1 (semaines 1 à 11) puis niveau 2 (1 à 12) ;
/// intermédiaire = niveau 2, puis un second cycle niveau 2 un peu plus chargé.
List<Tpl> tplSeq(int level, int weeksAvail) {
  final out = <Tpl>[];
  if (level == 1) {
    for (var w = 0; w <= 10; w++) {
      out.add(Tpl(1, w));
    }
    for (var w = 0; w <= 10; w++) {
      out.add(Tpl(2, w));
    }
  } else {
    for (var w = 0; w <= 10; w++) {
      out.add(Tpl(2, w));
    }
    for (var w = 1; w <= 10; w++) {
      out.add(Tpl(2, w, 1.1));
    }
  }
  // très long délai : un cycle de plus, encore un peu plus chargé
  if (weeksAvail > out.length * 1.5) {
    for (var w = 1; w <= 10; w++) {
      out.add(Tpl(2, w, 1.2));
    }
  }
  return out;
}

/* ---------------- séances ---------------- */

/// Créneaux d'une semaine : 3 séances de base, la spécifique (selon le poste), puis des compléments.
const slotNames = {
  's1': ('Jambes et cardio', 'Legs and cardio'),
  's2': ('Haut du corps', 'Upper body'),
  's3': ('Fractionné et navettes', 'Intervals and shuttles'),
  'sp': ('Spécifique sélection', 'Selection-specific'),
  'xf': ('Footing facile', 'Easy run'),
  'xr': ('Ruck', 'Ruck'),
  'xm': ('Mobilité et gainage', 'Mobility and core'),
  'tp': ('Affûtage', 'Taper'),
  'tj': ('Réveil musculaire', 'Activation'),
};

class PSess {
  final String key, slot;
  final int week;
  final List<List> items;
  final bool keyS; // séance clé (gardée en priorité)
  DateTime date; // jour prévu
  String state = 'todo'; // todo, done, skipped, missed, paused, today
  J? log; // séance du journal qui la valide
  bool carried = false, short = false, light = false;
  PSess(this.key, this.slot, this.week, this.items, this.keyS, this.date);

  /// Nature : course, ruck, natation (validables automatiquement) ou renfo.
  String get cat {
    final ks = items.map((x) => x[0] as String).toSet();
    if (slot == 'xr' || ks.contains('rk') || ks.contains('rkt')) return 'ruck';
    if (ks.contains('sw') || ks.contains('swt')) return 'swim';
    if (slot == 's3' || slot == 'xf' || (slot == 'sp' && ks.every((k) => Content.I.runItems.contains(k) || k == 'c8t' || k == 'c3t'))) return 'run';
    return 'str';
  }

  String title(String lang) {
    final n = slotNames[slot]!;
    return lang == 'fr' ? n.$1 : n.$2;
  }
}

class PWeek {
  final int w;
  final DateTime monday;
  final String phase; // fond, dev, spe, taper, day
  final Tpl? tpl;
  final String? bilan;
  final bool deload, reprise, busy, travel;
  final List<PSess> sessions;
  PWeek(this.w, this.monday, this.phase, this.tpl, this.bilan, this.deload, this.reprise, this.busy, this.travel, this.sessions);
}

String phaseName(String p, bool fr) => switch (p) {
      'fond' => fr ? 'Fondation' : 'Foundation',
      'dev' => fr ? 'Développement' : 'Development',
      'spe' => fr ? 'Spécifique' : 'Specific',
      'taper' => fr ? 'Affûtage' : 'Taper',
      _ => fr ? 'Jour J' : 'Test day',
    };

String phaseTip(String p, bool fr) => switch (p) {
      'fond' => fr
          ? 'On construit la base : endurance, technique des épreuves, renfo général. Pas de séance à fond.'
          : 'Building the base: endurance, test technique, general strength.',
      'dev' => fr ? 'On progresse vraiment : plus de volume, VMA, force, ruck plus long.' : 'Real progress: more volume, speed, strength, longer rucks.',
      'spe' => fr
          ? 'Au plus près des épreuves : allures de test, simulations, ruck à la charge cible.'
          : 'Close to the tests: test paces, simulations, target-load rucks.',
      'taper' => fr ? 'On allège pour arriver frais : séances courtes et vives, beaucoup de sommeil.' : 'Lighter to arrive fresh: short sharp sessions, lots of sleep.',
      _ => fr ? 'Le jour des tests. Échauffe-toi bien, gère ton allure.' : 'Test day. Warm up well, pace yourself.',
    };

/* ---------------- moteur ---------------- */

class Plan {
  final Store s;
  Plan(this.s);

  J? get p => s.st['plan'] is Map ? (s.st['plan'] as Map).cast<String, dynamic>() : null;
  bool get on => p?['on'] == true && s.mil;
  /// Lundi de la 1re semaine (les semaines vont du lundi au dimanche).
  DateTime get start => mondayOf(parseDate('${p!['start']}'));

  /// Vrai jour de départ (peut tomber en milieu de semaine).
  DateTime get first => day0(parseDate('${p!['start']}'));
  DateTime get target => parseDate('${p!['target']}');
  int get level => numOf(p?['level'] ?? 1).toInt() == 2 ? 2 : 1;
  String get sex => s.me['sex'] == 'F' ? 'F' : 'H';
  List<int> get days => [for (final x in (p?['days'] as List? ?? const [1, 3, 5])) (x as num).toInt()]..sort();
  int get dur => numOf(p?['dur'] ?? 60).toInt();
  Map get gear => (p?['gear'] as Map?) ?? const {};
  List<String> get inj => [for (final x in (p?['inj'] as List? ?? const [])) '$x'];

  /// Jours sans entraînement (fêtes, congés…) : les séances vont sur les autres jours dispo.
  Set<String> get off => {for (final x in (p?['off'] as List? ?? const [])) '$x'};

  /// Semaine du jour de l'objectif (index depuis le lundi de départ).
  int get targetWeek => daysBetween(start, mondayOf(target)) ~/ 7;

  /// Dernière semaine « normale » (avant l'affûtage).
  int get lastNormal => math.max(0, targetWeek - 2);

  int weekOf(DateTime d) => (daysBetween(start, mondayOf(d)) / 7).floor();

  Profile? get track {
    final id = '${p?['track'] ?? ''}';
    for (final x in Catalog.I.profiles) {
      if (x.id == id) return x;
    }
    return null;
  }

  List<String> get specKinds {
    final tr = track;
    return tr == null ? <String>[] : Prog(s).specKinds(tr);
  }

  List<String> specKindsOf(String id) {
    for (final x in Catalog.I.profiles) {
      if (x.id == id) return Prog(s).specKinds(x);
    }
    return const [];
  }

  List<Tpl> get seq => tplSeq(level, lastNormal + 1);

  /// Points de reprise (création, retours de pause) : la progression repart de là où on en était
  /// et se resserre pour finir à temps.
  List<J> get segs {
    final l = [for (final x in (p?['seg'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
    if (l.isEmpty) l.add({'w': 0, 'p': 0.0});
    return l;
  }

  /// Position (fractionnaire) dans les semaines modèles pour la semaine w.
  double posOf(int w) {
    final sg = segs.lastWhere((x) => numOf(x['w']) <= w, orElse: () => segs.first);
    final w0 = numOf(sg['w']).toInt(), p0 = numOf(sg['p']).toDouble();
    final pEnd = (seq.length - 1).toDouble();
    final span = math.max(1, lastNormal - w0);
    return math.min(pEnd, p0 + (w - w0) * (pEnd - p0) / span);
  }

  /// Nombre de jours d'arrêt juste avant la semaine w (pour la reprise progressive).
  int repriseOf(int w) {
    for (final sg in segs) {
      if (numOf(sg['w']).toInt() == w && sg['rep'] != null) return numOf(sg['rep']).toInt();
      if (numOf(sg['w']).toInt() == w - 1 && sg['rep'] != null && numOf(sg['rep']) >= 14) return 7;
    }
    return 0;
  }

  String phaseOf(int w) {
    if (w >= targetWeek) return 'day';
    if (w > lastNormal) return 'taper';
    final f = w / math.max(1, lastNormal);
    return f < .35 ? 'fond' : (f < .72 ? 'dev' : 'spe');
  }

  /// Semaine allégée : toutes les 4 semaines depuis le dernier point de reprise.
  bool deloadOf(int w) {
    final sg = segs.lastWhere((x) => numOf(x['w']) <= w, orElse: () => segs.first);
    final k = w - numOf(sg['w']).toInt();
    return k > 0 && k % 4 == 3 && w <= lastNormal;
  }

  /* ---- contenu ---- */

  static List scale(List a, double k, {bool sets = false}) => [
        for (var j = 0; j < a.length; j++)
          a[j] is! num ? a[j] : (j == 0 && a.length > 1 && !sets ? a[j] : math.max(1, jsRound((a[j] as num) * k)))
      ];

  /// Remplacements selon le matériel, les blessures et le mode déplacement.
  List<List> adapt(List<List> its, {bool travel = false}) {
    final bar = gear['bar'] != false, gym = gear['gym'] == true, pool = gear['pool'] == true;
    final kgMax = numOf(gear['kg'] ?? 0);
    final out = <List>[];
    for (final it0 in its) {
      var it = List.from(it0);
      var k = it[0] as String;
      String? to;
      if (travel) {
        if (const ['pou', 'poux', 'row', 'tra', 'trs', 'trx', 'pot', 'trt'].contains(k)) to = 'po';
        if (k == 'rk') to = 'foot';
        if (k == 'sw' || k == 'swt') to = 'foot';
      } else {
        if (!gym && (k == 'pou' || k == 'poux')) to = bar ? (k == 'pou' ? 'tra' : 'trx') : 'row';
        if (!gym && k == 'pot') to = bar ? 'trt' : null;
        if (!bar && const ['tra', 'trs', 'trx'].contains(k)) to = gym ? 'pou' : 'row';
        if (!bar && k == 'trt') to = gym ? 'pot' : null;
        if (!pool && (k == 'sw' || k == 'swt')) to = 'foot';
      }
      if (inj.contains('genoux')) {
        if (k == 'fe') to = 'ki';
        if (k == 'bu') to = 'mc';
      }
      if (inj.contains('epaules')) {
        if (const ['tra', 'trs', 'trx'].contains(k)) to = 'row';
        if (k == 'po') to = 'pi';
      }
      if (inj.contains('chevilles') && k == 'nav') to = 'fr';
      if (to != null) {
        if ((to == 'trt' || to == 'pot') && (k == 'trt' || k == 'pot')) {
          it = [to];
        } else if (to == 'foot') {
          it = ['foot', k == 'rk' ? math.max(30, numOf(it.length > 1 ? it[1] : 6).toInt() * 9) : 30];
        } else if (to == 'po' && it.length == 1) {
          it = ['po', 3, 10];
        } else {
          it[0] = to;
        }
        k = to;
      }
      if (k == 'rk' && it.length > 2 && kgMax > 0) it[2] = math.min(numOf(it[2]), kgMax);
      if (k == 'rk' && inj.contains('dos') && it.length > 2) it[2] = jsRound(numOf(it[2]) * .7);
      // pas de doublon (ex. deux fois « tractions » après remplacement)
      if (out.any((x) => x[0] == it[0] && x.length > 1)) continue;
      out.add(it);
    }
    return out;
  }

  /// Séance spécifique (même logique que le programme 12 semaines), pour la semaine modèle t.
  List<List>? specOf(Tpl t) {
    final kk = specKinds;
    if (kk.isEmpty) return null;
    final w = t.w;
    final k = kk[w % kk.length];
    final x = math.min(w, 10);
    final l2 = t.lv == 2;
    int li(num a, num b) => jsRound((a + (b - a) * x / 10) * t.bump);
    int l5(num a, num b) => jsRound((a + (b - a) * x / 10) * t.bump / 5) * 5;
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
        ['rk', math.min(15, li(l2 ? 8 : 5, 15)), math.min(15, li(l2 ? 11 : 8, 15))],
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
      ['sw', jsRound(a * t.bump / 50) * 50, li(3, 6)]
    ];
  }

  List<List> _sexOk(List<List> its) => [
        for (final it in its)
          if ((Content.I.px[it[0]] as Map?)?['sex'] == null || (Content.I.px[it[0]] as Map)['sex'] == sex) it
      ];

  /// Contenu brut de la semaine w (créneau → exercices), avant calendrier.
  List<(String, List<List>, bool)> slotsOf(int w) {
    final ph = phaseOf(w);
    if (ph == 'day') return [];
    final t = seq[posOf(w).round().clamp(0, seq.length - 1)];
    final base = [for (final ss in t.week['s'] as List) [for (final it in ss as List) List.from(it as List)]];
    List<List> bump(List<List> l) => t.bump == 1 ? l : [for (final it in l) Plan.scale(it.sublist(1), t.bump).isEmpty ? it : [it[0], ...Plan.scale(it.sublist(1), t.bump)]];
    final out = <(String, List<List>, bool)>[];
    if (ph == 'taper') {
      final fin = [for (final ss in (Content.I.prog2[11] as Map)['s'] as List) [for (final it in ss as List) List.from(it as List)]];
      out.add(('tp', [for (final it in fin[0]) [it[0], ...Prog.light(it.sublist(1))]], true));
      out.add(('tp', [for (final it in fin[1]) [it[0], ...Prog.light(it.sublist(1))]], true));
      final sp = specOf(const Tpl(2, 7));
      out.add(('tj', [
        ['foot', 20],
        if (sp != null) ...sp.map((x) => [x[0], ...Prog.light(x.sublist(1))]),
        ['mob'],
      ], false));
      return out;
    }
    final spKey = ph != 'fond';
    out.add(('s1', bump(base[0]), true));
    out.add(('s2', bump(base[1]), true));
    final sp = specOf(t);
    if (spKey && sp != null) out.add(('sp', sp, true));
    out.add(('s3', bump(base[2]), ph == 'fond' || sp == null));
    if (!spKey && sp != null) out.add(('sp', sp, false));
    // compléments si plus de jours disponibles
    final f = w / math.max(1, lastNormal);
    out.add(('xf', [
      ['foot', jsRound((30 + 20 * f) / 5) * 5]
    ], false));
    if (specKinds.contains('ruck') || gear['bag'] == true) {
      out.add(('xr', [
        ['rk', jsRound(6 + 6 * f), math.max(8, jsRound(8 + 7 * f))]
      ], false));
    }
    out.add(('xm', [
      ['mob'],
      ['gv', 3, jsRound((30 + 30 * f) / 5) * 5],
      ['gl', 2, 30]
    ], false));
    return out;
  }

  /// Semaine complète : contenu adapté, calendrier, état de chaque séance.
  PWeek week(int w, {bool withCarry = true}) {
    final pl = p!;
    final monday = start.add(Duration(days: w * 7));
    final ph = phaseOf(w);
    final t = ph == 'day' || ph == 'taper' ? null : seq[posOf(w).round().clamp(0, seq.length - 1)];
    // bilan si une semaine modèle avec bilan est franchie cette semaine
    String? bilan;
    if (t != null) {
      final a = w == 0 ? -1 : posOf(w - 1).round(), b = posOf(w).round();
      for (var k = a + 1; k <= b; k++) {
        final bb = seq[k.clamp(0, seq.length - 1)].bilan;
        if (bb != null && bb != 'final') bilan = bb;
      }
      if (w == 0) bilan = 'start';
    }
    final busy = (pl['busy'] as List? ?? const []).contains(w);
    final travel = (pl['travel'] as List? ?? const []).contains(w);
    final rep = repriseOf(w);
    final dl = deloadOf(w) || busy;
    var slots = slotsOf(w);
    // nombre de séances : jours dispo (au moins 3 si possible), 2 si semaine chargée
    // 1re semaine commencée en cours de route : seulement les jours à partir du départ
    List<int>? allowed;
    if (w == 0 && first.weekday > 1) {
      allowed = [for (final d in days) if (d >= first.weekday) d];
      if (allowed.isEmpty) allowed = [for (var d = first.weekday; d <= 7; d++) d];
    }
    final nDays = allowed?.length ?? days.length;
    var keep = busy ? math.min(2, nDays) : nDays;
    if (ph == 'taper') keep = math.min(keep, 3);
    // priorité : séances clés d'abord, puis l'ordre d'origine
    final idx = [for (var k = 0; k < slots.length; k++) k]..sort((a, b) {
        if (slots[a].$3 != slots[b].$3) return slots[a].$3 ? -1 : 1;
        return a.compareTo(b);
      });
    final chosen = (idx.take(keep).toList()..sort());
    slots = [for (final k in chosen) slots[k]];

    final out = <PSess>[];
    // rattrapage : séances clés non faites de la semaine précédente (une semaine au plus)
    if (withCarry && w > 0 && ph != 'taper' && ph != 'day') {
      final prev = week(w - 1, withCarry: false);
      for (final x in prev.sessions) {
        if (x.keyS && (x.state == 'missed') && !_isPaused(x.date)) {
          final c = PSess(x.key, x.slot, x.week, x.items, true, monday)..carried = true;
          out.add(c);
        }
      }
      // les rattrapages prennent la place des séances complémentaires, jamais celle des séances
      // clés de la semaine, et on ne dépasse pas le nombre de jours disponibles
      final nKey = slots.where((x) => x.$3).length;
      final room = math.max(0, math.min(2, keep - nKey));
      if (out.length > room) out.removeRange(room, out.length);
      var drop = math.max(0, slots.length + out.length - keep);
      for (var k = slots.length - 1; k >= 0 && drop > 0; k--) {
        if (!slots[k].$3) {
          slots.removeAt(k);
          drop--;
        }
      }
    }
    final cnt = {for (final x in slots) x.$1: 0};
    for (final (slot, its0, isKey) in slots) {
      cnt[slot] = cnt[slot]! + 1;
      var its = _sexOk(adapt(its0, travel: travel));
      if (rep >= 5) its = [for (final it in its) [it[0], ...Plan.scale(it.sublist(1), rep >= 14 ? .6 : .75, sets: true)]];
      if (dl && !busy) its = [for (final it in its) [it[0], ...Prog.light(it.sublist(1))]];
      if (dur <= 45 && slot != 'xm') its = [for (final it in its) [it[0], ...Prog.light(it.sublist(1))]];
      final key = 'P$w-$slot${cnt[slot]! > 1 ? cnt[slot] : ''}';
      out.add(PSess(key, slot, w, its, isKey, monday)..light = dl || rep >= 5);
    }
    if (allowed != null && out.length > allowed.length) out.removeRange(allowed.length, out.length);
    _schedule(out, monday, allowed);
    _status(out, w);
    return PWeek(w, monday, ph, t, bilan, dl && !busy, rep >= 5, busy, travel, out);
  }

  /// Jours prévus : répartis sur les jours choisis, rattrapages en premier, reports manuels respectés.
  void _schedule(List<PSess> l, DateTime monday, [List<int>? allowed]) {
    final ds0 = allowed ?? (days.isEmpty ? [1, 3, 5] : days);
    final offs = off;
    final ds1 = [for (final d in ds0) if (!offs.contains(isoDate(monday.add(Duration(days: d - 1))))) d];
    // tous les jours choisis sont pris : on se rabat sur les autres jours de la semaine
    final ds = ds1.isNotEmpty
        ? ds1
        : [for (var d = 1; d <= 7; d++) if (!offs.contains(isoDate(monday.add(Duration(days: d - 1))))) d];
    if (ds.isEmpty) ds.addAll(ds0);
    final n = l.length;
    final picks = <int>[];
    if (n <= ds.length) {
      for (var k = 0; k < n; k++) {
        picks.add(ds[(k * ds.length / n).floor()]);
      }
    } else {
      for (var k = 0; k < n; k++) {
        picks.add(ds[k % ds.length]);
      }
    }
    picks.sort();
    final moves = (p?['moves'] as Map?) ?? const {};
    for (var k = 0; k < n; k++) {
      final mv = moves[l[k].key];
      l[k].date = mv != null ? parseDate('$mv') : monday.add(Duration(days: picks[k] - 1));
    }
    l.sort((a, b) => a.date.compareTo(b.date));
  }

  bool _isPaused(DateTime d) {
    final pl = p!;
    for (final x in (pl['pauses'] as List? ?? const [])) {
      final m = x as Map;
      final a = parseDate('${m['from']}'), b = parseDate('${m['to']}');
      if (!d.isBefore(a) && !d.isAfter(b)) return true;
    }
    final pz = pl['pause'] as Map?;
    if (pz != null && !d.isBefore(parseDate('${pz['from']}'))) return true;
    return false;
  }

  Map<String, J> _logs() {
    final m = <String, J>{};
    for (final x in s.sessions) {
      final k = x['prog'];
      if (k is String && k.startsWith('P') && !m.containsKey(k)) m[k] = x;
    }
    final auto = (p?['auto'] as Map?) ?? const {};
    for (final e in auto.entries) {
      if (m.containsKey(e.key)) continue;
      final x = s.sessions.where((y) => y['id'] == e.value).firstOrNull;
      if (x != null) m['${e.key}'] = x;
    }
    return m;
  }

  void _status(List<PSess> l, int w) {
    final logs = _logs();
    final today = day0(DateTime.now());
    final skip = (p?['skip'] as List? ?? const []);
    final short = (p?['short'] as List? ?? const []);
    final weekEnd = start.add(Duration(days: w * 7 + 6));
    for (final x in l) {
      x.short = short.contains(x.key);
      if (x.short) x.items.replaceRange(0, x.items.length, shortItems(x.items));
      x.log = logs[x.key];
      if (x.log != null) {
        x.state = 'done';
      } else if (skip.contains(x.key)) {
        x.state = 'skipped';
      } else if (_isPaused(x.date)) {
        x.state = 'paused';
      } else if (x.date == today) {
        x.state = 'today';
      } else if (x.date.isBefore(today)) {
        // ratée : à rattraper tant que la semaine n'est pas finie
        x.state = today.isAfter(weekEnd) ? 'missed' : 'late';
      } else {
        x.state = 'todo';
      }
    }
  }

  /// Version courte (≈ 30 min) : la moitié des séries et des durées, l'essentiel gardé.
  static List<List> shortItems(List<List> its) {
    final out = <List>[];
    for (final it in its.take(4)) {
      out.add([it[0], ...Plan.scale(it.sublist(1), .5, sets: true)]);
    }
    return out;
  }

  /* ---- vue d'ensemble ---- */

  int get weekNow => weekOf(DateTime.now());

  /// Le plan n'a pas encore commencé.
  bool get notStarted => day0(DateTime.now()).isBefore(first);

  /// Séance du jour, sinon la prochaine à faire (rattrapage compris).
  PSess? nextSession() {
    if (!on) return null;
    final w = math.max(0, weekNow);
    for (var k = w; k <= math.min(w + 1, targetWeek); k++) {
      final wk = week(k);
      final c = wk.sessions.where((x) => x.state == 'today').firstOrNull ??
          wk.sessions.where((x) => x.state == 'late').firstOrNull ??
          wk.sessions.where((x) => x.state == 'todo').firstOrNull;
      if (c != null) return c;
    }
    return null;
  }

  /// Assiduité : séances faites / séances prévues jusqu'à hier (hors pauses et séances sautées).
  ({int done, int due}) adherence() {
    var done = 0, due = 0;
    final today = day0(DateTime.now());
    for (var w = 0; w <= math.min(weekNow, targetWeek); w++) {
      for (final x in week(w, withCarry: false).sessions) {
        if (x.state == 'done') {
          done++;
          due++;
        } else if ((x.state == 'missed' || x.state == 'late') && x.date.isBefore(today)) {
          due++;
        }
      }
    }
    return (done: done, due: due);
  }

  J preset(PSess x, String lang) {
    final m = <J>[];
    for (final it in x.items) {
      final e = pxEffort(it[0] as String, it.sublist(1));
      final y = m.where((z) => z['t'] == e['t']).firstOrNull;
      if (y == null) {
        m.add(<String, dynamic>{...e});
        continue;
      }
      e.forEach((f, v) {
        if (f != 't') y[f] = numOf(y[f]) + numOf(v);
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
    final fr = lang == 'fr';
    return {
      'title': '${fr ? 'Plan' : 'Plan'} S${x.week + 1} · ${x.title(lang)}${x.short ? (fr ? ' (courte)' : ' (short)') : ''}',
      'efforts': m,
      'prog': x.key,
    };
  }

  /// Minutes estimées d'une séance (pour la validation automatique).
  int minutesOf(PSess x) {
    var m = 0.0;
    for (final it in x.items) {
      final e = pxEffort(it[0] as String, it.sublist(1));
      var v = numOf(e['min']).toDouble();
      // renfo : environ 1 min 45 par série, repos compris
      if (v == 0) v = it.length > 1 && it[1] is num ? (it[1] as num) * 1.75 : 5;
      m += v;
    }
    return m.round();
  }

  /* ---- actions agiles ---- */

  void _list(String k, Object v, bool add) {
    final l = (p!['$k'] ??= <dynamic>[]) as List;
    l.remove(v);
    if (add) l.add(v);
    (s.st['plan'] as Map)[k] = l;
    s.save();
  }

  void skip(PSess x, bool v) => _list('skip', x.key, v);
  void setShort(PSess x, bool v) => _list('short', x.key, v);
  void setBusy(int w, bool v) => _list('busy', w, v);
  void setTravel(int w, bool v) => _list('travel', w, v);

  void move(PSess x, DateTime d) {
    final m = (p!['moves'] ??= <String, dynamic>{}) as Map;
    m[x.key] = isoDate(d);
    (s.st['plan'] as Map)['moves'] = m;
    s.save();
  }

  bool get paused => p?['pause'] != null;

  void pauseNow(String why) {
    (s.st['plan'] as Map)['pause'] = <String, dynamic>{'from': isoDate(DateTime.now()), 'why': why};
    s.save();
  }

  /// Fin de pause : la progression reprend là où elle s'était arrêtée, avec une reprise
  /// progressive si l'arrêt a duré 5 jours ou plus, et le plan se resserre pour finir à temps.
  void resume() {
    final pl = s.st['plan'] as Map;
    final pz = pl['pause'] as Map?;
    if (pz == null) return;
    final from = parseDate('${pz['from']}');
    final to = day0(DateTime.now()).subtract(const Duration(days: 1));
    final n = math.max(0, daysBetween(from, to) + 1);
    final l = (pl['pauses'] ??= <dynamic>[]) as List;
    if (n > 0) l.add(<String, dynamic>{'from': isoDate(from), 'to': isoDate(to), 'why': pz['why']});
    pl.remove('pause');
    if (n >= 5) {
      final wNow = math.max(0, weekNow);
      final pos = posOf(math.max(0, weekOf(from)));
      final sg = (pl['seg'] ??= <dynamic>[]) as List;
      if (sg.isEmpty) sg.add(<String, dynamic>{'w': 0, 'p': 0.0});
      sg.removeWhere((x) => numOf((x as Map)['w']) >= wNow && numOf(x['w']) > 0);
      // si on revient en milieu de semaine, la reprise commence la semaine suivante
      final wr = DateTime.now().weekday >= 5 ? wNow + 1 : wNow;
      sg.add(<String, dynamic>{'w': wr, 'p': pos, 'rep': n});
    }
    s.save();
  }

  /// Validation automatique : une course, un ruck ou une nage enregistrés (COROS, GPS, journal)
  /// le jour prévu, ou la veille ou le lendemain, valident la séance du plan correspondante.
  bool autoMatch() {
    if (!on) return false;
    final pl = s.st['plan'] as Map;
    final auto = (pl['auto'] ??= <String, dynamic>{}) as Map;
    final used = {...auto.values};
    var changed = false;
    final w = weekNow;
    for (var k = math.max(0, w - 1); k <= w; k++) {
      for (final x in week(k, withCarry: false).sessions) {
        if (x.state == 'done' || x.state == 'skipped' || x.cat == 'str') continue;
        final want = x.cat == 'ruck' ? 'ruck' : (x.cat == 'swim' ? 'natation' : 'course');
        final need = minutesOf(x) * .6;
        for (final y in s.sessions) {
          if (used.contains(y['id']) || y['prog'] != null) continue;
          final d = parseDate('${y['date']}');
          if (daysBetween(x.date, d).abs() > 1) continue;
          final effs = (y['efforts'] as List? ?? const []).map((e) => e as Map);
          final ok = effs.any((e) {
            final t = '${e['t']}';
            final match = want == 'course' ? (t == 'course' || t == 'trail') : t == want;
            return match && numOf(e['min']) >= need;
          });
          if (!ok) continue;
          auto[x.key] = y['id'];
          used.add(y['id']);
          changed = true;
          break;
        }
      }
    }
    if (changed) pl['auto'] = auto;
    return changed;
  }

  /* ---- création ---- */

  /// Plans créés avant que la validation des séances marche (v1) : si rien n'a pu être validé,
  /// le plan repart au prochain lundi ; les rappels du plan sont activés.
  static void migrate(Store s) {
    final pl = s.st['plan'];
    if (pl is! Map || pl['on'] != true || numOf(pl['v']) >= 3) return;
    final p = Plan(s);
    final anyDone = s.sessions.any((x) => '${x['prog'] ?? ''}'.startsWith('P'));
    if (numOf(pl['v']) < 2) {
      final nm = nextMonday();
      if (!anyDone && p.start.isBefore(nm)) create(s, {...pl.cast<String, dynamic>(), 'start': isoDate(nm)});
    }
    // v3 : départ le samedi 2 janvier 2027 (ou aujourd'hui si c'est passé) tant que rien n'est validé
    final d = day0(DateTime.now()).isAfter(DateTime(2027, 1, 2)) ? day0(DateTime.now()) : DateTime(2027, 1, 2);
    if (!anyDone && Plan(s).first.isBefore(d)) create(s, {...(s.st['plan'] as Map).cast<String, dynamic>(), 'start': isoDate(d)});
    (s.st['plan'] as Map)['v'] = 3;
    final np = s.notif['prog'] as Map?;
    if (np != null) np['on'] = true;
    s.save();
  }

  /// Prochain lundi (aujourd'hui si on est lundi) : début par défaut d'un plan.
  static DateTime nextMonday([DateTime? now]) {
    final t = day0(now ?? DateTime.now());
    return t.weekday == 1 ? t : mondayOf(t).add(const Duration(days: 7));
  }

  static void create(Store s, J cfg) {
    final now = DateTime.now();
    var old = s.st['plan'] as Map?;
    final keep = old != null && old['on'] == true && old['start'] != null;
    final start = cfg['start'] != null ? day0(parseDate('${cfg['start']}')) : (keep ? parseDate('${old['start']}') : nextMonday(now));
    // nouveau départ : les reports, rattrapages et validations rattachés aux anciennes semaines ne valent plus
    if (keep && isoDate(start) != '${old['start']}') old = null;
    s.st['plan'] = <String, dynamic>{
      ...cfg,
      'on': true,
      'v': 3,
      'start': isoDate(start),
      'seg': old?['seg'] ?? <dynamic>[],
      'moves': old?['moves'] ?? <String, dynamic>{},
      'skip': old?['skip'] ?? <dynamic>[],
      'short': old?['short'] ?? <dynamic>[],
      'busy': old?['busy'] ?? <dynamic>[],
      'travel': old?['travel'] ?? <dynamic>[],
      'pauses': old?['pauses'] ?? <dynamic>[],
      'auto': old?['auto'] ?? <String, dynamic>{},
      'created': old?['created'] ?? isoDate(now),
      'off': cfg['off'] ?? old?['off'] ?? <dynamic>[],
    };
    // fêtes de fin d'année : pas d'entraînement les 24, 25, 31 décembre et 1er janvier,
    // et seulement les séances clés ces semaines-là
    if (cfg['fetes'] == true) {
      final pl = s.st['plan'] as Map;
      final offL = {...(pl['off'] as List? ?? const [])};
      final busy = {...(pl['busy'] as List? ?? const [])};
      final t = parseDate('${pl['target']}');
      for (var y = start.year; y <= t.year; y++) {
        for (final d in [DateTime(y, 12, 24), DateTime(y, 12, 25), DateTime(y, 12, 31), DateTime(y + 1, 1, 1)]) {
          if (d.isBefore(start) || d.isAfter(t)) continue;
          offL.add(isoDate(d));
          busy.add((daysBetween(start, mondayOf(d)) / 7).floor());
        }
      }
      pl['off'] = offL.toList()..sort();
      pl['busy'] = busy.toList();
    }
    // rappels les jours d'entraînement choisis (le format des rappels compte dimanche = 0)
    final np = s.notif['prog'] as Map?;
    if (np != null) {
      np['days'] = [for (final d in cfg['days'] as List) (d as num).toInt() % 7];
      np['on'] = true;
    }
    s.save();
  }

  /* ---- notifications ---- */

  /// Clés des séances faites (la notification correspondante ne s'affiche pas).
  List<String> doneKeys() {
    final out = <String>[];
    final w = math.max(0, weekNow);
    for (var k = math.max(0, w - 1); k <= math.min(w + 2, targetWeek); k++) {
      for (final x in week(k).sessions) {
        if (x.state == 'done' || x.state == 'skipped') out.add(x.key);
      }
    }
    return out;
  }

  String _itemsLine(PSess x, I18n i) {
    final l = <String>[];
    for (final it in x.items.take(3)) {
      final px = (Content.I.px[it[0]] as Map?) ?? const {};
      l.add('${i.tr(px['n'])} ${pxDesc(it[0] as String, it.sublist(1), i.lang)}');
    }
    return l.join(' · ');
  }

  /// Notifications datées des 14 prochains jours : séance du jour (avec boutons), rattrapage
  /// le soir, semaine à venir le dimanche, bilan, veille du départ, compte à rebours, pause.
  List<J> notifs() {
    final out = <J>[];
    final np = s.notif['prog'] as Map?;
    if (!on || np == null || np['on'] != true) return out;
    final i = I18n(s.lang);
    final fr = s.lang == 'fr';
    final (h, m) = hmOf(np['t']);
    final now = DateTime.now();
    final today = day0(now);
    final horizon = today.add(const Duration(days: 14));
    var rc = 20;
    int at(DateTime d, int hh, int mm) => DateTime(d.year, d.month, d.day, hh, mm).millisecondsSinceEpoch;
    void add(String id, DateTime d, int hh, int mm, String title, String body, {String? skip, String go = 'prog', List<J>? actions}) {
      final t = at(d, hh, mm);
      if (t <= now.millisecondsSinceEpoch || d.isAfter(horizon) || out.length >= 80) return;
      out.add({
        'id': id,
        'rc': rc++,
        'at': t,
        'ch': 'plan',
        'title': title,
        'body': body,
        'skip': skip ?? '',
        'go': go,
        if (actions != null) 'actions': actions,
      });
    }

    String dl(DateTime d) => 'J-${daysBetween(d, target)}';
    const cheerFr = [
      'Une séance de plus vers le jour J.',
      'Le plus dur, c\'est de commencer. Après, ça roule.',
      'Régularité avant intensité : fais-la, même pas parfaite.',
      'Ton futur toi, le jour des tests, te remercie.',
      'Petit effort aujourd\'hui, grosse différence en août.',
      'Chaque séance faite, c\'est un point de moins au mental le jour J.',
    ];
    const cheerEn = [
      'One more session towards test day.',
      'Starting is the hardest part.',
      'Consistency beats intensity.',
      'Your test-day self thanks you.',
    ];

    if (paused) {
      for (var k = 0; k < 5; k++) {
        add('pz$k', today.add(Duration(days: 1 + 3 * k)), 18, 0, fr ? 'Ça va mieux ?' : 'Feeling better?',
            fr
                ? 'Quand tu es prêt, ouvre ton plan et touche « Je reprends » : reprise en douceur, le plan se recale tout seul.'
                : 'When ready, open your plan and tap “I\'m back”: gentle return, the plan adjusts itself.');
      }
      return out;
    }

    // veille du départ
    if (notStarted) {
      final w0 = week(0);
      final fs = w0.sessions.firstOrNull;
      add('start', first.subtract(const Duration(days: 1)), 19, 0, fr ? 'Demain, c\'est parti 🚀' : 'Tomorrow it starts 🚀',
          fs == null
              ? ''
              : (fr
                  ? '1re séance ${fs.date == first ? 'demain' : 'le ${fs.date.day}'} : ${fs.title(i.lang)}. Cette semaine, fais aussi ton bilan de départ (tes tests). ${dl(start)}.'
                  : 'First session: ${fs.title(i.lang)}. Also do your starting check this week.'));
    }

    final w0 = math.max(0, weekNow);
    for (var w = w0; w <= math.min(w0 + 2, targetWeek); w++) {
      final wk = week(w);
      // bilan : lundi matin
      if (wk.bilan != null) {
        add('bl$w', wk.monday, 8, 0, fr ? '📋 Semaine de bilan' : '📋 Check week',
            fr
                ? 'Mesure tes épreuves cette semaine (${Prog(s).bilanKeys().map((k) => i.tr(Catalog.I.tests[k]?.name ?? k)).join(', ')}) et note-les dans l\'app : le plan s\'appuie dessus.'
                : 'Measure your tests this week and log them: the plan builds on them.');
      }
      for (final x in wk.sessions) {
        if (!(x.state == 'todo' || x.state == 'today' || x.state == 'late')) continue;
        if (x.date.isBefore(today)) continue;
        final dur = minutesOf(x) + 15;
        final acts = <J>[
          {'l': fr ? 'Commencer' : 'Start', 'go': 'plan:open:${x.key}'},
          {'l': fr ? 'Version courte' : 'Short version', 'go': 'plan:short:${x.key}'},
          {'l': fr ? 'Demain' : 'Tomorrow', 'go': 'plan:move:${x.key}'},
        ];
        final cheer = fr ? cheerFr[x.date.day % cheerFr.length] : cheerEn[x.date.day % cheerEn.length];
        add(
          '${x.key}-a',
          x.date,
          h,
          m,
          '${x.carried ? (fr ? 'Rattrapage' : 'Catch-up') : (fr ? "Aujourd'hui" : 'Today')} : ${x.title(i.lang)} (~$dur min)',
          '${_itemsLine(x, i)}\n${fr ? 'Semaine' : 'Week'} ${w + 1} · ${phaseName(wk.phase, fr)} · ${dl(x.date)}. $cheer',
          skip: 'plan:${x.key}',
          go: 'plan:open:${x.key}',
          actions: acts,
        );
        if (h < 20) {
          add(
            '${x.key}-b',
            x.date,
            20,
            30,
            fr ? '⏰ Pas encore fait : ${x.title(i.lang)}' : '⏰ Not done yet: ${x.title(i.lang)}',
            fr
                ? 'Il reste la soirée : la version courte prend 30 min. Sinon, reporte à demain, le plan s\'adapte.'
                : 'There\'s still the evening: the short version takes 30 min. Or move it to tomorrow.',
            skip: 'plan:${x.key}',
            go: 'plan:open:${x.key}',
            actions: acts,
          );
        }
      }
      // dimanche soir : la semaine suivante
      if (w + 1 <= targetWeek) {
        final nx = week(w + 1, withCarry: false);
        final names = [for (final y in nx.sessions) '${fr ? const ['', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'][y.date.weekday] : const ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][y.date.weekday]} ${y.title(i.lang)}'];
        final tags = [
          if (nx.deload) (fr ? 'allégée' : 'light'),
          if (nx.bilan != null) (fr ? 'bilan' : 'check'),
          if (nx.busy) (fr ? 'chargée' : 'busy'),
        ];
        final ad = adherence();
        add(
          'wk$w',
          wk.monday.add(const Duration(days: 6)),
          19,
          0,
          '📅 ${fr ? 'Semaine' : 'Week'} ${w + 2} · ${phaseName(nx.phase, fr)}${tags.isEmpty ? '' : ' (${tags.join(', ')})'}',
          '${names.isEmpty ? phaseTip(nx.phase, fr) : names.join(' · ')}${ad.due > 0 ? '\n${fr ? 'Assiduité' : 'Adherence'} : ${(ad.done / ad.due * 100).round()} % · ${dl(wk.monday.add(const Duration(days: 7)))}' : ''}',
        );
      }
    }

    // compte à rebours
    final msg = fr
        ? {
            100: 'Plus que 100 jours. Le travail de fond paie maintenant : reste régulier.',
            60: 'J-60 : on entre dans le dur. Sommeil, hydratation, et pas de séance zappée.',
            30: 'Un mois : phase spécifique, allures de test et simulations. Vise la qualité.',
            14: 'Deux semaines : tu ne gagneras plus en forme, mais tu peux encore perdre en fraîcheur. Écoute ton corps.',
            7: 'Dernière semaine : on allège. Prépare tes affaires, repère le lieu, dors bien.',
            1: 'C\'est demain. Couche-toi tôt, mange léger, échauffe-toi bien. Tu es prêt. 💪',
          }
        : {
            100: '100 days left. Stay consistent.',
            30: 'One month: test paces and simulations.',
            7: 'Last week: go lighter, sleep well.',
            1: 'Tomorrow is the day. Early night, warm up well. You are ready. 💪',
          };
    msg.forEach((jd, txt) {
      add('cd$jd', target.subtract(Duration(days: jd)), 9, 0, '🎯 ${jd == 1 ? (fr ? 'Demain, les tests' : 'Tests tomorrow') : 'J-$jd'}', txt);
    });
    return out;
  }
}
