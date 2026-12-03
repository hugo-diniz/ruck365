/// Contenus de la v2 : programme, mouvements, Avent, Ruck Me, charge musculaire, illustrations.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

class Content {
  final Map<String, dynamic> j;
  final Map<String, dynamic> moves;
  Content._(this.j, this.moves);
  static Content? _i;
  static Content get I => _i!;

  static Future<Content> load() async {
    final a = jsonDecode(await rootBundle.loadString('assets/data/content.json')) as Map<String, dynamic>;
    final b = jsonDecode(await rootBundle.loadString('assets/data/moves.json')) as Map<String, dynamic>;
    return _i = Content._(a, b);
  }

  static Content fromJson(Map<String, dynamic> a, Map<String, dynamic> b) => _i = Content._(a, b);

  Map<String, dynamic> get mv => j['MV'] as Map<String, dynamic>;
  Map<String, dynamic> get px => j['PX'] as Map<String, dynamic>;
  Map<String, dynamic> get pxMv => j['PX_MV'] as Map<String, dynamic>;
  List<dynamic> get prog1 => j['PROG1'] as List;
  List<dynamic> get prog2 => j['PROG2'] as List;
  List<dynamic> get psn => j['PSN'] as List;
  Map<String, dynamic> get pnote => j['PNOTE'] as Map<String, dynamic>;
  Map<String, dynamic> get pnote2 => j['PNOTE2'] as Map<String, dynamic>;
  List<dynamic> get ptips => j['PTIPS'] as List;
  List<dynamic> get pwu => j['PWU'] as List;
  dynamic get pwuRun => j['PWU_RUN'];
  List<dynamic> get pcd => j['PCD'] as List;
  Map<String, dynamic> get specKind => j['SPEC_KIND'] as Map<String, dynamic>;
  List<dynamic> get specRuck => j['SPEC_RUCK'] as List;
  List<dynamic> get ad => j['AD'] as List;
  List<dynamic> get r24 => j['R24'] as List;
  List<dynamic> get order => j['ORDER'] as List;
  List<dynamic> get chal => j['CHAL'] as List;
  Map<String, dynamic> get illu => j['ILLU'] as Map<String, dynamic>;
  List<dynamic> get miles => j['RM_MILES'] as List;
  Map<String, dynamic> get prem => j['RM_PREM'] as Map<String, dynamic>;
  Map<String, dynamic> get cardn => j['CARDN'] as Map<String, dynamic>;
  List<dynamic> get cardc => j['CARDC'] as List;
  List<dynamic> get moodbg => j['MOODBG'] as List;
  List<dynamic> get defPerks => j['DEF_PERKS'] as List;
  List<dynamic> get mus => j['MUS'] as List;
  Map<String, dynamic> get mw => j['MW'] as Map<String, dynamic>;
  Map<String, dynamic> get norm => j['NORM'] as Map<String, dynamic>;
  Map<String, dynamic> get hth => j['HTH'] as Map<String, dynamic>;
  Map<String, dynamic> get cardioMinK => j['CARDIO_MIN'] as Map<String, dynamic>;
  List<dynamic> get runItems => j['RUN_ITEMS'] as List;
}
