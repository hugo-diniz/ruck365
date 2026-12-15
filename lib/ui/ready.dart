import 'package:flutter/material.dart';

import '../core/plan.dart';
import 'plan_ui.dart';
import '../core/features.dart' show Prog;
import '../core/catalog.dart';
import '../core/i18n.dart';
import '../core/logic.dart';
import '../core/store.dart';
import 'kit.dart';
import 'sheets.dart';
import 'today.dart';
import 'pages.dart';

const _orig = {'o': '', 'r': 'R', 'e': '≈'};

class ReadyView extends StatefulWidget {
  const ReadyView({super.key});
  @override
  State<ReadyView> createState() => _ReadyViewState();
}

class _ReadyViewState extends State<ReadyView> {
  String? army;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final now = DateTime.now();
    final sex = s.me['sex'] as String? ?? 'H';
    final p = Catalog.I.profile(s.me['goal'] as String? ?? 'osce');
    final r = readiness(p, sex, s.tests, now);
    final a = army ?? p.army;

    String lvName(int? l) => l == null ? i.t('notTested') : (l < 0 ? i.t('underMin') : i.t('Lv$l'));

    Widget crit(CritEval c) {
      final d = Catalog.I.tests[c.c.k]!;
      final nxt = c.v == null
          ? i.t('testYourself')
          : c.lvl! >= 2
              ? i.t('topLevel')
              : c.gap != null
                  ? stripTags(i.t('moreFor', {'d': deltaTxt(c.c.k, c.gap!, i), 'l': i.t('lv${c.lvl! + 1}')}))
                  : '';
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(i.tr(d.name), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label))),
            Text(c.v == null ? '–' : fmtV(c.c.k, c.v, i.lang),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.v == null ? rc.label3 : rc.label)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Pill(lvName(c.lvl), c.lvl == null ? rc.label2 : Colors.white,
                c.lvl == null ? rc.fill : rc.lvFill(c.lvl)),
            const SizedBox(width: 8),
            Text(c.b != null ? i.dShort(c.b!['date'] as String) : unitName(c.c.k, i),
                style: TextStyle(fontSize: 14, color: rc.label2)),
          ]),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (ctx, bc) => SizedBox(
              height: 10,
              child: Stack(children: [
                Container(decoration: BoxDecoration(color: rc.fill, borderRadius: BorderRadius.circular(99))),
                Container(
                  width: bc.maxWidth * c.pc / 100,
                  decoration: BoxDecoration(
                      color: c.lvl != null && c.lvl! >= 0 ? rc.lvFill(c.lvl) : rc.redF,
                      borderRadius: BorderRadius.circular(99)),
                ),
                for (final x in [.6, .8])
                  Positioned(left: bc.maxWidth * x - 1, top: 0, bottom: 0, child: Container(width: 2, color: rc.card)),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            for (var k = 0; k < 3; k++)
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(
                        text: c.c.th[k] == null
                            ? i.t('finish')
                            : '${d.up ? '' : '≤ '}${fmtV(c.c.k, c.c.th[k], i.lang)}',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: c.lvl != null && c.lvl! >= k ? rc.lv(c.lvl == 0 ? 0 : 1) : rc.label)),
                    if ((_orig[c.c.orig.length > k ? c.c.orig[k] : 'o'] ?? '').isNotEmpty)
                      TextSpan(
                          text: ' ${_orig[c.c.orig[k]]}', style: TextStyle(fontSize: 11, color: rc.label3)),
                  ])),
                  Text(i.t('Lv$k'), style: TextStyle(fontSize: 13, color: rc.label2)),
                ]),
              ),
          ]),
          if (nxt.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(nxt, style: TextStyle(fontSize: 14, color: rc.label2)),
          ],
        ]),
      );
    }

    return RPage(
      title: i.t('ready'),
      actions: [IconBtn(Icons.add_rounded, i.t('addTest'), () => testSheet(context, null, k0: r.pr?.c.k))],
      children: [
        Seg<String>([for (final x in Catalog.I.armies) (x[0] as String, i.tr(x[1]))], a, (v) => setState(() => army = v)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final x in Catalog.I.profiles.where((x) => x.army == a))
              ChipBtn(i.tr(x.name), x.id == p.id, () {
                s.me['goal'] = x.id;
                army = null;
                s.save();
              }),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(i.fe("Tests d'entrée (sélection), pas les contrôles annuels en unité.",
                  'Entry (selection) tests, not the annual in-unit checks.'),
              style: TextStyle(fontSize: 13, color: rc.label3)),
        ),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.pc}%',
                style: TextStyle(
                    fontSize: 52, fontWeight: FontWeight.w700, height: 1, color: rc.lv(r.complete ? r.lvl : null))),
            const SizedBox(height: 6),
            Text('${i.tr(p.arm)} · ${sex == 'H' ? i.t('male') : i.t('female')}, ${s.me['age']}',
                style: TextStyle(fontSize: 14, color: rc.label2)),
            const SizedBox(height: 4),
            Text(readyTitle(r, i), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: rc.label)),
            const SizedBox(height: 2),
            Text(i.t('readyPc'), style: TextStyle(fontSize: 14, color: rc.label2)),
          ]),
        ),
        const SizedBox(height: 14),
        const PlanCell(),
        if (Prog(s).on && !Plan(s).on) ...[const SizedBox(height: 10), const ProgCell()],
        const SizedBox(height: 10),
        Group([
          Cell(
              title: i.fe('Rapport de progression (PDF)', 'Progress report (PDF)'),
              chevron: true,
              onTap: () => openPage(context, const ReportView())),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
          child: Wrap(spacing: 14, runSpacing: 4, children: [
            for (final (col, l) in [(rc.redF, i.t('underMin')), (rc.orangeF, i.t('Lv0')), (rc.greenF, '${i.t('Lv1')} / ${i.t('Lv2')}')])
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(l, style: TextStyle(fontSize: 13, color: rc.label2)),
              ]),
          ]),
        ),
        Group([for (final c in r.crit) crit(c)]),
        if (r.pr != null && Catalog.I.advice[r.pr!.c.k] != null) ...[
          Header('${i.t('priority')} · ${i.tr(Catalog.I.tests[r.pr!.c.k]!.name)}'),
          Group([
            Cell(
              sub: i.tr(Catalog.I.advice[r.pr!.c.k]),
              trail: Catalog.I.sugg[r.pr!.c.k] == null
                  ? null
                  : Btn(i.t('start'), () => startSuggestion(context, r.pr!.c.k), small: true),
            ),
          ]),
        ],
        const SizedBox(height: 18),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Material(
            color: rc.card,
            child: ExpansionTile(
              title: Text(i.t('sources'), style: TextStyle(fontSize: 16, color: rc.label)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              shape: const Border(),
              children: [
                Text(i.tr(p.note), style: TextStyle(fontSize: 14, color: rc.label2, height: 1.45)),
                const SizedBox(height: 8),
                Text('${i.t('legend')} ${i.t('fillRule')}', style: TextStyle(fontSize: 14, color: rc.label2, height: 1.45)),
                const SizedBox(height: 8),
                for (final src in p.src)
                  InkWell(
                    onTap: () => native.invokeMethod('openUrl', src[1]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(src[0], style: TextStyle(fontSize: 14, color: rc.accent)),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(i.t('lastYear'), style: TextStyle(fontSize: 14, color: rc.label2, height: 1.45)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// "Encore 2 paliers", "Encore 0:25"… comme la v2.
String deltaTxt(String k, double g, I18n i) {
  final d = Catalog.I.tests[k]!;
  if (d.time) return fmtV(k, g, i.lang);
  if (d.unit == 'm') return '${i.n(g.ceil())} m';
  if (d.dec == 2) return '${fmtV(k, g, i.lang)} s';
  if (d.dec == 1) return '${i.dec(g)} ${i.t('unitPalier')}';
  final n = g.ceil();
  return '${i.n(n)} ${d.unit == 's' ? 's' : n > 1 ? i.t('unitReps') : i.t('unitRep')}';
}
