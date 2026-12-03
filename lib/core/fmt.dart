/// Petits outils de format, identiques à la v2 (même arrondi, même découpage).
library;

String pad2(int n) => n.toString().padLeft(2, '0');

String isoDate(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';

DateTime parseDate(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Semaine ISO "2026-W49", même calcul que la v2.
String isoWeek(DateTime d) {
  final x = DateTime.utc(d.year, d.month, d.day);
  final day = x.weekday; // lundi = 1 … dimanche = 7
  final th = x.add(Duration(days: 4 - day));
  final y = th.year;
  final jan1 = DateTime.utc(y, 1, 1);
  final w = (((th.difference(jan1).inDays) + 1) / 7).ceil();
  return '$y-W${pad2(w)}';
}

String uid() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = (DateTime.now().microsecond * 7919 % 1679616).toRadixString(36).padLeft(4, '0');
  return '$t$r';
}

/// Arrondi comme Math.round en JavaScript (vers +∞ à 0,5).
int jsRound(num n) => (n + 0.5).floor();

String _group(String digits, String sep) {
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(sep);
    b.write(digits[i]);
  }
  return b.toString();
}

/// Nombre entier avec séparateur de milliers (espace fine en français, virgule en anglais).
String fmtN(num n, String lang) {
  final v = jsRound(n);
  final neg = v < 0;
  final s = _group(v.abs().toString(), lang == 'fr' ? ' ' : ',');
  return neg ? '-$s' : s;
}

String _fmtFrac(num n, int dec, String lang) {
  var m = 1;
  for (var i = 0; i < dec; i++) {
    m *= 10;
  }
  final r = jsRound(n * m) / m;
  final neg = r < 0;
  final a = r.abs();
  final ip = a.floor();
  var frac = ((a - ip) * m).round();
  var s = _group(ip.toString(), lang == 'fr' ? ' ' : ',');
  if (frac > 0) {
    var fs = frac.toString().padLeft(dec, '0');
    while (fs.endsWith('0')) {
      fs = fs.substring(0, fs.length - 1);
    }
    s += (lang == 'fr' ? ',' : '.') + fs;
  }
  return (neg ? '-' : '') + s;
}

String fmtDec(num n, String lang) => _fmtFrac(n, 1, lang);
String fmtDec2(num n, String lang) => _fmtFrac(n, 2, lang);

/// "12:40" → 760 s, "2:55:00" → 10500 s ; accepte 12'40, 12h40, 12:40,5.
double parseTime(String s) {
  var x = s.trim().replaceAll(RegExp(r'h', caseSensitive: false), ':');
  x = x.replaceAll(RegExp(r"[’'′]"), ':').replaceAll(RegExp(r'["″]'), '').replaceAll(',', '.');
  if (x.isEmpty) return double.nan;
  final parts = x.split(':').where((e) => e.isNotEmpty).toList();
  double acc = 0;
  for (final p in parts) {
    final v = double.tryParse(p);
    if (v == null) return double.nan;
    acc = acc * 60 + v;
  }
  return acc;
}

String fmtTime(num sec) {
  final s0 = jsRound(sec);
  final h = s0 ~/ 3600, m = (s0 % 3600) ~/ 60, s = s0 % 60;
  return h > 0 ? '$h:${pad2(m)}:${pad2(s)}' : '$m:${pad2(s)}';
}

double? parseNum(String s) {
  final v = double.tryParse(s.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
  return v;
}

double numOf(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}
