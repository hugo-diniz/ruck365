/// Montre COROS : serveur MCP officiel via le pont Android (jetons côté Java, jamais ici).
/// Conversion des activités en séances : mêmes règles que la v2 (formats JSON, tableaux, texte).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'catalog.dart';
import 'content.dart';
import 'features.dart';
import 'fit.dart';
import 'gps.dart';
import 'fmt.dart';
import 'hike.dart';
import 'i18n.dart';
import 'native.dart';
import 'store.dart';

class CxError implements Exception {
  final String msg;
  final bool auth;
  CxError(this.msg, {this.auth = false});
  @override
  String toString() => msg;
}

class Coros {
  static final Coros I = Coros._();
  Coros._() {
    Native.I.events.listen((e) {
      if (e.$1 == 'corosEvent') _event(e.$2 as String);
    });
  }

  Store? store;
  final _pending = <String, Completer<dynamic>>{};
  var _seq = 0;
  bool busy = false;
  String raw = '';
  Map<String, dynamic>? schema;

  /// Messages à afficher (toast) et demande de rafraîchissement.
  void Function(String msg)? onToast;

  bool get has => Native.I.available;
  J get c => store!.coros;
  I18n get i => I18n(store!.lang);

  void _event(String json) {
    final ev = jsonDecode(json) as Map<String, dynamic>;
    final s = store;
    if (s == null) return;
    switch (ev['type']) {
      case 'result':
        final p = _pending.remove(ev['id']);
        if (p != null) {
          if (ev['error'] != null) {
            p.completeError(CxError('${ev['error']}', auth: ev['auth'] == true));
          } else {
            p.complete(ev['result']);
          }
        }
        return;
      case 'opened':
        onToast?.call(i.t('cxOpening'));
      case 'connected':
        c['on'] = true;
        c['err'] = '';
        s.save();
        onToast?.call(i.t('cxConnected'));
        Native.I.call('setCorosBackground', [c['bg'] != false]);
        sync();
      case 'error':
        busy = false;
        c['err'] = '${ev['message'] ?? ''}';
        s.save();
        onToast?.call(i.t('cxErr'));
      case 'disconnected':
        c['on'] = false;
        c['h'] = null;
        s.save();
    }
    s.refresh();
  }

  Future<dynamic> call(String tool, [Map<String, dynamic> args = const {}]) {
    final id = 'c${++_seq}';
    final p = Completer<dynamic>();
    _pending[id] = p;
    Timer(const Duration(seconds: 90), () {
      final q = _pending.remove(id);
      if (q != null) q.completeError(CxError('timeout'));
    });
    Native.I.call('corosCall', [id, tool, jsonEncode(args)]);
    return p.future;
  }

  /* ---------------- conversion ---------------- */

  static dynamic data(dynamic r) {
    if (r is Map && r['structuredContent'] != null) return r['structuredContent'];
    final txt = [
      for (final c in (r is Map ? (r['content'] as List?) ?? [] : []))
        if (c is Map && c['type'] == 'text') c['text']
    ].join('\n');
    try {
      return jsonDecode(txt);
    } catch (_) {}
    final m = RegExp(r'[\[{][\s\S]*[\]}]').firstMatch(txt);
    if (m != null) {
      try {
        return jsonDecode(m.group(0)!);
      } catch (_) {}
    }
    return txt;
  }

  static bool _isLabel(String k) => RegExp(r'^label_?id$', caseSensitive: false).hasMatch(k);

  static List<Map<String, dynamic>> textActs(String txt) {
    final out = <Map<String, dynamic>>[];
    if (!RegExp(r'label\s*_?id', caseSensitive: false).hasMatch(txt)) return out;
    String norm(String k) {
      var x = k.trim().replaceAll(RegExp(r'[*_`#]'), '');
      x = x.replaceAllMapped(RegExp(r'\s+(\w)'), (m) => m.group(1)!.toUpperCase());
      return x.isEmpty ? x : x[0].toLowerCase() + x.substring(1);
    }

    final lines = txt.split(RegExp(r'\r?\n'));
    final tl = lines.where((l) => RegExp(r'^\s*\|.*\|\s*$').hasMatch(l)).toList();
    if (tl.length >= 3) {
      List<String> cells(String l) =>
          l.trim().replaceAll(RegExp(r'^\||\|$'), '').split('|').map((x) => x.trim()).toList();
      final hd = cells(tl[0]).map(norm).toList();
      for (final l in tl.skip(1)) {
        if (RegExp(r'^[\s|:-]+$').hasMatch(l)) continue;
        final c = cells(l), o = <String, dynamic>{};
        for (var k = 0; k < hd.length; k++) {
          if (hd[k].isNotEmpty) o[hd[k]] = k < c.length ? c[k] : null;
        }
        if (o.keys.any((k) => RegExp(r'^labelId$', caseSensitive: false).hasMatch(k))) out.add(o);
      }
      if (out.isNotEmpty) return out;
    }
    var cur = <String, dynamic>{};
    void push() {
      if (cur.keys.any((k) => RegExp(r'^labelId$', caseSensitive: false).hasMatch(k))) out.add(cur);
      cur = <String, dynamic>{};
    }

    final pairRe = RegExp(
        r'([A-Za-z][A-Za-z0-9 _]{0,30}?)\s*[:=]\s*([^,;|\n]+?)(?=\s*(?:[,;|]\s*[A-Za-z][A-Za-z0-9 _]{0,30}?\s*[:=]|$))');
    for (final raw in lines) {
      final l = raw.replaceFirst(RegExp(r'^\s*(?:[-*•]|\d+[.)])\s*'), '');
      final pairs = pairRe.allMatches(l).toList();
      if (pairs.isEmpty) {
        if (l.trim().isEmpty) continue;
        if (RegExp(r'^\s*(?:[-*•]|\d+[.)]|#+)\s').hasMatch(raw) && cur.isNotEmpty) push();
        final dm = RegExp(r'(\d{4}[-/.]\d{2}[-/.]\d{2}|\d{8})').firstMatch(l);
        if (dm != null) {
          cur['date'] = dm.group(1);
          final nm = l.replaceFirst(dm.group(1)!, '').replaceAll(RegExp(r'[#*_`·|,–—-]+'), ' ').trim();
          if (nm.isNotEmpty) cur['name'] = nm;
        }
        continue;
      }
      for (final p in pairs) {
        final kk = norm(p.group(1)!);
        if (cur.containsKey(kk) && cur.keys.any((x) => RegExp(r'^labelId$', caseSensitive: false).hasMatch(x))) push();
        cur[kk] = p.group(2)!.trim();
      }
    }
    push();
    return out;
  }

