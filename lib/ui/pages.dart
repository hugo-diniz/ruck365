/// Pages secondaires : défi de l'Avent, programme, rapport, aide, classement, corps et cardio.
library;

import 'nearby.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../core/content.dart';
import '../core/coros.dart';
import '../core/features.dart';
import '../core/fmt.dart';
import '../core/i18n.dart';
import '../core/logic.dart';
import '../core/native.dart';
import '../core/store.dart';
import 'art.dart';
import 'kit.dart';
import 'more_sheets.dart';
import 'sheets.dart';
import 'tools.dart';

/* =========================================================
   Défi de l'Avent (Ruck 24 intégré)
   ========================================================= */

class AdventView extends StatelessWidget {
  const AdventView({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final now = DateTime.now();
    final y = now.year, dec = now.month == 12;
    final td = dec && now.day <= 24 ? now.day : 0;
    bool open(int n) => dec && n <= now.day;
    final done = s.advent['done'] as Map;
    final nd = done.keys.where((k) => '$k'.startsWith('$y-')).length;
    final kg = TextEditingController(text: '${s.advent['kg'] ?? 10}');
    return RPage(
      title: i.t('advent'),
      back: i.t('progress'),
      overlay: const SeasonLayer(),
      children: [
        if (!dec) const Illu('calendar'),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text('${i.tn('adventSub', nd)} · ${dec ? i.t('adventHint') : i.t('adventClosed')}', style: TextStyle(color: rc.label2)),
        ),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final n0 in Content.I.order)
              () {
                final n = (n0 as num).toInt();
                final d = Content.I.ad[n - 1] as List;
                final o = open(n), dn = done.containsKey('$y-$n'), today = n == td;
                return Material(
                  color: dn ? rc.greenF : (o ? rc.card : rc.fill),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: o ? () => adventSheet(context, n) : null,
                    child: Container(
                      decoration: today
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFE53935), width: 3),
                            )
                          : null,
                      padding: const EdgeInsets.all(6),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('$n', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: dn ? Colors.white : (o ? rc.label : rc.label3))),
                        if (o)
                          Text(i.tr(d[1]),
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: dn ? Colors.white : rc.label2)),
                      ]),
                    ),
                  ),
                );
              }()
          ],
        ),
        Header(i.t('adventKg')),
        Group([
          InCell(
              'kg',
              Field(kg, kb: TextInputType.number, onChanged: (v) {
                s.advent['kg'] = math.max(0, num.tryParse(v.replaceAll(',', '.')) ?? 0);
                s.save();
              })),
        ]),
      ],
    );
  }
}

Future<void> adventSheet(BuildContext context, int n) => openSheet(context, (c) => _AdventSheet(n));

class _AdventSheet extends StatefulWidget {
  final int n;
  const _AdventSheet(this.n);
  @override
  State<_AdventSheet> createState() => _AdventSheetState();
}

class _AdventSheetState extends State<_AdventSheet> {
  bool burst = false;
  final ctl = <String, TextEditingController>{};

