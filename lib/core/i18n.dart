/// Textes FR/EN, mêmes clés que la v2.
library;

import 'catalog.dart';
import 'fmt.dart';

class I18n {
  final String lang;
  const I18n(this.lang);

  dynamic _raw(String k) {
    final d = Catalog.I.dict;
    return (d[lang] as Map)[k] ?? (d['fr'] as Map)[k] ?? k;
  }

  /// Texte avec variables {x}. Le "(s)" disparaît (singulier).
  String t(String k, [Map<String, Object?> v = const {}]) {
    final r = _raw(k);
    if (r is! String) return r.toString();
    var s = r;
    v.forEach((x, y) => s = s.split('{$x}').join('$y'));
    return s.replaceAll('(s)', '');
  }

  /// Texte au pluriel : {n} remplacé, "(s)" → "s" si n > 1.
  String tn(String k, num n, [Map<String, Object?> v = const {}]) {
    final r = _raw(k);
    var s = r is String ? r : r.toString();
    v.forEach((x, y) => s = s.split('{$x}').join('$y'));
    s = s.split('{n}').join(fmtN(n, lang));
    return s.replaceAll('(s)', n > 1 ? 's' : '');
  }

  List<String> list(String k) {
    final r = _raw(k);
    return r is List ? [for (final x in r) x.toString()] : <String>[];
  }

  String tr(dynamic o) => trOf(o, lang);

  /// Petit raccourci pour les textes écrits directement en FR/EN.
  String fe(String fr, String en) => lang == 'fr' ? fr : en;

  String n(num v) => fmtN(v, lang);
  String dec(num v) => fmtDec(v, lang);

  String dShort(String date) {
    final d = parseDate(date);
    final m = list('months');
    final mn = m.length > d.month - 1 ? m[d.month - 1] : '${d.month}';
    return lang == 'fr' ? '${d.day} $mn' : '$mn ${d.day}';
  }
}

String trOf(dynamic o, String lang) => tr(o, lang);