  static List<Map<String, dynamic>> acts(dynamic v) {
    if (v is String) return textActs(v);
    List<Map<String, dynamic>>? out;
    bool isA(dynamic o) => o is Map && o.keys.any((k) => _isLabel('$k'));
    void walk(dynamic x) {
      if (out != null || x == null) return;
      if (x is List) {
        if (x.any(isA)) {
          out = [for (final o in x) if (isA(o)) Map<String, dynamic>.from(o as Map)];
          return;
        }
        x.forEach(walk);
      } else if (x is Map) {
        x.values.forEach(walk);
      }
    }

    walk(v);
    return out ?? [];
  }

  static double num_(dynamic v) {
    if (v is num) return v.toDouble();
    final m = RegExp(r'-?\d+(\.\d+)?').firstMatch('${v ?? ''}'.replaceFirst(',', '.'));
    return m == null ? double.nan : double.parse(m.group(0)!);
  }

  static List<String> key(Map o, RegExp re, [RegExp? not]) =>
      [for (final k in o.keys) if (re.hasMatch('$k') && !(not != null && not.hasMatch('$k'))) '$k'];

  static RegExp _r(String s) => RegExp(s, caseSensitive: false);

  static double minOf(Map o) {
    final bad = _r(r'start|end|date|stamp|pace|zone|avg|local|happen|create|update|upload|begin|time_?zone|offset');
    final keys = <String>{
      ...key(o, _r(r'dur|elapsed|total.?time|moving.?time|work.?time|sport.?time|active.?time'), bad),
      ...key(o, _r('min'), bad),
      ...key(o, _r(r'^time$|time$'), bad),
    };
    for (final k in keys) {
      final v = o[k];
      double? m;
      if (v is String && !RegExp(r'\d{4}[-/.]\d{2}').hasMatch(v)) {
        if (RegExp(r'^\s*\d+:\d+(:\d+)?\s*$').hasMatch(v)) {
          final p = v.trim().split(':').map(double.parse).toList();
          m = p.length == 3 ? p[0] * 60 + p[1] + p[2] / 60 : p[0] + p[1] / 60;
        } else {
          final h = _r(r'(\d+)\s*h').firstMatch(v), mi = _r(r'(\d+)\s*m(?!s|i?l)').firstMatch(v), se = _r(r'(\d+)\s*s').firstMatch(v);
          if (h != null || mi != null || se != null) {
            m = (h != null ? double.parse(h.group(1)!) * 60 : 0) +
                (mi != null ? double.parse(mi.group(1)!) : 0) +
                (se != null ? double.parse(se.group(1)!) / 60 : 0);
          }
        }
      }
      if (m == null) {
        final n = num_(v);
        if (!n.isFinite || n <= 0 || n >= 1e8) continue;
        m = _r('ms|milli').hasMatch(k)
            ? n / 6e4
            : _r('min').hasMatch(k)
                ? n
                : _r('hour').hasMatch(k)
                    ? n * 60
                    : n / 60;
        if (m > 1440 && m / 1000 <= 1440) m /= 1000;
        if (m > 1440 && m / 100 <= 1440) m /= 100;
      }
      if (m > 0 && m <= 1440) return m;
    }
    return 0;
  }

  static double kmOf(Map o) {
    for (final k in key(o, _r('dist'), _r('avg|pace|rate|per'))) {
      final v = o[k];
      var n = num_(v);
      if (!n.isFinite || n <= 0) continue;
      if (_r('km').hasMatch(k) || _r('km').hasMatch('$v')) {
      } else if (_r(r'(^|[^k])m$|meter|metre').hasMatch(k) || _r(r'\d\s*m\b').hasMatch('$v')) {
        n /= 1000;
      } else if (_r('cm|centi').hasMatch(k)) {
        n /= 1e5;
      } else if (n > 200) {
        n /= 1000;
      }
      if (n > 300 && n / 100 <= 300) n /= 100;
      if (n > 0 && n <= 300) return n;
    }
    return 0;
  }

