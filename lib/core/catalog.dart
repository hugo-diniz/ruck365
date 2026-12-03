/// Données de référence : efforts, tests, postes, conseils et textes.
/// Elles viennent de la v2 (assets/data/catalog.json) pour garder les mêmes barèmes.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'fmt.dart';

/// Texte bilingue {fr:…, en:…} ou simple chaîne.
String tr(dynamic o, String lang) {
  if (o == null) return '';
  if (o is String) return o;
  if (o is Map) return (o[lang] ?? o['fr'] ?? '').toString();
  return o.toString();
}

class FxDef {
  final String id;
  final dynamic name;
  final List<List<String>> fields;
  final dynamic rule;
  const FxDef(this.id, this.name, this.fields, this.rule);
}

class TestDef {
  final String id;
  final dynamic name;
  final String unit; // palier, reps, s, time, m
  final bool up;
  final int dec;
  final bool time;
  final String? hint;
  const TestDef(this.id, this.name, this.unit, this.up, this.dec, this.time, this.hint);
}

class Crit {
  final String k;
  final List<double?> th;
  final String orig;
  const Crit(this.k, this.th, this.orig);
}

class Profile {
  final String id, army;
  final dynamic name, arm, note;
  final List<Crit> h;
  final List<Crit>? f;
  final List<List<String>> src;
  const Profile(this.id, this.army, this.name, this.arm, this.note, this.h, this.f, this.src);
  List<Crit> crits(String sex) => sex == 'F' && f != null ? f! : h;
}

class Accent {
  final String id;
  final int light, dark;
  final dynamic name;
  const Accent(this.id, this.light, this.dark, this.name);
}

int _hex(String s) => int.parse('FF${s.replaceAll('#', '')}', radix: 16);

class Catalog {
  final Map<String, FxDef> fx;
  final Map<String, TestDef> tests;
  final List<Profile> profiles;
  final Map<String, dynamic> advice;
  final Map<String, List<Map<String, dynamic>>> sugg;
  final List<List<dynamic>> armies;
  final List<Accent> accents;
  final Map<String, String> cat;
  final Map<String, dynamic> dict;
  final Map<String, int> bfam;

  Catalog._(this.fx, this.tests, this.profiles, this.advice, this.sugg, this.armies, this.accents, this.cat,
      this.dict, this.bfam);

  static Catalog? _i;
  static Catalog get I => _i!;

  static Future<Catalog> load() async {
    final raw = await rootBundle.loadString('assets/data/catalog.json');
    return _i = fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  static Catalog fromJson(Map<String, dynamic> j) {
    final fx = <String, FxDef>{};
    (j['FX'] as Map<String, dynamic>).forEach((k, v) {
      fx[k] = FxDef(k, v['n'], [for (final f in v['f'] as List) List<String>.from(f as List)], v['rule']);
    });
    final tests = <String, TestDef>{};
    (j['TESTS'] as Map<String, dynamic>).forEach((k, v) {
      tests[k] = TestDef(k, v['n'], v['u'] as String, (v['up'] ?? 0) == 1, (v['dec'] ?? 0) as int,
          (v['time'] ?? 0) == 1, v['hint'] as String?);
    });
    List<Crit> crits(dynamic l) => [
          for (final c in l as List)
            Crit(c[0] as String, [for (final x in c[1] as List) x == null ? null : numOf(x)], c[2] as String)
        ];
    final profiles = <Profile>[
      for (final p in j['PROFILES'] as List)
        Profile(
            p['id'],
            p['army'],
            p['n'],
            p['arm'],
            p['note'],
            crits(p['H']),
            p['F'] == null ? null : crits(p['F']),
            [for (final s in (p['src'] ?? []) as List) List<String>.from(s as List)])
    ];
    final sugg = <String, List<Map<String, dynamic>>>{};
    (j['SUGG'] as Map<String, dynamic>).forEach((k, v) {
      sugg[k] = [for (final e in v as List) Map<String, dynamic>.from(e as Map)];
    });
    final accents = [
      for (final a in j['ACCENTS'] as List) Accent(a[0], _hex(a[1]), _hex(a[2]), a[3]),
    ];
    final bfam = <String, int>{};
    (j['BFAM'] as Map<String, dynamic>).forEach((k, v) => bfam[k] = _hex(v as String));
    return _i = Catalog._(
        fx,
        tests,
        profiles,
        Map<String, dynamic>.from(j['ADVICE'] as Map),
        sugg,
        [for (final a in j['ARMIES'] as List) List<dynamic>.from(a as List)],
        accents,
        Map<String, String>.from(j['CAT'] as Map),
        Map<String, dynamic>.from(j['DICT'] as Map),
        bfam);
  }

  Profile profile(String id) => profiles.firstWhere((p) => p.id == id, orElse: () => profiles.first);
}

/// Points d'un effort : mêmes formules que la v2.
double fxPts(Map e) {
  double g(String k) => numOf(e[k]);
  switch (e['t']) {
    case 'ruck':
      return g('km') * (10 + g('kg'));
    case 'course':
      return g('km') * 8;
    case 'pompes':
      return g('reps');
    case 'tractions':
      return g('reps') * 3;
    case 'elastique':
      return g('reps') * 1.5;
    case 'abdos':
    case 'squats':
      return g('reps') * .5;
    case 'gainage':
      return g('s') * .2;
    case 'natation':
      return g('m') * .15;
    case 'velo':
      return g('km') != 0 ? g('km') * 2 : g('min') * .8;
    case 'trail':
      return g('km') * 10;
    case 'marche':
      return g('km') * 3;
    case 'rando':
      return g('km') * 6;
    case 'muscu':
    case 'rameur':
      return g('min') * 1.5;
    case 'cardio':
      return g('min') * 1.3;
    case 'corde':
      return g('min') * 2;
    case 'combat':
      return g('min') * 1.8;
    case 'sportco':
      return g('min') * 1.2;
    case 'skifond':
      return g('min') * 1.6;
    case 'ski':
      return g('min') * .8;
    case 'pagaie':
    case 'autre':
      return g('min') * 1;
    case 'yoga':
      return g('min') * .5;
  }
  return 0;
}
