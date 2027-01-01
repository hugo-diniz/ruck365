/// Ce qui suit chaque enregistrement : notifications Android, widget, liste des activités
/// COROS déjà connues (pour la synchro en arrière-plan) et sauvegarde hebdomadaire.
library;

import 'plan.dart';
import 'gps.dart' show fullExport;
import 'dart:async';
import 'dart:convert';

import 'coros.dart';
import 'features.dart';
import 'fmt.dart';
import 'i18n.dart';
import 'native.dart';
import 'store.dart';

class Hooks {
  static final Hooks I = Hooks._();
  Hooks._();
  Store? s;
  Timer? _t;
  String _plan = '', _state = '', _widget = '', _known = '';
  void Function(String msg)? onToast;

  void attach(Store store) {
    s = store;
    store.addListener(() {
      _t?.cancel();
      _t = Timer(const Duration(milliseconds: 800), run);
    });
  }

  /// Chaque étape à part : une erreur dans l'une (plan, Avent…) n'empêche plus de
  /// programmer les rappels ; elle est gardée pour l'écran de diagnostic.
  void _safe(String what, void Function() f) {
    try {
      f();
    } catch (e) {
      notifErr = '$what : $e';
      if (Native.I.available) Native.I.call('log', ['$what : $e']);
    }
  }

  void run() {
    final st = s;
    if (st == null) return;
    _safe('validation auto', () {
      if (Plan(st).autoMatch()) {
        st.save();
        onToast?.call(st.lang == 'fr' ? 'Séance du plan validée avec ta sortie ✓' : 'Plan session validated with your outing ✓');
      }
    });
    _safe('Avent', () {
      final auto = st.f('advent') ? adventAuto(st) : <int>[];
      if (auto.isNotEmpty) {
        st.save();
        final fr = st.lang == 'fr';
        onToast?.call(fr ? "Porte ${auto.join(', ')} de l'Avent validée avec ta séance du jour" : 'Advent door ${auto.join(', ')} done with your session of the day');
      }
    });
    if (!Native.I.available) return;
    _safe('rappels', () {
      final p = jsonEncode(notifPlan(st));
      if (p != _plan) {
        _plan = p;
        Native.I.call('setNotifs', [p]);
      }
    });
    _safe('état des rappels', () {
      final ns = jsonEncode(notifState(st));
      if (ns != _state) {
        _state = ns;
        Native.I.call('markState', [ns]);
      }
    });
    _safe('widget', () {
      final w = jsonEncode(widgetData(st));
      if (w != _widget) {
        _widget = w;
        Native.I.call('setWidget', [w]);
      }
    });
    _safe('COROS', () {
      final k = [
        for (final x in st.sessions)
          if ('${x['ext'] ?? ''}'.startsWith('coros:')) '${x['ext']}'.substring(6),
        for (final x in (st.coros['skip'] as List?) ?? []) '$x'.replaceFirst('coros:', ''),
      ].join(',');
      if (k != _known) {
        _known = k;
        Native.I.call('setCorosKnown', [k]);
      }
    });
  }

  /// Force la reprogrammation de tous les rappels (bouton du diagnostic).
  void rearm() {
    _plan = '';
    _state = '';
    run();
  }

  /// Validations faites depuis le widget (routine matin / soir).
  Future<int> widgetActions() async {
    final st = s!;
    final a = await Native.I.str('takeWidgetActions');
    var n = 0;
    for (final it in a.split(';')) {
      final p = it.split('@');
      if (p.length != 2 || !(p[0] == 'am' || p[0] == 'pm')) continue;
      final r = rtDone(st, p[1]);
      if ((p[0] == 'am' ? r.am : r.pm) != null) continue;
      (st.st['sessions'] as List).add(<String, dynamic>{
        'id': uid(),
        'date': p[1],
        'title': I18n(st.lang).t(p[0] == 'am' ? 'rtAmT' : 'rtPmT'),
        'efforts': [
          <String, dynamic>{'t': 'pompes', 'reps': st.routine['n']}
        ],
        'rpe': null,
        'notes': '',
        'routine': p[0],
      });
      n++;
    }
    if (n > 0) st.save();
    return n;
  }

  /// Sauvegarde dans Téléchargements/Ruck365 (une fois par semaine, ou à la demande).
  Future<String> backup({bool force = false}) async {
    final st = s!;
    final b = st.m('backup');
    if (!force && (b['auto'] == false || DateTime.now().millisecondsSinceEpoch - ((b['at'] as num?) ?? 0) < 7 * 86400000 || st.sessions.isEmpty)) {
      return '';
    }
    final p = await Native.I.str('backupFile', ['ruck365-${isoDate(DateTime.now())}.json', await fullExport(st)]);
    if (p.isNotEmpty) {
      b['at'] = DateTime.now().millisecondsSinceEpoch;
      b['path'] = p;
      st.save();
    }
    return p;
  }

  Future<void> onResume() async {
    if (s == null) return;
    await widgetActions();
    await Coros.I.pending();
    await Coros.I.check();
  }
}