  static String dateOf(Map o) {
    for (final k in key(o, _r('date|day|start|time'), _r('dur|elapsed|total|pace|end'))) {
      final v = o[k];
      if (v is String) {
        final a = RegExp(r'^(\d{4})[-/.]?(\d{2})[-/.]?(\d{2})').firstMatch(v.trim());
        if (a != null) return '${a[1]}-${a[2]}-${a[3]}';
        final b = RegExp(r'^(\d{2})[/.](\d{2})[/.](\d{4})').firstMatch(v.trim());
        if (b != null) return '${b[3]}-${b[2]}-${b[1]}';
      }
      if (v is num && v > 1e9 && v < 1e14) {
        final d = DateTime.fromMillisecondsSinceEpoch((v > 1e12 ? v : v * 1000).toInt());
        return isoDate(d);
      }
      if (v is num && v > 19000000 && v < 30000000) {
        final s = '${v.toInt()}';
        return '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6, 8)}';
      }
    }
    return '';
  }

  static final _names = <(RegExp, String)>[
    (_r('trail'), 'trail'),
    (_r('run|course|jog'), 'course'),
    (_r('walk|marche'), 'marche'),
    (_r('hik|rando|mountain|mtn|floor climb|trek'), 'rando'),
    (_r('bike|cycl|v[ée]lo|ride|gravel|mtb'), 'velo'),
    (_r('swim|nat|open water'), 'natation'),
    (_r('strength|muscu|weight'), 'muscu'),
    (_r('row'), 'rameur'),
    (_r('xc ski|cross.?country|nordic|fond'), 'skifond'),
    (_r('ski|snowboard'), 'ski'),
    (_r('rope|corde'), 'corde'),
    (_r('box|combat|martial'), 'combat'),
    (_r('basket|football|soccer|padel|pickle|tennis|badminton|frisbee|volley|hand|rugby|squash|golf|skate'), 'sportco'),
    (_r('yoga|pilates|stretch'), 'yoga'),
    (_r('flatwater|kayak|paddle|canoe|sup|whitewater'), 'pagaie'),
    (_r('cardio|hiit|hybrid|elliptic|triathlon|multisport|training|indoor climb|boulder|climb'), 'cardio'),
  ];

  static String codeKind(int c) {
    if ((c >= 100 && c <= 101) || c == 103) return 'course';
    if (c == 102) return 'trail';
    if (c == 104 || c == 105) return 'rando';
    if (c == 900) return 'marche';
    if (c >= 200 && c < 300) return 'velo';
    if (c == 300 || c == 301) return 'natation';
    if (c == 402) return 'muscu';
    if (c == 400 || c == 401 || c >= 10000) return 'cardio';
    if (c == 500 || c == 501) return 'ski';
    if (c == 502) return 'skifond';
    if (c == 700 || c == 701) return 'rameur';
    if (c == 901) return 'corde';
    return 'autre';
  }

  static (String, String) kind(Map o) {
    final nk = key(o, _r(r'sport.*name|^name$|^sport$|^activity$|sportType.*name|mode')).map((k) => o[k]).whereType<String>().firstOrNull ?? '';
    final cv = key(o, _r(r'sport_?type|sport_?code|^sport$')).map((k) => o[k]).firstWhere(
        (v) => v is num || (v is String && RegExp(r'^\d+$').hasMatch(v)),
        orElse: () => 0);
    final code = int.tryParse('$cv'.split('.').first) ?? 0;
    final n = nk.toLowerCase();
    if (n.isNotEmpty) {
      for (final (re, k) in _names) {
        if (re.hasMatch(n)) return (k, nk);
      }
      return ('autre', nk);
    }
    return (codeKind(code), '');
  }

  /// Modes de la montre renommés par l'utilisateur (ex. « Sport(9807) » = ruck) : nom → type d'effort.
  static Map<String, dynamic>? toSession(Map o, String lang, {Map? map, num kg = 10}) {
    final idk = key(o, _r(r'^label_?id$')).firstOrNull;
    if (idk == null) return null;
    final ext = 'coros:${'${o[idk]}'.trim()}';
    final date = dateOf(o);
    if (date.isEmpty) return null;
    var (k, nm) = kind(o);
    final cv = key(o, _r(r'sport_?type|sport_?code')).map((x) => o[x]).firstWhere((v) => RegExp(r'^\d+$').hasMatch('$v'), orElse: () => null);
    final code = int.tryParse('${cv ?? ''}') ?? int.tryParse(RegExp(r'\((\d+)\)').firstMatch(nm)?.group(1) ?? '') ?? 0;
    final mapped = map?[nm];
    if (mapped is String && Catalog.I.fx.containsKey(mapped)) k = mapped;
    final km = jsRound(kmOf(o) * 100) / 100;
    var mn = minOf(o);
    if (km > 0 && mn > 0 && mn / km < (k == 'velo' ? 1 : 2) && mn * 10 / km < (k == 'velo' ? 10 : 25)) mn *= 10;
    final min = jsRound(mn);
    const kmT = ['course', 'trail', 'marche', 'rando'];
    Map<String, dynamic> e;
    final fx = Catalog.I.fx[k];
    if (k == 'ruck') {
      e = {'t': 'ruck', 'km': km, 'kg': kg, 'min': math.max(1, min)};
    } else if (kmT.contains(k) && km > 0) {
      e = {'t': k, 'km': km, 'min': min};
    } else if (k == 'velo') {
      e = km > 0 ? {'t': 'velo', 'km': km, 'min': min} : {'t': 'velo', 'min': math.max(1, min)};
    } else if (k == 'natation' && km > 0) {
      e = {'t': 'natation', 'm': jsRound(km * 1000)};
    } else if (fx != null && fx.fields.length == 1 && fx.fields[0][0] == 'min') {
      e = {'t': k, 'min': math.max(1, min)};
    } else {
      e = {'t': kmT.contains(k) ? 'cardio' : 'autre', 'min': math.max(1, min)};
      // distance gardée pour pouvoir reclasser le mode plus tard (ruck, course…)
      if (km > 0) e['km'] = km;
    }
    return {
      'id': uid(),
      'date': date,
      'title': '${nm.isNotEmpty ? nm : tr(Catalog.I.fx[e['t']]!.name, lang)} · COROS',
      'efforts': [e],
      'rpe': null,
      'notes': '',
      'ext': ext,
      if (code > 0) 'cxSport': code,
    };
  }

