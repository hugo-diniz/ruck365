/// État de l'app : un seul fichier JSON, le même que la v2 (files/state.json).
/// La v3 relit donc directement les données de la v2 au premier lancement, et
/// garde les champs qu'elle n'utilise pas encore (COROS, Ruck Me, programme…).
library;

import 'offline.dart' show tilesRoot;
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const native = MethodChannel('ruck365/native');

/// Valeurs par défaut (copie JSON : cartes et listes modifiables de type dynamic).
Map<String, dynamic> defaults() => jsonDecode(jsonEncode(_defaults())) as Map<String, dynamic>;

Map<String, dynamic> _defaults() => {
      'v': 2,
      'me': {'name': '', 'sex': 'H', 'age': 25, 'bw': 75, 'goal': 'osce', 'id': ''},
      'sessions': <dynamic>[],
      'tests': <dynamic>[],
      'friends': <String, dynamic>{},
      'advent': {'done': <String, dynamic>{}, 'kg': 10},
      'theme': 'auto',
      'lang': 'auto',
      'haptic': true,
      'weekGoal': 3,
      'dayGoal': 5,
      'rem': {'on': false, 'h': 18, 'm': 30},
      'icon': 'classic',
      'wallet': {'mv': <dynamic>[], 'goals': <dynamic>[], 'perks': null, 'cur': r'$'},
      'backup': {'auto': true, 'at': 0, 'path': ''},
      'feat': {'wallet': true, 'rank': false},
      'accent': 'red',
      'notif': {
        'advent': {'on': true, 't': '12:00'},
        'prog': {'on': true, 'days': [1, 3, 5], 't': '18:00'},
        'week': {'on': true, 'day': 6, 't': '17:00'},
      },
      'routine': {'on': true, 'n': 25, 'am': '07:30', 'pm': '21:00', 'rem': true, 'coros': true},
      'coros': {
        'on': false,
        'region': '',
        'first': 30,
        'last': '',
        'at': 0,
        'walkRuck': true,
        'kg': 10,
        'auto': true,
        'skip': <dynamic>[],
        'h': null,
      },
    };

/// Fusion comme la v2 : les sous-objets connus sont complétés par les valeurs par défaut.
Map<String, dynamic> mergeState(Map<String, dynamic>? s) {
  final d = defaults();
  if (s == null || !(s['v'] == 1 || s['v'] == 2)) return d;
  final out = <String, dynamic>{...d, ...s};
  for (final k in ['me', 'advent', 'rem', 'wallet', 'coros', 'routine', 'notif', 'backup', 'feat']) {
    out[k] = <String, dynamic>{...(d[k] as Map), ...((s[k] as Map?) ?? {})};
  }
  out['sessions'] = List<dynamic>.from((s['sessions'] as List?) ?? []);
  out['tests'] = List<dynamic>.from((s['tests'] as List?) ?? []);
  final notif = out['notif'] as Map<String, dynamic>;
  notif['advent'] ??= {'on': true, 't': '12:00'};
  out['friends'] = Map<String, dynamic>.from((s['friends'] as Map?) ?? {});
  out['v'] = 2;
  final me = out['me'] as Map<String, dynamic>;
  if (me['goal'] == 'mar3') me['goal'] = 'inf';
  return out;
}

class Store extends ChangeNotifier {
  Map<String, dynamic> st = defaults();
  File? _file;
  Timer? _t;
  bool loaded = false;
  bool fromV2 = false;
  bool fresh = true;

  Map<String, dynamic> get me => st['me'] as Map<String, dynamic>;
  List<Map<String, dynamic>> get sessions => [for (final s in st['sessions'] as List) (s as Map).cast<String, dynamic>()];
  List<Map<String, dynamic>> get tests => [for (final s in st['tests'] as List) (s as Map).cast<String, dynamic>()];
  Map<String, dynamic> get feat => st['feat'] as Map<String, dynamic>;

  /// Modules activés par défaut, sauf ceux listés ici.
  static const featOff = {'rank'};

  /// Dépendances : un module ne marche que si celui dont il dépend est actif.
  static const featNeeds = {
    'voice': ['gps'],
    'segs': ['gps'],
    'best': ['gps'],
    'heat': ['gps', 'hike'],
    'hr': ['gps'],
    'kcal': ['gps'],
    'nearby': ['rank'],
  };

  /// Module actif ? (réglé dans Réglages › Modules)
  bool f(String k) {
    for (final n in featNeeds[k] ?? const <String>[]) {
      if (!f(n)) return false;
    }
    final v = feat[k];
    return v == null ? !featOff.contains(k) : v != false;
  }

  /// Version militaire (barèmes des sélections, onglet Prêt ?, programme 12 semaines) ou civile.
  /// Les comptes d'avant ce choix restent en militaire.
  bool get mil => st['mode'] != 'civ';
  Map<String, dynamic> m(String k) => (st[k] ??= <String, dynamic>{}) as Map<String, dynamic>;
  Map<String, dynamic> get coros => m('coros');
  Map<String, dynamic> get routine => m('routine');
  Map<String, dynamic> get notif => m('notif');
  Map<String, dynamic> get wallet => m('wallet');
  Map<String, dynamic> get advent => m('advent');
  Map<String, dynamic>? get prog => st['prog'] as Map<String, dynamic>?;

  String get lang {
    final l = st['lang'] as String? ?? 'auto';
    if (l != 'auto') return l;
    return PlatformDispatcher.instance.locale.languageCode == 'fr' ? 'fr' : 'en';
  }

  Future<void> load() async {
    try {
      final dir = await native.invokeMethod<String>('filesDir');
      if (dir != null) {
        _file = File('$dir/state.json');
        tilesRoot = dir;
        if (await _file!.exists()) {
          fresh = false;
          final raw = await _file!.readAsString();
          final j = jsonDecode(raw);
          if (j is Map<String, dynamic>) {
            st = mergeState(j);
            fromV2 = !(j['v3'] == true);
          }
        }
      }
    } catch (e) {
      debugPrint('load: $e');
    }
    loaded = true;
    notifyListeners();
  }

  void refresh() => notifyListeners();

  /// À appeler après chaque modification : rafraîchit l'écran et écrit le fichier peu après.
  void save() {
    st['v3'] = true;
    notifyListeners();
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 400), flush);
  }

  Future<void> flush() async {
    final f = _file;
    if (f == null) return;
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(st), flush: true);
      await tmp.rename(f.path);
    } catch (e) {
      debugPrint('save: $e');
    }
  }

  void upsert(String list, Map<String, dynamic> item) {
    final l = st[list] as List;
    final i = l.indexWhere((x) => (x as Map)['id'] == item['id']);
    if (i >= 0) {
      l[i] = item;
    } else {
      l.add(item);
    }
    save();
  }

  Map<String, dynamic>? remove(String list, String id) {
    final l = st[list] as List;
    final i = l.indexWhere((x) => (x as Map)['id'] == id);
    if (i < 0) return null;
    final old = (l.removeAt(i) as Map).cast<String, dynamic>();
    save();
    return old;
  }

  /// Remplace tout par une sauvegarde (export de la v2 ou de la v3).
  bool importJson(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic> || !(j['v'] == 1 || j['v'] == 2) || j['sessions'] is! List) return false;
      st = mergeState(j);
      save();
      return true;
    } catch (_) {
      return false;
    }
  }

  String exportJson() => jsonEncode(st);
}
