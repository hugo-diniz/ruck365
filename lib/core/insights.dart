/// Forme et fatigue : charge d'entraînement façon « Fitness / Fatigue / Form ».
///
/// Charge du jour = points des séances (la même mesure que le score de l'app, qui tient
/// déjà compte de la durée, de la distance, de la charge et du type d'effort).
/// Forme = moyenne exponentielle sur 42 jours, fatigue = sur 7 jours, fraîcheur = forme − fatigue.
library;

import 'fmt.dart';
import 'logic.dart';
import 'store.dart';

class FormDay {
  final DateTime d;
  final double load, ctl, atl;
  FormDay(this.d, this.load, this.ctl, this.atl);
  double get tsb => ctl - atl;
}

List<FormDay> formSeries(Store s, {int days = 90}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final ses = [for (final x in s.sessions) x.cast<String, dynamic>()];
  if (ses.isEmpty) return [];
  final (per, _) = scoreAll(ses);
  final byDay = <String, double>{};
  for (final x in ses) {
    byDay['${x['date']}'] = (byDay['${x['date']}'] ?? 0) + (per[x['id']] ?? 0);
  }
  final first = ses.map((x) => '${x['date']}').reduce((a, b) => a.compareTo(b) < 0 ? a : b);
  var d = parseDate(first);
  final from = today.subtract(Duration(days: days - 1));
  if (d.isAfter(from)) d = from;
  var ctl = 0.0, atl = 0.0;
  final out = <FormDay>[];
  while (!d.isAfter(today)) {
    final l = byDay[isoDate(d)] ?? 0;
    ctl += (l - ctl) / 42;
    atl += (l - atl) / 7;
    if (!d.isBefore(from)) out.add(FormDay(d, l, ctl, atl));
    d = DateTime(d.year, d.month, d.day + 1);
  }
  return out;
}

/// État du jour : (titre, conseil, couleur 0 = vert, 1 = orange, 2 = rouge, 3 = bleu).
(String, String, int) formStatus(FormDay f, bool fr) {
  if (f.ctl < 5) {
    return (
      fr ? 'Pas encore assez de données' : 'Not enough data yet',
      fr ? 'Il faut quelques semaines de séances pour mesurer ta forme.' : 'It takes a few weeks of sessions to measure your form.',
      3
    );
  }
  final r = f.atl / f.ctl;
  if (r > 1.5) {
    return (
      fr ? 'Hausse de charge brutale' : 'Sharp load increase',
      fr
          ? 'Ta semaine pèse plus de 1,5 fois ta charge habituelle : risque de blessure. Allège les prochains jours.'
          : 'This week is over 1.5× your usual load: injury risk. Go lighter for a few days.',
      2
    );
  }
  final t = f.tsb / f.ctl;
  if (t > .15) {
    return (
      fr ? 'Frais' : 'Fresh',
      fr ? 'Bien reposé : bon moment pour un test ou une grosse sortie.' : 'Well rested: a good time for a test or a big outing.',
      3
    );
  }
  if (t > -.1) return (fr ? 'Équilibré' : 'Balanced', fr ? 'Charge et récupération en équilibre.' : 'Load and recovery are balanced.', 0);
  if (t > -.3) {
    return (
      fr ? 'En progression' : 'Building',
      fr ? 'Tu accumules de la fatigue utile : continue, en gardant des jours faciles.' : 'Productive fatigue: keep going, with easy days.',
      1
    );
  }
  return (
    fr ? 'Fatigue élevée' : 'High fatigue',
    fr ? 'Prévois un ou deux jours de repos ou de récupération active.' : 'Plan one or two rest or recovery days.',
    2
  );
}