  static double? pick(dynamic v, RegExp re) {
    double? last;
    void walk(dynamic x) {
      if (x is List) {
        x.forEach(walk);
        return;
      }
      if (x is! Map) return;
      x.forEach((k, y) {
        if (re.hasMatch('$k') && (y is num || (y is String && RegExp(r'^\s*\d+(\.\d+)?\s*%?\s*$').hasMatch(y)))) {
          last = num_(y);
        } else if (y is Map || y is List) {
          walk(y);
        }
      });
    }

    walk(v);
    return last;
  }

  static bool _absurd(Map e) =>
      numOf(e['min']) > 1440 ||
      numOf(e['km']) > 300 ||
      numOf(e['m']) > 20000 ||
      numOf(e['reps']) > 2000 ||
      numOf(e['s']) > 36000 ||
      (Catalog.I.fx.containsKey(e['t']) ? fxPts(e) : 0) > 5000;

  /// Anciennes séances importées avec des valeurs impossibles : retirées, synchro reculée.
  int repair() {
    final s = store!;
    final bad = s.sessions
        .where((x) => '${x['ext'] ?? ''}'.startsWith('coros:') && (x['efforts'] as List).any((e) => _absurd(e as Map)))
        .toList();
    if (bad.isEmpty) return 0;
    final first = bad.map((x) => x['date'] as String).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    final ids = {for (final x in bad) x['id']};
    (s.st['sessions'] as List).removeWhere((x) => ids.contains((x as Map)['id']));
    final exts = {for (final x in bad) x['ext']};
    (c['skip'] as List).removeWhere(exts.contains);
    if ('${c['last'] ?? ''}'.isEmpty || first.compareTo('${c['last']}') < 0) c['last'] = first;
    c['at'] = 0;
    s.save();
    return bad.length;
  }

