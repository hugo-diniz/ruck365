import 'dart:math' as math;

import 'insights_ui.dart';
import 'package:flutter/material.dart';

import '../core/catalog.dart';
import '../core/logic.dart';
import 'kit.dart';
import 'sheets.dart';
import 'pages.dart';

class ProgressView extends StatefulWidget {
  const ProgressView({super.key});
  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  String sub = 'body';

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final now = DateTime.now();
    final tests = s.tests;
    final keys = Catalog.I.tests.keys.where((k) => tests.any((r) => r['k'] == k)).toList();
    final hist = [...tests]..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    final sex = s.me['sex'] as String? ?? 'H';

    List<Widget> body;
    if (sub == 'rank' && !s.f('rank')) sub = 'body';
    if (sub == 'rank') {
      body = [const RankView(embedded: true)];
    } else if (sub == 'body') {
      body = [if (s.f('form')) const FormCard(), const BodyView()];
    } else if (sub == 'records') {
      body = [
        if (s.f('best')) const BestEffortsSection(),
        Header(i.t('records')),
        Group(keys.isEmpty
            ? [Empty(Icons.timer_outlined, i.t('noTests'))]
            : [
                for (final k in keys)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(
                            child: Text(i.tr(Catalog.I.tests[k]!.name),
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: rc.label))),
                        Text(
                            fmtV(k, () {
                              final b = best(tests, k, now);
                              return b == null ? null : b['v'] as num;
                            }(), i.lang),
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
                      ]),
                      Spark(k, tests),
                    ]),
                  ),
              ]),
        Header(i.t('tests')),
        Group(hist.isEmpty
            ? [Empty(Icons.timer_outlined, i.t('noTests'))]
            : [
                for (final r in hist.take(40))
                  Cell(
                    title: i.tr(Catalog.I.tests[r['k']]?.name ?? r['k']),
                    sub: '${i.dShort(r['date'] as String)} ${(r['date'] as String).substring(0, 4)}',
                    trail: Text(fmtV(r['k'] as String, r['v'] as num?, i.lang),
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
                    chevron: true,
                    onTap: () => testSheet(context, r),
                  ),
              ]),
      ];
    } else {
      final bl = badgeList(s.st, sex, now);
      final won = bl.where((b) => b.on).length;
      body = [
        Header('${i.t('badges')} · $won/${bl.length}'),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: .72,
          children: [
            for (final b in bl)
              Container(
                padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
                decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  Medal(b.fam, b.lab, b.on, b.g == 0 ? 0.0 : math.min(1.0, b.v / b.g)),
                  const SizedBox(height: 6),
                  Text(i.tr(b.name),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: b.on ? rc.label : rc.label2)),
                  const Spacer(),
                  Text(b.on ? i.fe('Obtenu', 'Earned') : '${i.n(b.v.floor())} / ${i.n(b.g)}',
                      style: TextStyle(fontSize: 12, color: rc.label3)),
                ]),
              ),
          ],
        ),
        if (s.f('advent')) Header(i.t('advent')),
        if (s.f('advent')) Group([
          Cell(
            title: i.tn('adventSub', (s.advent['done'] as Map).keys.where((k) => '$k'.startsWith('${now.year}-')).length),
            sub: now.month == 12 ? i.t('adventHint') : i.t('adventClosed'),
            chevron: true,
            onTap: () => openPage(context, const AdventView()),
          ),
        ]),
      ];
    }

    return RPage(
      title: i.t('progress'),
      actions: [IconBtn(Icons.add_rounded, i.t('addTest'), () => testSheet(context, null))],
      children: [
        Seg<String>([
          ('body', i.t('body')),
          ('records', i.t('records2')),
          ('badges', i.t('badgesT')),
          if (s.f('rank')) ('rank', i.t('ranking')),
        ], sub, (v) => setState(() => sub = v)),
        ...body,
      ],
    );
  }
}

/// Courbe d'un test dans le temps (vers le haut = mieux, même pour les temps).
class Spark extends StatelessWidget {
  final String k;
  final List<Map<String, dynamic>> tests;
  const Spark(this.k, this.tests, {super.key});
  @override
  Widget build(BuildContext context) {
    final rs = tests.where((r) => r['k'] == k).toList()
      ..sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    if (rs.length < 2) return const SizedBox.shrink();
    final up = Catalog.I.tests[k]!.up;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 44,
        child: CustomPaint(
            painter: _SparkP([for (final r in rs) (r['v'] as num).toDouble()], up, context.rc.accent),
            size: Size.infinite),
      ),
    );
  }
}

class _SparkP extends CustomPainter {
  final List<double> v;
  final bool up;
  final Color c;
  _SparkP(this.v, this.up, this.c);
  @override
  void paint(Canvas cv, Size s) {
    final mn = v.reduce(math.min), mx = v.reduce(math.max);
    final span = (mx - mn) == 0 ? 1 : mx - mn;
    Offset pt(int i) {
      final x = 6 + i * (s.width - 12) / (v.length - 1);
      final n = (v[i] - mn) / span;
      final y = up ? s.height - 6 - n * (s.height - 12) : 6 + n * (s.height - 12);
      return Offset(x, y);
    }

    final p = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      p.lineTo(pt(i).dx, pt(i).dy);
    }
    cv.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = c
          ..strokeJoin = StrokeJoin.round);
    cv.drawCircle(pt(v.length - 1), 3.5, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_SparkP o) => true;
}
