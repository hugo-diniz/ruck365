import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/catalog.dart';
import '../core/fmt.dart';
import '../core/logic.dart';
import 'kit.dart';
import 'sheets.dart';
import 'today.dart';

class JournalView extends StatefulWidget {
  const JournalView({super.key});
  @override
  State<JournalView> createState() => _JournalViewState();
}

class _JournalViewState extends State<JournalView> {
  int year = DateTime.now().year;
  String filter = 'all';
  String q = '';
  final qc = TextEditingController();

  @override
  void dispose() {
    qc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final now = DateTime.now();
    final t0 = totals(s.sessions, now);
    final inY = s.sessions.where((x) => (x['date'] as String).startsWith('$year-')).toList();
    final pts = <String, double>{};
    for (final x in inY) {
      pts[x['date'] as String] = (pts[x['date']] ?? 0) + (t0.per[x['id']] ?? 0);
    }
    final vals = pts.values.toList()..sort();
    double qv(double f) => vals.isEmpty ? 0 : vals[((vals.length - 1) * f).floor()];
    final q1 = qv(.33), q2 = qv(.66);
    final mp = List<double>.filled(12, 0);
    pts.forEach((k, v) => mp[int.parse(k.substring(5, 7)) - 1] += v);
    final mx = math.max(1.0, mp.reduce(math.max));
    final types = <String>{for (final x in inY) for (final e in x['efforts'] as List) (e as Map)['t'] as String}.toList();
    final lq = q.trim().toLowerCase();
    final list = inY.where((x) {
      final ef = x['efforts'] as List;
      final okF = filter == 'all' ||
          (filter == 'coros' && x['ext'] != null) ||
          (filter == 'prog' && x['prog'] != null) ||
          ef.any((e) => (e as Map)['t'] == filter);
      if (!okF) return false;
      if (lq.isEmpty) return true;
      final txt = [x['title'] ?? '', x['notes'] ?? '', for (final e in ef) SessCell.fxSum(e as Map, i)]
          .join(' ')
          .toLowerCase();
      return txt.contains(lq);
    }).toList()
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    final months = i.list('months');
    final cm = now.year == year ? now.month - 1 : -1;
    final td = isoDate(now);

    // grille de l'année : une colonne par semaine, lundi en haut
    final start = DateTime(year, 1, 1 - (DateTime(year, 1, 1).weekday - 1));
    final cols = <List<Color?>>[];
    final dec31 = DateTime(year, 12, 31);
    for (var d = start; !d.isAfter(dec31); d = DateTime(d.year, d.month, d.day + 7)) {
      final col = <Color?>[];
      for (var k = 0; k < 7; k++) {
        final x = DateTime(d.year, d.month, d.day + k);
        if (x.year != year) {
          col.add(null);
          continue;
        }
        final v = pts[isoDate(x)];
        col.add(v == null
            ? rc.fill
            : v > q2
                ? rc.accent
                : v > q1
                    ? rc.accent.withValues(alpha: .6)
                    : rc.accent.withValues(alpha: .3));
      }
      cols.add(col);
    }

    return RPage(
      title: i.t('journal'),
      actions: [
        TextButton(
            onPressed: () => setState(() {
                  year--;
                  filter = 'all';
                }),
            child: Text('‹ ${year - 1}', style: TextStyle(color: rc.accent, fontSize: 16))),
        TextButton(
            onPressed: year >= now.year
                ? null
                : () => setState(() {
                      year++;
                      filter = 'all';
                    }),
            child: Text('${year + 1} ›', style: TextStyle(color: year >= now.year ? rc.label3 : rc.accent, fontSize: 16))),
        IconBtn(Icons.add_rounded, i.t('newSession'), () => sessionSheet(context, null)),
      ],
      children: [
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(i.t('year', {'y': year}), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: rc.label)),
              Text(i.tn('sessionsN', inY.length), style: TextStyle(color: rc.label2, fontSize: 15)),
            ]),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (c, bc) {
              final cell = (bc.maxWidth - (cols.length - 1) * 2) / cols.length;
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var w = 0; w < cols.length; w++) ...[
                  if (w > 0) const SizedBox(width: 2),
                  Column(children: [
                    for (var k = 0; k < 7; k++) ...[
                      if (k > 0) const SizedBox(height: 2),
                      Container(
                        width: cell,
                        height: cell,
                        decoration: BoxDecoration(
                          color: cols[w][k] ?? Colors.transparent,
                          borderRadius: BorderRadius.circular(1.5),
                          border: () {
                            final x = DateTime(start.year, start.month, start.day + w * 7 + k);
                            return isoDate(x) == td ? Border.all(color: rc.label, width: 1) : null;
                          }(),
                        ),
                      ),
                    ],
                  ]),
                ],
              ]);
            }),
            const SizedBox(height: 14),
            SizedBox(
              height: 70,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var m = 0; m < 12; m++)
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(
                        height: math.max(2, 48 * mp[m] / mx),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                            color: m == cm ? rc.accent : rc.accent.withValues(alpha: .35),
                            borderRadius: BorderRadius.circular(4)),
                      ),
                      const SizedBox(height: 4),
                      Text(months.length > m ? months[m].substring(0, 1).toUpperCase() : '',
                          style: TextStyle(fontSize: 11, color: rc.label3)),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
        Header(i.t('sessions')),
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(12)),
          child: TextField(
            controller: qc,
            onChanged: (v) => setState(() => q = v),
            style: TextStyle(fontSize: 16, color: rc.label),
            decoration: InputDecoration(
              icon: Icon(Icons.search, color: rc.label3),
              hintText: i.fe('Rechercher (titre, notes, exercice)', 'Search (title, notes, exercise)'),
              hintStyle: TextStyle(color: rc.label3),
              border: InputBorder.none,
            ),
          ),
        ),
        if (types.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              ChipBtn(i.t('all'), filter == 'all', () => setState(() => filter = 'all')),
              if (inY.any((x) => x['ext'] != null)) ChipBtn('COROS', filter == 'coros', () => setState(() => filter = 'coros')),
              if (inY.any((x) => x['prog'] != null))
                ChipBtn(i.fe('Programme', 'Program'), filter == 'prog', () => setState(() => filter = 'prog')),
              for (final k in types)
                ChipBtn(i.tr(Catalog.I.fx[k]?.name ?? k), filter == k, () => setState(() => filter = k)),
            ]),
          ),
        if (list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
            child: Wrap(spacing: 12, runSpacing: 4, children: [
              for (final c in ['cardio', 'ruck', 'upper', 'legs', 'core', 'other'])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: catColors[c], shape: BoxShape.circle)),
                  const SizedBox(width: 5),
                  Text(i.t('cat${c[0].toUpperCase()}${c.substring(1)}'), style: TextStyle(fontSize: 12, color: rc.label2)),
                ]),
            ]),
          ),
        Group(list.isEmpty
            ? [Empty(Icons.directions_walk_rounded, i.t('nothingYear', {'y': year}))]
            : [for (final x in list) SessCell(x, t0.per[x['id']] ?? 0)]),
      ],
    );
  }
}