  @override
  void dispose() {
    for (final c in ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final n = widget.n, y = DateTime.now().year, key = '$y-$n';
    final d = Content.I.ad[n - 1] as List;
    final r = Content.I.r24[n - 1] as Map;
    final done = s.advent['done'] as Map;
    final sid = done[key];
    final steps = fr ? [for (final x in r['s'] as List) '$x'] : [i.tr(d[2])];
    final tip = fr ? '${r['tip'] ?? ''}' : '';
    final isTest = r['test'] == 1;
    final tests = (s.advent['tests'] as Map?) ?? {};
    final tv = (tests[key] as Map?) ?? {};
    final t1 = tests['$y-1'] as Map?;
    final date = isoDate(DateTime(y, 12, n));
    final tgt = adventTarget(n);
    final dn = adventDoneOn(s, date);
    final left = adventLeft(s, n, date);
    final full = tgt.isNotEmpty && left.values.every((x) => x <= 0);
    final partial = !isTest && tgt.isNotEmpty && !full && tgt.keys.any((k) => (dn[k] ?? 0) > 0);
    final best = adventBestSession(s, date);
    final lab = {
      'km': fr ? 'Ruck (km)' : 'Ruck (km)',
      'p': fr ? 'Pompes' : 'Push-ups',
      't': fr ? 'Tractions (élastique ou strictes)' : 'Pull-ups (band or strict)',
      's': fr ? 'Tractions strictes' : 'Strict pull-ups',
    };
    TextEditingController fc(String k) => ctl.putIfAbsent(k, () => TextEditingController(text: tv[k] == null ? '' : '${tv[k]}'));
    Widget fld(String k, String l) => InCell(
        l,
        Field(fc(k), kb: TextInputType.number, onChanged: (v) {
          final all = (s.advent['tests'] ??= <String, dynamic>{}) as Map;
          final o = (all[key] ??= <String, dynamic>{}) as Map;
          final val = int.tryParse(v);
          if (val == null) {
            o.remove(k);
          } else {
            o[k] = val;
          }
          final tk = {'pu': 'pompes', 'ts': 'tractions'}[k];
          if (tk != null) {
            final date = isoDate(DateTime(y, 12, n));
            (s.st['tests'] as List).removeWhere((x) => (x as Map)['k'] == tk && x['advent'] == key);
            if (val != null) {
              (s.st['tests'] as List).add(<String, dynamic>{'id': uid(), 'date': date, 'k': tk, 'v': val, 'advent': key});
            }
          }
          s.save();
        }));
    return Stack(clipBehavior: Clip.none, children: [
      SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 28 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar('$n · ${fr ? r['t'] : i.tr(d[0])}', right: i.t('close'), onRight: () => Navigator.pop(context)),
          const SizedBox(height: 8),
          CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pad2(n), style: TextStyle(fontSize: 56, fontWeight: FontWeight.w700, color: rc.accent, height: 1)),
              const SizedBox(height: 6),
              Text(fr ? '${r['k']}' : i.tr(d[1]), style: TextStyle(color: rc.label2)),
              const SizedBox(height: 10),
              for (var k = 0; k < steps.length; k++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('${k + 1}. ${steps[k]}', style: TextStyle(fontSize: 15, color: rc.label, height: 1.4)),
                ),
              if (tip.isNotEmpty) Text('💡 $tip', style: TextStyle(fontSize: 14, color: rc.label2, height: 1.45)),
            ]),
          ),
          if (isTest) ...[
            Header(fr ? 'Tes chiffres' : 'Your numbers'),
            Group([
              fld('pu', fr ? 'Pompes max' : 'Max push-ups'),
              fld('ts', fr ? 'Tractions strictes max' : 'Max strict pull-ups'),
              fld('tb', fr ? 'Tractions élastique max' : 'Max band pull-ups'),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                  n == 24 && t1 != null
                      ? (fr
                          ? 'Jour 1 : ${t1['pu'] ?? '–'} pompes, ${t1['ts'] ?? '–'} strictes, ${t1['tb'] ?? '–'} élastique.'
                          : 'Day 1: ${t1['pu'] ?? '–'} push-ups, ${t1['ts'] ?? '–'} strict, ${t1['tb'] ?? '–'} band.')
                      : (fr
                          ? 'Les pompes et tractions strictes vont aussi dans tes tests (onglet Prêt ?).'
                          : 'Push-ups and strict pull-ups also go to your tests (Ready? tab).'),
                  style: TextStyle(fontSize: 13, color: rc.label3)),
            ),
          ],
          if (!isTest && sid == null && tgt.isNotEmpty) ...[
            Header(fr ? 'Déjà fait ce jour-là' : 'Already done that day'),
            Group([
              for (final e in tgt.entries)
                Cell(
                  title: lab[e.key] ?? e.key,
                  trail: Text(
                      '${(dn[e.key] ?? 0) >= e.value ? '✓ ' : ''}${i.dec(dn[e.key] ?? 0)} / ${i.dec(e.value)}',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: (dn[e.key] ?? 0) >= e.value ? rc.green : rc.label2)),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                  fr
                      ? "Tes séances du jour comptent pour la porte : seul ce qui manque est ajouté."
                      : 'Your sessions of the day count toward the door: only what is missing gets added.',
                  style: TextStyle(fontSize: 13, color: rc.label3)),
            ),
          ],
          const SizedBox(height: 16),
          if (sid == null && !isTest && full && best != null)
            XmasButton('🎄 ${fr ? 'Valider avec ma séance du jour' : 'Validate with my session'}', () {
              adventLink(s, n, best);
              haptic(context);
              s.save();
              setState(() => burst = true);
              Future.delayed(const Duration(milliseconds: 650), () {
                if (mounted) Navigator.pop(context);
              });
            })
          else if (sid != null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52), foregroundColor: rc.label),
              onPressed: () {
                final lk = s.sessions.where((x) => x['id'] == sid && x['adventLink'] == true).firstOrNull;
                if (lk != null) {
                  lk.remove('advent');
                  lk.remove('adventLink');
                } else {
                  (s.st['sessions'] as List).removeWhere((x) => (x as Map)['id'] == sid);
                }
                done.remove(key);
                s.save();
                Navigator.pop(context);
              },
              child: Text(i.t('undoDoor')),
            )
          else
            XmasButton('🎄 ${partial ? (fr ? 'Compléter la porte' : 'Complete the door') : i.t('doneDoor')}', () {
              // seulement ce qui manque, les séances du jour comptent déjà
              final v = isTest ? ((r['v'] as Map?) ?? (d.length > 3 ? d[3] as Map : {})) : left;
              num g(String k) => (v[k] as num?) ?? 0;
              final ef = <Map<String, dynamic>>[];
              if (g('km') > 0) ef.add({'t': 'ruck', 'km': g('km'), 'kg': s.advent['kg'] ?? 10});
              if (g('p') > 0) ef.add({'t': 'pompes', 'reps': g('p')});
              final st0 = g('s'), t0 = math.max(0, g('t') - st0);
              if (t0 > 0) ef.add({'t': 'elastique', 'reps': t0});
              if (st0 > 0) ef.add({'t': 'tractions', 'reps': st0});
              final tt = tests[key] as Map?;
              if (isTest && tt != null) {
                if (tt['pu'] != null) ef.add({'t': 'pompes', 'reps': tt['pu']});
                if (tt['ts'] != null) ef.add({'t': 'tractions', 'reps': tt['ts']});
                if (tt['tb'] != null) ef.add({'t': 'elastique', 'reps': tt['tb']});
              }
              if (ef.isEmpty) ef.add({'t': 'autre', 'min': 30});
              final s2 = <String, dynamic>{
                'id': uid(),
                'date': isoDate(DateTime(y, 12, n)),
                'title': '${fr ? 'Avent' : 'Advent'} $n · ${fr ? r['t'] : i.tr(d[0])}',
                'efforts': ef,
                'rpe': null,
                'notes': '',
                'advent': key,
              };
              (s.st['sessions'] as List).add(s2);
              done[key] = s2['id'];
              haptic(context);
              s.save();
              setState(() => burst = true);
              Future.delayed(const Duration(milliseconds: 650), () {
                if (mounted) Navigator.pop(context);
              });
            }),
        ]),
      ),
      if (burst) const Positioned(left: 0, right: 0, bottom: 60, child: Center(child: Burst())),
    ]);
  }
}

/// Bouton « Séance faite » festif : guirlande qui clignote et neige.
class XmasButton extends StatefulWidget {
  final String text;
  final VoidCallback onTap;
  const XmasButton(this.text, this.onTap, {super.key});
  @override
  State<XmasButton> createState() => _XmasButtonState();
}

class _XmasButtonState extends State<XmasButton> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const cols = [Color(0xFFE53935), Color(0xFFFFD54F), Color(0xFF43A047), Color(0xFF42A5F5)];
    return Material(
      color: const Color(0xFFB71C1C),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: SizedBox(
          height: 56,
          child: AnimatedBuilder(
            animation: c,
            builder: (_, __) => Stack(children: [
              Positioned(
                top: 4,
                left: 8,
                right: 8,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  for (var k = 0; k < 11; k++)
                    Opacity(
                      opacity: (0.35 + 0.65 * (0.5 + 0.5 * math.sin((c.value + k * .23 / 1.4) * 2 * math.pi))).clamp(0, 1),
                      child: Container(width: 7, height: 7, decoration: BoxDecoration(color: cols[k % 4], shape: BoxShape.circle)),
                    ),
                ]),
              ),
              for (var k = 0; k < 8; k++)
                Positioned(
                  left: 20.0 + k * 40,
                  top: ((c.value + k * .13) % 1) * 56 - 6,
                  child: const Icon(Icons.ac_unit_rounded, size: 9, color: Colors.white70),
                ),
              Center(child: Text(widget.text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17))),
            ]),
          ),
        ),
      ),
    );
  }
}

/* =========================================================
   Programme sélection 12 semaines
   ========================================================= */

class ProgView extends StatefulWidget {
  const ProgView({super.key});
  @override
  State<ProgView> createState() => _ProgViewState();
}

class _ProgViewState extends State<ProgView> {
  int? openW;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final pg = Prog(s);
    final p = s.prog ?? {};
    final d = pg.done(), pr = pg.progress(), wNow = pg.weekNow(), nx = pg.next(), tired = pg.tired();
    openW ??= wNow;