  /// Noms des modes COROS importés (pour les associer à un type d'effort).
  List<(String, String)> modes() {
    final out = <String, String>{};
    final map = (c['map'] as Map?) ?? {};
    for (final x in store!.sessions) {
      if (!'${x['ext'] ?? ''}'.startsWith('coros:')) continue;
      final t = '${x['title'] ?? ''}';
      if (!t.endsWith(' · COROS') || x['routine'] != null) continue;
      final nm = t.substring(0, t.length - 8);
      final ef = x['efforts'] as List;
      final ty = ef.isEmpty ? 'autre' : '${(ef[0] as Map)['t']}';
      if (map.containsKey(nm) || ty == 'autre' || ty == 'cardio') out[nm] = '${map[nm] ?? ty}';
    }
    final l = out.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => a.$1.compareTo(b.$1));
    return l;
  }

  /// Associe un mode à un type et réimporte ses activités avec ce type.
  Future<void> remap(String name, String type) async {
    final s = store!;
    final map = (c['map'] ??= <String, dynamic>{}) as Map;
    map[name] = type;
    final old = s.sessions.where((x) => '${x['ext'] ?? ''}'.startsWith('coros:') && x['title'] == '$name · COROS' && x['routine'] == null).toList();
    if (old.isNotEmpty) {
      final first = old.map((x) => x['date'] as String).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
      final ids = {for (final x in old) x['id']};
      (s.st['sessions'] as List).removeWhere((x) => ids.contains((x as Map)['id']));
      if ('${c['last'] ?? ''}'.isEmpty || first.compareTo('${c['last']}') < 0) c['last'] = first;
      c['at'] = 0;
    }
    s.save();
    if (c['on'] == true) await sync();
  }

  List<String>? _trackTools;

  /// Trace GPS d'une activité importée (si le serveur COROS la fournit).
  Future<List<Pt>> trackOf(Map<String, dynamic> sess) async {
    final id = '${sess['ext'] ?? ''}'.replaceFirst('coros:', '');
    if (id.isEmpty) return [];
    if (_trackTools == null) {
      try {
        final tl = await call('tools/list');
        _trackTools = [
          for (final t in (tl is Map ? tl['tools'] as List? : null) ?? [])
            if (RegExp(r'track|gps|route|gpx|trajectory|point', caseSensitive: false).hasMatch('${(t as Map)['name']}')) '${t['name']}'
        ];
      } catch (_) {
        _trackTools = [];
      }
    }
    final title = '${sess['title'] ?? ''}';
    final guess = <int>{
      if (sess['cxSport'] is num) (sess['cxSport'] as num).toInt(),
      if (RegExp(r'\((\d+)\)').hasMatch(title)) int.parse(RegExp(r'\((\d+)\)').firstMatch(title)!.group(1)!),
      ...switch (((sess['efforts'] as List).firstOrNull as Map?)?['t']) {
        'rando' => [104, 105],
        'marche' => [900],
        'course' => [100],
        'trail' => [102],
        'velo' => [200],
        _ => [104, 900, 100],
      },
    };
    final rawL = <String>[];
    // 1) fichier FIT officiel (trace GPS complète ; quota COROS : 50 fichiers par jour)
    for (final sp in guess) {
      try {
        final r = data(await call('queryActivityFitFileDownloadUrls', {'labelId': id, 'sportType': sp, 'limit': 1}));
        final txt = r is String ? r : jsonEncode(r);
        rawL.add('fitUrls/$sp: ${txt.length > 400 ? txt.substring(0, 400) : txt}');
        for (final m in RegExp(r'''https?://[^\s"'<>]+''').allMatches(txt)) {
          final b = await getBytes(m.group(0)!);
          rawL.add('fit: ${b.length} octets');
          final p = parseFit(b);
          if (p.length >= 10) {
            raw = rawL.join('\n');
            return p;
          }
        }
        if (txt.contains('http')) break; // bon sport trouvé, inutile d'essayer les autres
      } on CxError catch (e) {
        if (e.auth) rethrow;
        rawL.add('fitUrls/$sp: ${e.msg}');
      } catch (e) {
        rawL.add('fitUrls/$sp: $e');
      }
    }
    // 2) sinon, outils de détail
    for (final tool in [..._trackTools!, 'getActivityDetail']) {
      for (final sp in guess) {
        try {
          final r = data(await call(tool, {'labelId': id, 'sportType': sp}));
          final txt = r is String ? r : jsonEncode(r);
          rawL.add('$tool/$sp: ${txt.length > 600 ? txt.substring(0, 600) : txt}');
          final p = findTrack(r);
          if (p.length >= 10) {
            raw = rawL.join('\n');
            return p;
          }
        } on CxError catch (e) {
          if (e.auth) rethrow;
          rawL.add('$tool/$sp: ${e.msg}');
        } catch (e) {
          rawL.add('$tool/$sp: $e');
        }
      }
    }
    raw = rawL.join('\n');
    return [];
  }

  int migrate() {
    var n = 0;
    for (final x in store!.sessions) {
      final ef = x['efforts'] as List;
      if (!'${x['ext'] ?? ''}'.startsWith('coros:') || ef.length != 1 || (ef[0] as Map)['t'] != 'ruck') continue;
      final nm = '${x['title'] ?? ''}'.toLowerCase();
      final k = _r('walk|marche').hasMatch(nm)
          ? 'marche'
          : _r('hik|rando|mountain|mtn|climb|trek').hasMatch(nm)
              ? 'rando'
              : null;
      if (k == null) continue;
      final e = ef[0] as Map;
      x['efforts'] = [
        <String, dynamic>{'t': k, 'km': numOf(e['km']), 'min': numOf(e['min'])}
      ];
      n++;
    }
    if (n > 0) store!.save();
    return n;
  }

  /* ---------------- routine pompes validée par la montre ---------------- */

  static int? hourOf(Map o) {
    for (final k in key(o, _r('start|date|time|begin'), _r('dur|elapsed|total|pace|end|zone'))) {
      final v = o[k];
      if (v is num && v > 1e9 && v < 1e14) return DateTime.fromMillisecondsSinceEpoch((v > 1e12 ? v : v * 1000).toInt()).hour;
      if (v is String) {
        final m = RegExp(r'(?:^|[T\s])(\d{1,2}):(\d{2})').firstMatch(v);
        if (m != null && int.parse(m[1]!) < 24) return int.parse(m[1]!);
      }
    }
    return null;
  }

  Future<int?> reps(Map o) async {
    try {
      final idk = key(o, _r(r'^label_?id$')).first;
      final cv = key(o, _r(r'sport_?type|sport_?code')).map((k) => o[k]).firstWhere(
          (v) => RegExp(r'^\d+$').hasMatch('$v'),
          orElse: () => 402);
      final v = data(await call('getActivityDetail', {'labelId': '${o[idk]}', 'sportType': int.parse('$cv')}));
      var n = pick(v, _r(r'total.?reps?|reps?.?total|total.?repetitions?'));
      if (n == null) {
        double sum = 0;
        void walk(dynamic x) {
          if (x is List) {
            x.forEach(walk);
            return;
          }
          if (x is! Map) return;
          x.forEach((k, y) {
            if (_r(r'^(reps?|repetitions?)$').hasMatch('$k') && y is num) {
              sum += y;
            } else if (y is Map || y is List) {
              walk(y);
            }
          });
        }

        walk(v);
        if (sum > 0) n = sum;
      }
      return n != null && n > 0 && n < 1000 ? jsRound(n) : null;
    } on CxError catch (e) {
      if (e.auth) rethrow;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// "merged" si l'activité complète un créneau validé à la main, "slot" si elle devient le créneau.
  Future<String?> routineFrom(Map<String, dynamic> sess, Map o) async {
    final s = store!;
    final r = s.routine;
    final e = (sess['efforts'] as List)[0] as Map;
    if (r['on'] != true || r['coros'] != true || e['t'] != 'muscu' || numOf(e['min']) > 20) return null;
    final d = rtDone(s, sess['date'] as String);
    var h = hourOf(o);
    if (h == null && sess['date'] == isoDate(DateTime.now())) h = DateTime.now().hour;
    String? sl = h == null ? null : (h < 12 ? 'am' : (h >= 16 ? 'pm' : null));
    sl ??= !(d.am != null && d.am!['ext'] != null) ? 'am' : 'pm';
    final cur = sl == 'am' ? d.am : d.pm;
    if (cur != null && cur['ext'] != null) sl = sl == 'am' && !(d.pm != null && d.pm!['ext'] != null) ? 'pm' : null;
    if (sl == null) return null;
    final n = (await reps(o)) ?? (r['n'] as num).toInt();
    final title = '${i.t(sl == 'am' ? 'rtAmT' : 'rtPmT')} · COROS';
    final man = sl == 'am' ? d.am : d.pm;
    if (man != null && man['ext'] == null) {
      man['ext'] = sess['ext'];
      man['title'] = title;
      man['efforts'] = [
        <String, dynamic>{'t': 'pompes', 'reps': n}
      ];
      return 'merged';
    }
    sess['efforts'] = [
      <String, dynamic>{'t': 'pompes', 'reps': n}
    ];
    sess['title'] = title;
    sess['routine'] = sl;
    return 'slot';
  }

  Future<int> importActs(List<Map<String, dynamic>> list) async {
    final s = store!;
    var added = 0;
    final skip = (c['skip'] as List?) ?? [];
    for (final o in list) {
      final x = toSession(o, s.lang, map: c['map'] as Map?, kg: (c['kg'] as num?) ?? 10);
      if (x == null || skip.contains(x['ext']) || s.sessions.any((y) => y['ext'] == x['ext'])) continue;
      if (await routineFrom(x, o) == 'merged') {
        added++;
        continue;
      }
      (s.st['sessions'] as List).add(x);
      added++;
    }
    return added;
  }

  Future<void> health() async {
    final h = <String, dynamic>{...((c['h'] as Map?) ?? {})};
    Future<void> g(String tool, Map<String, dynamic> args, String k, RegExp re) async {
      try {
        final n = pick(data(await call(tool, args)), re);
        if (n != null && n.isFinite) h[k] = jsRound(n);
      } on CxError catch (e) {
        if (e.auth) rethrow;
      } catch (_) {}
    }

    await g('queryRecoveryStatus', {}, 'rec', _r('recover|percent|pct'));
    await g('queryFitnessAssessmentOverview', {}, 'vo2', _r('vo2'));
    await g('queryRestingHeartRate', {'days': 3}, 'rhr', _r(r'rest|rhr|^value$|^hr$'));
    if (h.isNotEmpty) {
      h['at'] = DateTime.now().millisecondsSinceEpoch;
      c['h'] = h;
    }
  }

  static String ymd(DateTime d) => isoDate(d).replaceAll('-', '');

  Future<void> sync() async {
    final s = store;
    if (s == null || !has || busy) return;
    busy = true;
    s.refresh();
    final end = DateTime.now();
    DateTime start;
    final last = '${c['last'] ?? ''}';
    if (last.isNotEmpty) {
      final d = parseDate(last);
      start = DateTime(d.year, d.month, d.day - 3);
    } else if (c['first'] == 'year') {
      start = DateTime(end.year, 1, 1);
    } else {
      start = DateTime(end.year, end.month, end.day - ((c['first'] as num?) ?? 30).toInt());
    }
    var added = 0, found = 0;
    final rawL = <String>[];
    try {
      for (var a = start; !a.isAfter(end); a = DateTime(a.year, a.month, a.day + 14)) {
        var b = DateTime(a.year, a.month, a.day + 13);
        if (b.isAfter(end)) b = end;
        final r = await call('querySportRecords', {
          'startDate': ymd(a),
          'endDate': ymd(b),
          'sportTypeCodes': [65535],
          'minDistanceKm': 0,
          'maxDistanceKm': 0,
          'minDurationMinutes': 0,
          'maxDurationMinutes': 0,
          'maxAveragePace': '',
          'locationKeyword': '',
          'limit': 50,
        });
        final v = data(r);
        rawL.add(v is String ? v : jsonEncode(v));
        final ac = acts(v);
        found += ac.length;
        added += await importActs(ac);
      }
      c['last'] = isoDate(DateTime.now());
      c['at'] = DateTime.now().millisecondsSinceEpoch;
      c['err'] = '';
      c['res'] = {'found': found, 'added': added, 'chars': rawL.join().length};
      await health();
      onToast?.call(added > 0 ? i.tn('cxAdded', added) : i.t('cxNone'));
      if (added > 0) {
        // tracés GPS des nouvelles séances, puis records battus sur les segments
        unawaited(Gps.I.autoNew().then((prs) {
          if (prs.isNotEmpty) {
            onToast?.call(s.lang == 'fr'
                ? '🏆 Nouveau record sur « ${prs.first} »${prs.length > 1 ? ' (+${prs.length - 1})' : ''}'
                : '🏆 New record on “${prs.first}”${prs.length > 1 ? ' (+${prs.length - 1})' : ''}');
          }
        }));
      }
    } on CxError catch (e) {
      c['err'] = e.msg;
      if (e.auth) c['on'] = false;
      onToast?.call(e.auth ? i.t('cxReauth') : i.t('cxErr'));
    } catch (e) {
      c['err'] = '$e';
      onToast?.call(i.t('cxErr'));
    }
    final rw = rawL.join('\n');
    raw = rw.length > 4000 ? rw.substring(0, 4000) : rw;
    busy = false;
    s.save();
  }

  /// Séances arrivées par la synchro en arrière-plan (CorosJob.java).
  Future<int> pending() async {
    final s = store!;
    List arr = [];
    try {
      arr = jsonDecode(await Native.I.str('takeCorosPending').then((v) => v.isEmpty ? '[]' : v)) as List;
    } catch (_) {}
    var n = 0;
    for (final r in arr) {
      try {
        n += await importActs(acts(data(jsonDecode(r as String))));
      } catch (_) {}
    }
    if (n > 0) {
      s.save();
      onToast?.call(i.tn('cxAdded', n));
    }
    return n;
  }

  /// À l'ouverture : état de la connexion et synchro si la dernière date de plus de 6 h.
  Future<void> check() async {
    final s = store;
    if (s == null || !has) return;
    final cs = await Native.I.corosState();
    final connected = cs['connected'] == true;
    if (c['on'] == true && !connected) {
      c['on'] = false;
      s.save();
      return;
    }
    if (c['on'] != true && connected) {
      c['on'] = true;
      c['err'] = '';
      s.save();
      onToast?.call(i.t('cxConnected'));
      Future.delayed(const Duration(milliseconds: 500), sync);
      return;
    }
    if (c['on'] == true && c['auto'] != false && DateTime.now().millisecondsSinceEpoch - ((c['at'] as num?) ?? 0) > 6 * 3600000) {
      Future.delayed(const Duration(milliseconds: 800), sync);
    }
  }

  String lastTxt() {
    final a = (c['at'] as num?) ?? 0;
    if (a == 0) return i.t('cxNever');
    final m = jsRound((DateTime.now().millisecondsSinceEpoch - a) / 6e4);
    final fr = store!.lang == 'fr';
    final d = m < 2
        ? i.t('cxAgo')
        : m < 60
            ? (fr ? 'il y a $m min' : '$m min ago')
            : m < 1440
                ? (fr ? 'il y a ${jsRound(m / 60)} h' : '${jsRound(m / 60)} h ago')
                : i.dShort(isoDate(DateTime.fromMillisecondsSinceEpoch(a.toInt())));
    return i.t('cxLast', {'d': d});
  }

  /* ---------------- envoi d'une course sur la montre (essai) ---------------- */

  static dynamic _res(dynamic s, Map root) {
    var g = 0;
    while (s is Map && s[r'$ref'] != null && g++ < 10) {
      dynamic x = root;
      for (final p in '${s[r'$ref']}'.replaceFirst(RegExp(r'^#/'), '').split('/')) {
        x = x is Map ? x[p] : null;
      }
      s = x;
    }
    return s;
  }

  static final _keep = _r('name|title|desc|sport|step|section|exercise|segment|interval|duration|time|target|type|repeat|content|unit');

  static dynamic build(dynamic sch0, Map ctx, String name, Map root, bool req) {
    dynamic sch = _res(sch0, root);
    if (sch is! Map) return null;
    if (sch['allOf'] is List) {
      final m = <String, dynamic>{};
      for (final x in sch['allOf'] as List) {
        final r = _res(x, root);
        if (r is Map) m.addAll(Map<String, dynamic>.from(r));
      }
      sch = m;
    }
    final alt = (sch['oneOf'] ?? sch['anyOf']) as List?;
    if (alt != null) {
      final pickS = alt.firstWhere((x) => (_res(x, root) as Map?)?['type'] != 'null', orElse: () => alt.first);
      return build(pickS, ctx, name, root, req);
    }
    final n = name.toLowerCase(), h = '$n ${'${sch['description'] ?? ''}'.toLowerCase()}';
    if (sch.containsKey('const')) return sch['const'];
    final step = ctx['step'] as Map?;
    const kw = {'warmup': 'warm', 'work': 'work|run|active|interval|train|main', 'rest': 'rest|recover|jog|easy', 'cooldown': 'cool'};
    final want0 = _r('sport').hasMatch(h)
        ? 'run'
        : _r('target|goal|end|limit|condition').hasMatch(h)
            ? 'time|duration'
            : step != null && _r('type|kind|phase|intensity').hasMatch(h)
                ? kw[step['kind']]
                : null;
    int? dnum(String? w) {
      if (w == null) return null;
      final d = '${sch['description'] ?? ''}';
      final m = RegExp('(\\d+)\\s*[=:\\-–)]?\\s*(?:\\w+\\s)?(?:$w)', caseSensitive: false).firstMatch(d) ??
          RegExp('(?:$w)\\w*\\s*[=:\\-–(]?\\s*(\\d+)', caseSensitive: false).firstMatch(d);
      return m == null ? null : int.parse(m.group(1)!);
    }

    if (sch['enum'] is List) {
      final en = sch['enum'] as List;
      if (want0 != null) {
        final re = _r(want0);
        for (final v in en) {
          if (re.hasMatch('$v')) return v;
        }
      }
      return en.isEmpty ? null : en.first;
    }
    final ty0 = sch['type'];
    final ty = ty0 is List ? ty0.firstWhere((t) => t != 'null', orElse: () => null) : ty0;
    if (ty == 'object' || sch['properties'] != null) {
      final o = <String, dynamic>{};
      final rq = {...((sch['required'] as List?) ?? [])};
      ((sch['properties'] as Map?) ?? {}).forEach((k, v) {
        if (!rq.contains(k) && !_keep.hasMatch('$k')) return;
        final x = build(v, ctx, '$k', root, rq.contains(k));
        if (x != null) o['$k'] = x;
      });
      return o;
    }
    if (ty == 'array') {
      if (_r('step|section|exercise|segment|interval|item|program|part|block|content').hasMatch(h) && step == null) {
        final it = (_res(sch['items'], root) as Map?) ?? {};
        final inner = ((it['properties'] as Map?) ?? {}).entries.any((e) =>
            _r('step|exercise|segment|interval|item|block').hasMatch('${e.key}') && (_res(e.value, root) as Map?)?['type'] == 'array');
        final nn = n.replaceFirst(RegExp(r's$'), '');
        if (inner) return [build(it, ctx, nn, root, true)];
        return [for (final st in ctx['steps'] as List) build(it, {...ctx, 'step': st}, nn, root, true)];
      }
      return req ? [] : null;
    }
    if (ty == 'integer' || ty == 'number') {
      if (want0 != null && dnum(want0) != null) return dnum(want0);
      if (_r('sport').hasMatch(h)) return 1;
      final sec = (step?['sec'] as num?)?.toInt() ?? 0;
      if (step != null && _r('duration|time|second|value|target').hasMatch(h) && !_r('type|unit').hasMatch(h)) {
        return _r('ms|milli').hasMatch(h)
            ? sec * 1000
            : (_r('minute').hasMatch(h) && !_r('second').hasMatch(h) ? jsRound(sec / 60) : sec);
      }
      if (_r('repeat|times|loop|count|round').hasMatch(h)) return 1;
      if (_r('date|day').hasMatch(h)) return int.tryParse('${ctx['date']}');
      if (step != null && _r('type|kind').hasMatch(h)) return {'warmup': 1, 'work': 2, 'rest': 3, 'cooldown': 4}[step['kind']] ?? 2;
      return sch['default'] ?? (req ? (sch['minimum'] ?? 0) : null);
    }
    if (ty == 'string') {
      if (_r('name|title').hasMatch(h)) return step != null ? step['label'] : ctx['name'];
      if (_r('desc|note|overview|remark|intro').hasMatch(h)) return step != null ? '' : ctx['desc'];
      if (_r('date|day').hasMatch(h)) return ctx['date'];
      if (_r('sport').hasMatch(h)) return 'running';
      if (step != null && _r('type|kind|phase').hasMatch(h)) return step['kind'];
      if (step != null && _r('duration|time').hasMatch(h)) {
        final sec = (step['sec'] as num).toInt();
        return '${sec ~/ 60}:${pad2(sec % 60)}';
      }
      return sch['default'] ?? (req ? '' : null);
    }
    if (ty == 'boolean') return sch['default'] ?? (req ? false : null);
    return sch['default'];
  }

  DateTime nextDay() {
    final days = ((store!.notif['prog'] as Map)['days'] as List?) ?? [];
    var d = DateTime.now();
    for (var k = 0; k < 8; k++) {
      if (days.isEmpty || days.contains(d.weekday % 7)) return d;
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return DateTime.now();
  }

  Future<void> pushToWatch(int w, int k) async {
    final s = store!;
    final steps = Prog(s).runSteps(w, k, s.lang);
    if (steps == null || !has || c['on'] != true) return;
    final day = nextDay(), date = ymd(day);
    try {
      if (schema == null) {
        final tl = await call('tools/list');
        final tool = ((tl is Map ? tl['tools'] as List? : null) ?? []).firstWhere((x) => (x as Map)['name'] == 'createScheduledWorkout',
            orElse: () => null);
        if (tool == null) throw CxError('createScheduledWorkout ?');
        schema = Map<String, dynamic>.from(((tool as Map)['inputSchema'] as Map?) ?? {});
      }
      final root = schema!;
      final cs = ((root['properties'] as Map?) ?? {})['course'];
      if (cs == null) throw CxError('course ?');
      var nm = 'R365 S${w + 1}.${k + 1} ${tr(Content.I.psn[k], s.lang)}';
      if (nm.length > 32) nm = nm.substring(0, 32);
      final course = build(cs, {
        'steps': steps,
        'date': date,
        'name': nm,
        'desc': i.fe('Séance du programme Ruck 365', 'Ruck 365 program session'),
      }, 'course', root, true);
      String cut(String x, int n) => x.length > n ? x.substring(0, n) : x;
      raw = 'createScheduledWorkout\nschema: ${cut(jsonEncode(cs), 1500)}\ncourse: ${cut(jsonEncode(course), 1500)}';
      final r = await call('createScheduledWorkout', {'date': date, 'course': course});
      raw += '\nréponse: ${cut(jsonEncode(r), 800)}';
      if (r is Map && r['isError'] == true) throw CxError('${data(r)}');
      onToast?.call(i.fe('Envoyée sur la montre pour le ${i.dShort(isoDate(day))}', 'Sent to your watch for ${i.dShort(isoDate(day))}'));
    } catch (e) {
      final m = '$e';
      c['err'] = i.fe('Envoi sur la montre : ', 'Send to watch: ') + (m.length > 200 ? m.substring(0, 200) : m);
      s.save();
      onToast?.call(i.fe('La montre a refusé la séance : envoie-moi le journal technique',
          'The watch rejected the session: send me the technical log'));
    }
  }
}