    Widget bilan(int w) {
      final b = (pg.weeks[w] as Map)['b'];
      if (b == null) return const SizedBox.shrink();
      final from = '${p['start'] ?? '0000'}';
      final ttl = {'start': fr ? 'Bilan de départ' : 'Starting check', 'mid': fr ? 'Bilan mi-parcours' : 'Halfway check', 'final': fr ? 'Bilan final' : 'Final check'}[b];
      final txt = {
        'start': fr ? "Mesure tes 3 épreuves : c'est ta référence pour voir tes chiffres monter." : 'Measure your 3 tests: your baseline to watch the numbers climb.',
        'mid': fr ? 'Re-teste tes 3 épreuves et compare à ton départ : la moitié du chemin.' : 'Retest your 3 tests and compare with your start: halfway there.',
        'final': fr ? 'Dernier test : tout le chemin parcouru depuis la semaine 1.' : "Last test: everything you've gained since week 1.",
      }[b];
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Group([
          Cell(title: ttl, sub: txt),
          for (final k in pg.bilanKeys())
            () {
              final r = b == 'start' ? pg.testAt(k, from, false) : pg.testAt(k, from, true);
              final base = pg.testAt(k, from, false);
              final dl = b != 'start' && r != null && base != null && r['id'] != base['id'] ? numOf(r['v']) - numOf(base['v']) : null;
              return Cell(
                title: testName(k, i.lang),
                sub: dl == null ? null : '${dl >= 0 ? '+' : '−'}${fmtV(k, dl.abs(), i.lang)} ${fr ? 'depuis le départ' : 'since start'}',
                trail: Text(r == null ? '–' : fmtV(k, numOf(r['v']), i.lang), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: rc.label)),
                chevron: true,
                onTap: () => testSheet(context, null, k0: k),
              );
            }(),
        ]),
      );
    }

    Widget sess(int w, int k) {
      final key = pg.key(w, k), x = d[key];
      final its = pg.items(w, k);
      final wk = pg.weeks[w] as Map;
      final steps = Coros.I.has && s.coros['on'] == true ? pg.runSteps(w, k, i.lang) : null;
      return CardBox(
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text('${fr ? 'Séance' : 'Session'} ${k + 1} · ${i.tr(Content.I.psn[k])}',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: rc.label))),
            if (x != null) Pill('✓ ${i.dShort(x['date'] as String)}', Colors.white, rc.greenF),
          ]),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(fr ? 'Échauffement avant la séance' : 'Warm-up', style: TextStyle(fontSize: 14, color: rc.label2)),
              children: [
                for (final t in [...Content.I.pwu, if (k != 1) Content.I.pwuRun])
                  Align(alignment: Alignment.centerLeft, child: Text('• ${i.tr(t)}', style: TextStyle(fontSize: 14, color: rc.label2))),
              ],
            ),
          ),
          for (final it in its)
            () {
              final kk = it[0] as String;
              final a = it.sublist(1);
              final mv = Content.I.pxMv[kk] as String?;
              final px = Content.I.px[kk] as Map;
              return InkWell(
                onTap: mv == null ? null : () => moveSheet(context, mv, tmFromItem(kk, a, i.lang)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    SizedBox(width: 54, height: 36, child: mv == null ? null : MoveAnim(mv, height: 36)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: i.tr(px['n']), style: TextStyle(fontSize: 15, color: rc.label)),
                        if (px['test'] != null)
                          WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(padding: const EdgeInsets.only(left: 6), child: Pill('test', rc.accent, rc.fill))),
                      ])),
                    ),
                    Text(pxDesc(kk, a, i.lang), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: rc.label)),
                  ]),
                ),
              );
            }(),
          if ((k == 0 && wk['rest'] != null) || (k == 2 && wk['rest3'] != null))
            Text('${fr ? 'Repos entre séries' : 'Rest between sets'} : ${k == 0 ? wk['rest'] : wk['rest3']}', style: TextStyle(fontSize: 13, color: rc.label2)),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(fr ? 'Retour au calme' : 'Cool-down', style: TextStyle(fontSize: 14, color: rc.label2)),
              children: [
                for (final t in Content.I.pcd)
                  Align(alignment: Alignment.centerLeft, child: Text('• ${i.tr(t)}', style: TextStyle(fontSize: 14, color: rc.label2))),
              ],
            ),
          ),
          if (x == null && nx != null && nx.w == w && nx.i == k && tired)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: rc.orangeF.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fr ? 'Récupération COROS : ${(s.coros['h'] as Map)['rec']} %' : 'COROS recovery: ${(s.coros['h'] as Map)['rec']}%',
                    style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
                const SizedBox(height: 4),
                Text(
                    fr
                        ? 'Tu es encore fatigué : fais la version allégée (un tiers de séries en moins, durées −20 %). Elle compte pour le programme.'
                        : "You're still tired: do the light version (a third fewer sets, durations −20%). It still counts for the program.",
                    style: TextStyle(fontSize: 14, color: rc.label2)),
                const SizedBox(height: 8),
                Btn(fr ? 'Version allégée' : 'Light version', () => sessionSheet(context, null, preset: pg.preset(w, k, i.lang, lite: true)), small: true),
              ]),
            ),
          if (x == null && steps != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () => Coros.I.pushToWatch(w, k),
                child: Text('⌚ ${fr ? 'Envoyer la course sur la montre (essai)' : 'Send the run to my watch (beta)'}'),
              ),
            ),
          if (x != null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => sessionSheet(context, x),
              child: Text(fr ? 'Voir la séance' : 'View session'),
            )
          else
            Btn(fr ? 'Faire cette séance' : 'Do this session', () => sessionSheet(context, null, preset: pg.preset(w, k, i.lang))),
        ]),
      );
    }

    final fin = pr.n == pr.tot;
    final g = Catalog.I.profile(s.me['goal'] as String? ?? '');
    final days = [...((s.notif['prog'] as Map)['days'] as List)]..sort((a, b) => ((a as int) + 6) % 7 - ((b as int) + 6) % 7);
    final dn = i.list('dayShort');
    final np = s.notif['prog'] as Map;
    return RPage(
      title: fr ? 'Programme sélection' : 'Selection program',
      back: i.t('ready'),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
              fr ? '12 semaines · 3 séances par semaine · Luc Léger, tractions ou tirage, Killy' : '12 weeks · 3 sessions a week · beep test, pull-ups or pulldown, wall sit',
              style: TextStyle(color: rc.label2)),
        ),
        if (p['on'] != true)
          CardBox(
            child: Column(children: [
              EmptyIl('shield', fr ? 'Prépare tes épreuves en 12 semaines' : 'Prepare your tests in 12 weeks',
                  fr ? '3 séances par semaine, des bilans en semaines 1, 6 et 12. Chaque séance validée compte pour ton score et Ruck Me.' : '3 sessions a week, checks in weeks 1, 6 and 12. Each session counts for your score and Ruck Me.'),
              Btn(fr ? 'Commencer le programme' : 'Start the program', () {
                pg.start();
                setState(() => openW = 0);
              }),
            ]),
          )
        else ...[
          Seg<int>([(1, fr ? 'Débutant' : 'Beginner'), (2, fr ? 'Intermédiaire' : 'Intermediate')], pg.level, (v) {
            if (v == pg.level) return;
            s.prog!['level'] = v;
            s.prog!['start'] ??= isoDate(DateTime.now());
            openW = null;
            s.save();
          }),
          if (pg.specKinds(g).isNotEmpty) ...[
            const SizedBox(height: 10),
            Seg<String>([('', fr ? 'Général' : 'General'), (g.id, i.tr(g.name))], '${p['track'] ?? ''}', (v) {
              s.prog!['track'] = v;
              final dd = np['days'] as List;
              if (v.isNotEmpty && dd.length < 4 && !dd.contains(6)) dd.add(6);
              openW = null;
              s.save();
            }),
          ],
          const SizedBox(height: 12),
          Group([
            Cell(
              title: fr ? "Mes jours d'entraînement" : 'My training days',
              sub: '${days.map((x) => dn.length > (x as int) ? dn[x] : '$x').join(' · ')}${np['on'] == true ? ' · ${fr ? 'rappel' : 'reminder'} ${np['t']}' : ''}',
              chevron: true,
              onTap: () => notifSheet(context),
            ),
            Cell(
              title: fr ? 'Rapport de progression (PDF)' : 'Progress report (PDF)',
              sub: fr ? 'Tests, programme, volume : à montrer à ton CIRFA ou à un instructeur' : 'Tests, program, volume: to show your recruiter or a coach',
              chevron: true,
              onTap: () => openPage(context, const ReportView()),
            ),
          ]),
          const SizedBox(height: 12),
          CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${pr.pc} %', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: rc.label)),
                Text('${pr.n}/${pr.tot} ${fr ? 'séances' : 'sessions'}', style: TextStyle(color: rc.label2)),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: pr.pc / 100, minHeight: 10, color: rc.accent, backgroundColor: rc.fill)),
            ]),
          ),
          if (fin)
            CardBox(
              margin: const EdgeInsets.only(top: 12),
              child: Column(children: [
                EmptyIl('podium', fr ? 'Bravo, 12 semaines bouclées' : 'Well done, 12 weeks complete',
                    fr ? 'Compare tes 3 épreuves dans le bilan final (semaine 12), puis recommence pour viser plus haut.' : 'Compare your 3 tests in the final check (week 12), then go again to aim higher.'),
                if (pg.level == 1) ...[
                  Btn(fr ? 'Passer au niveau intermédiaire' : 'Move up to intermediate', () {
                    pg.start(2);
                    setState(() => openW = 0);
                  }),
                  const SizedBox(height: 8),
                ],
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                  onPressed: () {
                    final lv2 = pg.level == 2;
                    for (final x in s.sessions) {
                      final pk = x['prog'];
                      if (pk is String && RegExp(r'^(l2)?w').hasMatch(pk) && pk.startsWith('l2') == lv2) {
                        x['prog'] = 'r${s.prog!['run'] ?? 1}-$pk';
                      }
                    }
                    pg.start();
                    setState(() => openW = 0);
                  },
                  child: Text(fr ? 'Recommencer ce niveau' : 'Restart this level'),
                ),
              ]),
            ),
          Header(fr ? 'Semaines' : 'Weeks'),
          for (var w = 0; w < pg.weeks.length; w++) ...[
            () {
              final nt = (pg.level == 2 ? Content.I.pnote2 : Content.I.pnote)['${w + 1}'];
              return nt == null
                  ? const SizedBox.shrink()
                  : Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 8), child: Text(i.tr(nt), style: TextStyle(fontSize: 14, color: rc.label2)));
            }(),
            () {
              final ss = pg.sessionsOfWeek(w);
              final n = [for (var k = 0; k < ss.length; k++) if (d.containsKey(pg.key(w, k))) k].length;
              final pc = jsRound(n / ss.length * 100);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Group([
                  Cell(
                    titleW: Text.rich(TextSpan(style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: rc.label), children: [
                      TextSpan(text: '${fr ? 'Semaine' : 'Week'} ${w + 1}'),
                      if (w == wNow) TextSpan(text: ' · ${fr ? 'en cours' : 'current'}', style: TextStyle(color: rc.accent)),
                    ])),
                    sub: '$n/${ss.length} · $pc %',
                    trail: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(value: pc / 100, strokeWidth: 4, color: rc.greenF, backgroundColor: rc.fill)),
                    onTap: () => setState(() => openW = openW == w ? -1 : w),
                  ),
                ]),
              );
            }(),
            if (openW == w) ...[
              bilan(w),
              for (var k = 0; k < pg.sessionsOfWeek(w).length; k++) sess(w, k),
            ],
          ],
          const SizedBox(height: 12),
          Group([
            Cell(
                title: fr ? 'Bien exécuter les épreuves, conseils' : 'Test technique and tips',
                chevron: true,
                onTap: () => openPage(context, const HelpView(open: 'prog'))),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(
                fr ? 'Programme général de préparation : vérifie les épreuves exactes de ta sélection auprès de ton CIRFA.' : 'General prep program: check the exact tests for your selection with your recruiter.',
                style: TextStyle(fontSize: 13, color: rc.label3)),
          ),
        ],
      ],
    );
  }
}

/// Ligne « Programme sélection » (accueil, Prêt ?).
class ProgCell extends StatelessWidget {
  const ProgCell({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final fr = i.lang == 'fr';
    final pg = Prog(s);
    final pr = pg.progress(), n = pg.next();
    return Group([
      Cell(
        title: fr ? 'Programme sélection 12 semaines' : '12-week selection program',
        sub: pg.on
            ? (n != null
                ? '${pr.pc} % · ${fr ? 'semaine' : 'week'} ${n.w + 1}, ${fr ? 'séance' : 'session'} ${n.i + 1} : ${i.tr(Content.I.psn[n.i])}'
                : '${pr.pc} %')
            : (fr ? 'Débutant · 3 séances par semaine · bilans semaines 1, 6, 12' : 'Beginner · 3 sessions a week · checks in weeks 1, 6, 12'),
        trail: pg.on && n != null ? Btn(i.t('start'), () => sessionSheet(context, null, preset: pg.preset(n.w, n.i, i.lang)), small: true) : null,
        chevron: !(pg.on && n != null),
        onTap: () => openPage(context, const ProgView()),
      ),
    ]);
  }
}

/* =========================================================
   Rapport de progression (impression PDF Android)
   ========================================================= */

class ReportView extends StatelessWidget {
  const ReportView({super.key});

  static String html(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final fr = i.lang == 'fr';
    final now = DateTime.now();
    String e(String x) => const HtmlEscape().convert(x);
    final p = Catalog.I.profile(s.me['goal'] as String? ?? '');
    final sex = s.me['sex'] as String? ?? 'H';
    final r = readiness(p, sex, s.tests, now);
    final keys = Catalog.I.tests.keys.where((k) => s.tests.any((x) => x['k'] == k));
    final rows = StringBuffer();
    for (final k in keys) {
      final rs = s.tests.where((x) => x['k'] == k).toList()..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
      final f = rs.first, l = rs.last, b = best(s.tests, k, now);
      final d = Catalog.I.tests[k]!;
      final dl = rs.length > 1 ? (numOf(l['v']) - numOf(f['v'])) * (d.up ? 1 : -1) : null;
      rows.write('<tr><td>${e(i.tr(d.name))}</td><td>${e(fmtV(k, numOf(f['v']), i.lang))}<br><small>${e(i.dShort(f['date'] as String))}</small></td>'
          '<td>${e(fmtV(k, numOf(l['v']), i.lang))}<br><small>${e(i.dShort(l['date'] as String))}</small></td><td>${b == null ? '–' : e(fmtV(k, numOf(b['v']), i.lang))}</td>'
          '<td>${dl == null ? '–' : (dl > 0 ? '▲ ' : dl < 0 ? '▼ ' : '= ') + e(fmtV(k, (numOf(l['v']) - numOf(f['v'])).abs(), i.lang))}</td></tr>');
    }
    final f0 = isoDate(DateTime(now.year, now.month, now.day - 83));
    final t0 = totals(s.sessions, now);
    final ss = s.sessions.where((x) => (x['date'] as String).compareTo(f0) >= 0).toList();
    double km = 0, run = 0, pu = 0, pull = 0, min = 0, pts = 0;
    for (final x in ss) {
      pts += t0.per[x['id']] ?? 0;
      for (final ef in x['efforts'] as List) {
        final m = ef as Map;
        if (m['t'] == 'ruck') km += numOf(m['km']);
        if (m['t'] == 'course' || m['t'] == 'trail') run += numOf(m['km']);
        if (m['t'] == 'pompes') pu += numOf(m['reps']);
        if (m['t'] == 'tractions' || m['t'] == 'elastique') pull += numOf(m['reps']);
        min += cardioMin(m);
      }
    }
    final sk = streak(s.sessions, now);
    final pg = Prog(s);
    final pr = pg.on ? pg.progress() : null;
    String cell(String v, String l) => '<div class="k"><b>${e(v)}</b><span>${e(l)}</span></div>';
    final who = [
      (s.me['name'] as String?)?.isNotEmpty == true ? s.me['name'] : 'Ruck 365',
      sex == 'F' ? i.t('female') : i.t('male'),
      '${s.me['age']}${fr ? ' ans' : ' y/o'}',
      '${s.me['bw']} kg'
    ].join(' · ');
    return '''<!DOCTYPE html><html><head><meta charset="utf-8"><style>
body{font-family:sans-serif;color:#151515;margin:28px}h1{margin:0 0 4px}h2{font-size:16px;margin:22px 0 8px;color:#55555A}
.sub{color:#55555A}.card{border:1px solid #ddd;border-radius:14px;padding:12px 16px}
table{width:100%;border-collapse:collapse;font-size:13px}th,td{text-align:left;padding:6px;border-bottom:1px solid #eee;vertical-align:top}small{color:#888}
.g{display:grid;grid-template-columns:repeat(4,1fr);gap:8px}.k{border:1px solid #ddd;border-radius:12px;padding:10px}.k b{display:block;font-size:20px}.k span{font-size:12px;color:#55555A}
</style></head><body>
<h1>${e(fr ? 'Rapport de progression' : 'Progress report')}</h1>
<div class="sub">${e(who)} · ${e(i.dShort(isoDate(now)))} ${now.year}</div>
<h2>${e(fr ? 'Objectif' : 'Goal')} : ${e(i.tr(p.name))} (${e(i.tr(p.arm))})</h2>
<div class="card"><b style="font-size:28px">${r.pc} %</b></div>
<h2>Tests</h2>
${rows.isEmpty ? '<p class="sub">${e(i.t('ilReady'))}</p>' : '<table><thead><tr><th>${e(fr ? 'Épreuve' : 'Test')}</th><th>${e(fr ? 'Premier' : 'First')}</th><th>${e(fr ? 'Dernier' : 'Latest')}</th><th>${e(fr ? 'Meilleur 12 mois' : 'Best 12 mo')}</th><th>${e(fr ? 'Évolution' : 'Change')}</th></tr></thead><tbody>$rows</tbody></table>'}
<h2>${e(fr ? '12 dernières semaines' : 'Last 12 weeks')}</h2>
<div class="g">${cell('${ss.length}', fr ? 'séances' : 'sessions')}${cell(i.n(pts), i.t('pts'))}${cell(i.n(min / 60), fr ? 'h de cardio' : 'h of cardio')}${cell(i.dec(km), fr ? 'km de ruck' : 'km rucked')}${cell(i.dec(run), fr ? 'km de course' : 'km run')}${cell(i.n(pu), i.t('pushups'))}${cell(i.n(pull), i.t('pullups'))}${cell('$sk', i.tn('streak', sk))}</div>
${pr == null ? '' : '<h2>${e(fr ? 'Programme sélection' : 'Selection program')}</h2><div class="card"><b>${e(pg.level == 2 ? (fr ? 'Intermédiaire' : 'Intermediate') : (fr ? 'Débutant' : 'Beginner'))} · ${pr.pc} %</b> <span class="sub">· ${pr.n}/${pr.tot}</span></div>'}
<p class="sub" style="font-size:12px;margin-top:24px">${e(fr ? 'Généré par Ruck 365 à partir des données saisies ou importées de la montre. Les barèmes officiels de ta sélection font foi.' : 'Generated by Ruck 365 from logged or watch-imported data. Your selection\'s official standards prevail.')}</p>
</body></html>''';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final now = DateTime.now();
    final p = Catalog.I.profile(s.me['goal'] as String? ?? '');
    final sex = s.me['sex'] as String? ?? 'H';
    final r = readiness(p, sex, s.tests, now);
    final keys = Catalog.I.tests.keys.where((k) => s.tests.any((x) => x['k'] == k)).toList();
    return RPage(
      title: fr ? 'Rapport de progression' : 'Progress report',
      back: i.t('ready'),
      actions: [
        TextButton(
          onPressed: () => Native.I.call('printHtml', [fr ? 'Ruck 365 - rapport' : 'Ruck 365 - report', html(context)]),
          child: Text(fr ? 'PDF / imprimer' : 'PDF / print', style: TextStyle(color: rc.accent, fontWeight: FontWeight.w700)),
        ),
      ],
      children: [
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${fr ? 'Objectif' : 'Goal'} : ${i.tr(p.name)}', style: TextStyle(color: rc.label2)),
            const SizedBox(height: 6),
            Text('${r.pc} %', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: rc.label)),
          ]),
        ),
        const Header('Tests'),
        Group(keys.isEmpty
            ? [Padding(padding: const EdgeInsets.all(16), child: Text(i.t('ilReady'), style: TextStyle(color: rc.label2)))]
            : [
                for (final k in keys)
                  () {
                    final rs = s.tests.where((x) => x['k'] == k).toList()..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
                    final f = rs.first, l = rs.last;
                    return Cell(
                      title: testName(k, i.lang),
                      sub: '${fmtV(k, numOf(f['v']), i.lang)} → ${fmtV(k, numOf(l['v']), i.lang)}',
                    );
                  }(),
              ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(fr ? 'Le bouton « PDF / imprimer » ouvre l\'impression Android : choisis « Enregistrer au format PDF ».' : 'The “PDF / print” button opens Android printing: pick “Save as PDF”.',
              style: TextStyle(fontSize: 13, color: rc.label3)),
        ),
      ],
    );
  }
}

/* =========================================================
   Aide et à propos
   ========================================================= */

class HelpView extends StatelessWidget {
  final String? open;
  const HelpView({super.key, this.open});

  static List<(String, String, List<String>)> sections(I18n i) {
    final fr = i.lang == 'fr';
    return [
      ('start', fr ? 'Premiers pas' : 'Getting started', [
        fr
            ? "Ajoute une séance avec +, ou laisse ta montre COROS le faire. L'accueil montre ta semaine, la routine pompes et la prochaine séance du programme. Le chrono en haut ouvre le minuteur."
            : 'Log a session with +, or let your COROS watch do it. Today shows your week, the push-up routine and the next program session. The stopwatch at the top opens the timer.'
      ]),
      ('score', fr ? 'Score et points' : 'Score and points', [
        for (final f in Catalog.I.fx.values) '${i.tr(f.name)} : ${i.tr(f.rule)}',
        i.t('capRule', {'c': 300, 'w': 3}),
      ]),
      ('ruckme', 'Ruck Me', [
        fr ? 'Ruck Me transforme tes points en dollars fictifs, sans valeur réelle.' : 'Ruck Me turns your points into fictional dollars with no real value.',
        ...(fr
            ? [
                r'1 point = 1 $ ; semaine régulière : +10 %',
                r"Badge : +500 $ · record : +250 $ · porte de l'Avent : +100 $",
                r'Journée de routine pompes complète : +50 $',
                r'Défi de la semaine réussi : +200 $ (3 défis par semaine)',
                r'Coffre Ruck : paliers 1 000, 5 000, 15 000 et 40 000 $ ; la carte et la mascotte évoluent'
              ]
            : [
                r'1 point = $1; consistent week: +10%',
                r'Badge: +$500 · record: +$250 · Advent door: +$100',
                r'Full push-up routine day: +$50',
                r'Weekly challenge done: +$200 (3 a week)',
                r'Ruck vault: tiers at $1,000, 5,000, 15,000 and 40,000; card and mascot evolve'
              ]),
      ]),
      ('ready', fr ? 'Prêt ? et barèmes' : 'Ready? and standards', [
        fr
            ? 'Chaque critère compare ton meilleur résultat des 12 derniers mois au minimum, au bon et au très bon niveau de la sélection choisie.'
            : "Each criterion compares your best result of the last 12 months with the selection's minimum, good and very good levels.",
        '${i.t('legend')} ${i.t('fillRule')}',
        fr ? 'Les barèmes sont indicatifs : vérifie toujours auprès de ton CIRFA.' : 'Standards are indicative: always check with your recruiter.',
      ]),
      ('prog', fr ? 'Programme sélection' : 'Selection program', [
        fr
            ? '12 semaines, 3 séances par semaine (jambes et cardio, haut du corps, fractionné et navettes), bilans en semaines 1, 6 et 12. Avec ta sélection choisie, une 4e séance prépare ses épreuves : marche chargée, 8 km, course chronométrée ou natation, en rotation.'
            : '12 weeks, 3 sessions a week (legs and cardio, upper body, intervals and shuttles), checks in weeks 1, 6 and 12. With your selection picked, a 4th session targets its tests: loaded march, 8 km, timed run or swim, in rotation.',
        fr
            ? "Si ta récupération COROS est sous 50 %, l'app propose une version allégée : un tiers de séries en moins, durées −20 %."
            : 'If your COROS recovery is under 50%, the app offers a light version: a third fewer sets, durations −20%.',
        for (final t in Content.I.ptips) '• ${i.tr(t)}',
      ]),
      ('routine', fr ? 'Routine pompes' : 'Push-up routine', [
        i.t('rtFoot'),
        fr
            ? "Sur la COROS : activité Force, groupe Poitrine. Corrige le nombre de répétitions à la fin de la série si besoin, l'app reprend ce chiffre."
            : 'On the COROS: Strength activity, Chest group. Fix the rep count at the end of the set if needed; the app uses that number.',
      ]),
      ('timer', fr ? 'Minuteur et Luc Léger' : 'Timer and beep test', [
        fr
            ? "Intervalles, tenue (gainage, Killy) et repos, avec bips : 2 aigus = effort, 1 grave = repos, 3 courts = dernières secondes. L'écran reste allumé."
            : 'Intervals, holds (planks, wall sit) and rest, with beeps: 2 high = work, 1 low = rest, 3 short = last seconds. The screen stays on.',
        fr
            ? "Luc Léger : navettes de 20 m, palier 1 à 8,5 km/h puis +0,5 km/h par palier d'environ 1 minute ; 3 bips annoncent chaque palier. À l'arrêt, le résultat s'enregistre dans tes tests."
            : 'Beep test: 20 m shuttles, stage 1 at 8.5 km/h then +0.5 km/h per ~1 minute stage; 3 beeps announce each stage. When you stop, the result goes to your tests.',
      ]),
      ('coros', 'COROS', [
        i.t('cxPrivacy'),
        i.t('cxMapHint'),
        fr
            ? "La synchro se fait à l'ouverture (toutes les 6 h au plus) et en arrière-plan toutes les 4 h environ. L'envoi d'une course sur la montre est un essai : en cas de refus, copie le journal technique."
            : 'Sync runs when you open the app (at most every 6 h) and in the background about every 4 h. Sending a run to the watch is in beta: if it fails, copy the technical log.',
      ]),
      ('notif', fr ? 'Notifications' : 'Notifications', [
        ...(fr
            ? [
                "Rappel du jour : sauté si tu as déjà une séance ce jour-là.",
                'Routine pompes : sauté si le créneau est fait.',
                'Séance du programme : les jours choisis, sauté si la séance est faite.',
                "Objectif de la semaine : seulement s'il te manque des séances.",
                'Avent : du 1er au 24 décembre, sauté si la porte est faite.'
              ]
            : [
                "Daily reminder: skipped if you've trained that day.",
                'Push-up routine: skipped once the slot is done.',
                'Program session: on chosen days, skipped once done.',
                "Weekly goal: only if you're short of sessions.",
                'Advent: Dec 1–24, skipped once the door is done.'
              ]),
        i.t('nFoot'),
      ]),
      ('data', fr ? 'Données et sauvegarde' : 'Data and backup', [
        i.t('dataLocal'),
        fr
            ? "Si l'app plante, elle enregistre la cause et te propose un rapport à l'ouverture suivante : il ne contient aucune donnée perso."
            : 'If the app crashes, it records the cause and offers a report next time: it holds no personal data.',
      ]),
      ('about', fr ? 'À propos' : 'About', [
        fr
            ? 'Ruck 365 version 3, réécrite en Flutter. Application indépendante, non affiliée au ministère des Armées ni à COROS. Police Space Grotesk (licence SIL OFL 1.1). Illustrations et animations originales.'
            : 'Ruck 365 version 3, rewritten in Flutter. Independent app, not affiliated with the French Ministry of the Armed Forces or with COROS. Space Grotesk font (SIL OFL 1.1). Original illustrations and animations.',
      ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    return RPage(
      title: fr ? 'Aide et à propos' : 'Help and about',
      back: fr ? 'Retour' : 'Back',
      children: [
        for (final (k, t, ps) in sections(i))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Material(
                color: rc.card,
                child: ExpansionTile(
                  initiallyExpanded: k == open,
                  shape: const Border(),
                  title: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final p in ps) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(p, style: TextStyle(fontSize: 15, color: rc.label2, height: 1.45))),
                    if (k == 'start')
                      OutlinedButton(onPressed: () => onboarding(context, only: true), child: Text(fr ? 'Revoir la présentation' : 'See the tour again')),
                    if (k == 'about') ...[
                      TextButton(
                          onPressed: () => native.invokeMethod('openUrl', 'https://hugo-diniz.github.io/ruck365/privacy.html'),
                          child: Text(fr ? 'Politique de confidentialité' : 'Privacy policy')),
                      TextButton(
                          onPressed: () => native.invokeMethod('openUrl', 'https://github.com/hugo-diniz/ruck365/issues'),
                          child: Text(fr ? 'Contact et suggestions' : 'Contact and ideas')),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/* =========================================================
   Classement entre amis (codes, sans serveur)
   ========================================================= */

class RankView extends StatefulWidget {
  final bool embedded;
  const RankView({super.key, this.embedded = false});
  @override
  State<RankView> createState() => _RankViewState();
}

class _RankViewState extends State<RankView> {
  String per = 'week';
  final code = TextEditingController();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final t0 = totals(s.sessions, DateTime.now());
    final me = {...myObj(s), 'me': true};
    final key = {'week': ('ws', 'wk', t0.wk), 'month': ('ms', 'mo', t0.mo), 'year': ('ys', 'y', '${t0.y}')}[per]!;
    final friends = (s.st['friends'] as Map).values.map((x) => Map<String, dynamic>.from(x as Map)).toList();
    final rows = [
      for (final o in [me, ...friends]) (o, '${o[key.$2]}' == key.$3 ? numOf(o[key.$1]) : null)
    ]..sort((a, b) => (b.$2 ?? -1).compareTo(a.$2 ?? -1));
    final content = <Widget>[
        if (widget.embedded) const SizedBox(height: 14),
        Seg<String>([('week', i.t('week')), ('month', i.t('month')), ('year', i.t('yearL'))], per, (v) => setState(() => per = v)),
        const SizedBox(height: 12),
        Group([
          for (var k = 0; k < rows.length; k++)
            () {
              final (o, v) = rows[k];
              final isMe = o['me'] == true;
              return Container(
                color: isMe ? rc.fill : null,
                child: Cell(
                  lead: SizedBox(
                      width: 30,
                      child: Text(v == null ? '–' : '${k + 1}',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: v != null && k == 0 ? const Color(0xFFE0A100) : rc.label))),
                  title: '${o['n']}${isMe ? ' (${i.t('you')})' : ''}',
                  sub: '${i.n(numOf(o['km']))} km · ${i.n(numOf(o['pu']))} ${i.t('pushups')} · ${i.n(numOf(o['tr']))} ${i.t('pullups')}'
                      '${o['bd'] != null ? ' · ${o['bd']} ${i.t('badges').toLowerCase()}' : ''}${isMe ? '' : ' · ${i.t('codeFrom', {'d': i.dShort('${o['u']}')})}'}',
                  trail: v == null
                      ? Text(i.t('notUpToDate'), style: TextStyle(fontSize: 13, color: rc.label3))
                      : Text(i.n(v), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label)),
                  onTap: isMe
                      ? null
                      : () {
                          final id = '${o['id']}';
                          final old = (s.st['friends'] as Map).remove(id);
                          s.save();
                          toast(context, '${i.t('remove')} · ${o['n']}', action: i.t('undo'), onAction: () {
                            (s.st['friends'] as Map)[id] = old;
                            s.save();
                          });
                        },
                ),
              );
            }(),
        ]),
        if (friends.isEmpty) CardBox(margin: const EdgeInsets.only(top: 14), child: EmptyIl('podium', '', i.t('ilFriends'))),
        if (s.f('nearby')) const SizedBox(height: 14),
        if (s.f('nearby')) Material(
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          color: rc.accent,
          child: InkWell(
            onTap: () => openNearby(context),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(Icons.bluetooth_searching_rounded, color: rc.onAccent, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.fe('Échanger à proximité', 'Swap nearby'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.onAccent)),
                    Text(i.fe('Avec ton pote à côté, en Bluetooth, sans internet', 'With your friend next to you, over Bluetooth, no internet'),
                        style: TextStyle(fontSize: 13, color: rc.onAccent.withValues(alpha: .9))),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: rc.onAccent),
              ]),
            ),
          ),
        ),
        Header(i.t('shareTitle')),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(i.t('shareHint'), style: TextStyle(color: rc.label2)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: Btn(i.t('share'), () {
                final c = myCode(s);
                native.invokeMethod('share', '${i.t('shareText', {'s': i.n(t0.year)})}\n$c');
              })),
              const SizedBox(width: 10),
              Expanded(
                  child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: myCode(s)));
                        toast(context, i.t('copied'));
                      },
                      child: Text(i.t('copy')))),
            ]),
          ]),
        ),
        Header(i.t('addFriend')),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(14)),
          child: TextField(
            controller: code,
            maxLines: 3,
            autocorrect: false,
            style: TextStyle(fontSize: 13, fontFamily: 'monospace', color: rc.label),
            decoration: InputDecoration(hintText: i.t('codePh'), border: InputBorder.none, hintStyle: TextStyle(color: rc.label3)),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
          onPressed: () {
            try {
              final o = readCode(code.text, i);
              if (o['id'] == s.me['id']) throw i.t('ownCode');
              (s.st['friends'] as Map)[o['id']] = o;
              s.save();
              code.clear();
              toast(context, i.t('added', {'n': o['n']}));
            } catch (e) {
              toast(context, '$e');
            }
          },
          child: Text(i.t('addRank')),
        ),
        if (s.f('nearby')) const SizedBox(height: 8),
        if (s.f('nearby')) TextButton.icon(
          onPressed: () => scanFriendQr(context),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: Text(i.fe("Scanner le QR code d'un pote", "Scan a friend's QR code")),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Text(i.t('honor'), style: TextStyle(fontSize: 13, color: rc.label3))),
      ];
    if (widget.embedded) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content);
    return RPage(title: i.t('ranking'), children: content);
  }
}

/* =========================================================
   Progrès › Corps : charge musculaire et cardio
   ========================================================= */

Color heatColor(double x, Color skin) {
  const stops = [(0.0, null), (.25, Color(0xFFFFD60A)), (.6, Color(0xFFFF9F0A)), (1.0, Color(0xFFFF3B30))];
  for (var k = 1; k < stops.length; k++) {
    if (x <= stops[k].$1) {
      final a = stops[k - 1], b = stops[k];
      return Color.lerp(a.$2 ?? skin, b.$2 ?? skin, (x - a.$1) / (b.$1 - a.$1))!;
    }
  }
  return const Color(0xFFFF3B30);
}

class BodyView extends StatefulWidget {
  const BodyView({super.key});
  @override
  State<BodyView> createState() => _BodyViewState();
}

class _BodyViewState extends State<BodyView> with SingleTickerProviderStateMixin {
  String mode = '72';
  late final AnimationController beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);

  @override
  void dispose() {
    beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final ml = muscleLoad(s, mode);
    final skin = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA);
    final rows = [for (final m in Content.I.mus) (m as String, ml[m]!, heatT(ml[m]!, mode))]..sort((a, b) => b.$2.compareTo(a.$2));
    final cs = cardioStats(s);
    final b = cs.ratio == null ? 1.1 : math.max(.45, math.min(1.2, 1.3 - cs.ratio! * .45));
    if ((beat.duration!.inMilliseconds - b * 500).abs() > 20) {
      beat.duration = Duration(milliseconds: (b * 500).round());
      beat.repeat(reverse: true);
    }
    final mx = math.max(1, cs.weeks.map((w) => w.m).reduce(math.max));
    final zc = {'NA': rc.label2, 'Low': rc.accent, 'Ok': rc.green, 'Warn': rc.orange, 'High': rc.red}[cs.zone]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Header(i.t('muscles')),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Seg<String>([('72', i.t('p72')), ('7', i.t('p7')), ('30', i.t('p30'))], mode, (v) => setState(() => mode = v)),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 6, children: [
            for (final (x, k) in [(0.0, 'rest'), (.3, 'lightL'), (.65, 'mod'), (1.0, 'intense')])
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: heatColor(x, const Color(0xFF64D2FF)), borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 5),
                Text(i.t(k), style: TextStyle(fontSize: 13, color: rc.label2)),
              ]),
          ]),
          const SizedBox(height: 10),
          Text(mode == '72' ? i.t('h72') : i.t('hWin'), style: TextStyle(fontSize: 14, color: rc.label2)),
        ]),
      ),
      const SizedBox(height: 14),
      Group([
        for (final (m, v, x) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(children: [
              SizedBox(width: 110, child: Text(i.t('m_$m'), style: TextStyle(fontSize: 15, color: rc.label))),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: math.max(x, v > 0 ? .03 : 0)),
                    duration: const Duration(milliseconds: 700),
                    builder: (_, w, __) => LinearProgressIndicator(
                        value: w, minHeight: 10, color: heatColor(math.max(x, .25), skin), backgroundColor: rc.fill),
                  ),
                ),
              ),
              SizedBox(width: 56, child: Text(i.n(v), textAlign: TextAlign.right, style: TextStyle(fontSize: 14, color: rc.label2))),
            ]),
          ),
      ]),
      Header(i.t('cardio')),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ScaleTransition(
              scale: Tween(begin: .88, end: 1.0).animate(CurvedAnimation(parent: beat, curve: Curves.easeInOut)),
              child: const Icon(Icons.favorite, size: 64, color: Color(0xFFFF2D55)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.t('z${cs.zone}'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: zc)),
                const SizedBox(height: 4),
                Text(i.t('z${cs.zone}T'), style: TextStyle(fontSize: 14, color: rc.label2)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          SizedBox(height: 150, child: CustomPaint(painter: _Gauge(cs.ratio, rc))),
          Text(cs.ratio == null ? '–' : i.dec(cs.ratio!), textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: rc.label)),
          Text(i.t('ratio', {'r': ''}).trim(), textAlign: TextAlign.center, style: TextStyle(color: rc.label2)),
          const SizedBox(height: 6),
          Text(i.t('minWeek', {'m': i.n(cs.cur), 'a': i.n(cs.avg)}), textAlign: TextAlign.center, style: TextStyle(color: rc.label2)),
        ]),
      ),
      const SizedBox(height: 14),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(i.t('weeks8'), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
          const SizedBox(height: 10),
          SizedBox(
            height: 130,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var k = 0; k < cs.weeks.length; k++)
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: cs.weeks[k].m / mx),
                      duration: const Duration(milliseconds: 900),
                      curve: const Cubic(.2, .8, .2, 1),
                      builder: (_, h, __) => Container(
                        height: math.max(2, 96 * h),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                            color: k == 7 ? const Color(0xFFFF2D55) : const Color(0xFFFF2D55).withValues(alpha: .45),
                            borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(i.n(cs.weeks[k].m), style: TextStyle(fontSize: 11, color: rc.label2)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Text(i.t('acwrNote'), style: TextStyle(fontSize: 13, color: rc.label2)),
        ]),
      ),
    ]);
  }
}

class _Gauge extends CustomPainter {
  final double? r;
  final RC rc;
  _Gauge(this.r, this.rc);
  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, cy = s.height - 10, rad = math.min(s.width / 2 - 30, s.height - 24);
    double ang(double v) => math.pi * (1 - math.min(2, v) / 2);
    final segs = [(0.0, .8, rc.accent), (.8, 1.3, rc.greenF), (1.3, 1.5, rc.orangeF), (1.5, 2.0, rc.redF)];
    for (final (a, b, col) in segs) {
      c.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: rad), -ang(a), ang(a) - ang(b), false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 16
            ..color = col);
    }
    if (r != null) {
      final a = ang(r!);
      c.drawLine(Offset(cx, cy), Offset(cx + (rad - 12) * math.cos(a), cy - (rad - 12) * math.sin(a)),
          Paint()
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = rc.label);
    }
    c.drawCircle(Offset(cx, cy), 8, Paint()..color = rc.label);
  }

  @override
  bool shouldRepaint(_Gauge o) => o.r != r;
}
