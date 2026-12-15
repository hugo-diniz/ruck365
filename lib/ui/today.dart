import 'package:flutter/material.dart';

import '../core/plan.dart';
import 'plan_ui.dart';
import 'record.dart';
import '../core/catalog.dart';
import '../core/fmt.dart';
import '../core/i18n.dart';
import '../core/logic.dart';
import '../main.dart';
import 'kit.dart';
import 'sheets.dart';
import 'settings.dart';
import '../core/features.dart';
import '../core/coros.dart';
import 'art.dart';
import 'more_sheets.dart';
import 'pages.dart';
import 'tools.dart';
import 'wallet.dart';

/// Ligne de séance réutilisée dans l'accueil et le journal.
class SessCell extends StatelessWidget {
  final Map<String, dynamic> s;
  final double pts;
  const SessCell(this.s, this.pts, {super.key});

  static String fxSum(Map e, I18n i) {
    final lang = i.lang;
    String n(dynamic v) => fmtDec(numOf(v), lang);
    final fx = Catalog.I.fx[e['t']];
    final nm = fx == null ? '${e['t']}' : tr(fx.name, lang);
    switch (e['t']) {
      case 'ruck':
        return '$nm ${n(e['km'])} km · ${n(e['kg'])} kg';
      case 'course':
      case 'trail':
      case 'marche':
      case 'rando':
        return '$nm ${n(e['km'])} km';
      case 'velo':
        return numOf(e['km']) != 0 ? '$nm ${n(e['km'])} km' : '$nm ${n(e['min'])} min';
      case 'gainage':
        return '$nm ${n(e['s'])} s';
      case 'natation':
        return '$nm ${n(e['m'])} m';
      case 'autre':
        return '${n(e['min'])} min';
      case 'muscu':
      case 'cardio':
      case 'rameur':
      case 'corde':
      case 'combat':
      case 'sportco':
      case 'skifond':
      case 'ski':
      case 'pagaie':
      case 'yoga':
        return '$nm ${n(e['min'])} min';
    }
    return '${n(e['reps'])} ${nm.toLowerCase()}';
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final eff = [for (final e in s['efforts'] as List) fxSum(e as Map, i)].join(' · ');
    final rpe = s['rpe'] != null ? ' · ${s['rpe']}/10' : '';
    return Cell(
      lead: Container(
          width: 10, height: 10, decoration: BoxDecoration(color: catColors[catOf(s)], shape: BoxShape.circle)),
      title: (s['title'] as String?)?.isNotEmpty == true ? s['title'] as String : i.t('editSession'),
      sub: '${i.dShort(s['date'] as String)} · $eff$rpe',
      trail: Text(i.n(pts), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
      chevron: true,
      onTap: () => sessionSheet(context, s),
    );
  }
}

class TodayView extends StatelessWidget {
  const TodayView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final now = DateTime.now();
    final ss = s.sessions;
    final t0 = totals(ss, now);
    final sk = streak(ss, now);
    final ys = sums(ss, (x) => (x['date'] as String).startsWith('${t0.y}-'));
    final mon = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final dayShort = i.list('dayShort');
    final td = isoDate(now);
    final days = [
      for (var k = 0; k < 7; k++)
        () {
          final d = DateTime(mon.year, mon.month, mon.day + k);
          final key = isoDate(d);
          return (ss.any((x) => x['date'] == key), key == td, dayShort.isEmpty ? '' : dayShort[d.weekday % 7]);
        }()
    ];
    final wkN = t0.weeks[t0.wk]?.n ?? 0;
    final goal = dayGoal(s);
    final actDays = weekDays(s);
    final p = Catalog.I.profile(s.me['goal'] as String? ?? 'osce');
    final sex = s.me['sex'] as String? ?? 'H';
    final r = readiness(p, sex, s.tests, now);
    final pr = r.pr;
    final recent = [...ss]..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    final big = i.n(t0.week);
    final name = (s.me['name'] as String?) ?? '';

    final pg = Prog(s);
    final pp = pg.progress();
    final dec = now.month == 12;
    final nAd = (s.advent['done'] as Map).keys.where((k) => '$k'.startsWith('${now.year}-')).length;
    final cxH = s.coros['on'] == true && s.coros['h'] != null && Coros.I.has;
    return RPage(
      title: i.t('today'),
      overlay: s.st['season'] != false ? const SeasonLayer() : null,
      actions: [
        IconBtn(Icons.timer_outlined, i.fe('Minuteur', 'Timer'), () => timerSheet(context)),
        IconBtn(Icons.settings_outlined, i.t('settings'), () => settingsSheet(context)),
        IconBtn(Icons.add_rounded, i.t('newSession'), () => sessionSheet(context, null)),
      ],
      children: [
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.t('thisWeek') + (name.isNotEmpty ? ' · $name' : ''),
                      style: TextStyle(fontSize: 16, color: rc.label2)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(TextSpan(children: [
                      TextSpan(
                          text: big,
                          style: TextStyle(
                              fontSize: 64, fontWeight: FontWeight.w700, color: rc.label, height: 1.05, letterSpacing: -1)),
                      TextSpan(
                          text: ' ${i.t('pts')}',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: rc.label2)),
                    ])),
                  ),
                  const SizedBox(height: 4),
                  Text.rich(TextSpan(style: TextStyle(fontSize: 15, color: rc.label2), children: [
                    TextSpan(text: '${i.t('score', {'y': t0.y})} · '),
                    TextSpan(
                        text: '${i.n(t0.year)} ${i.t('pts')}',
                        style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
                  ])),
                ]),
              ),
              Ring(actDays, goal, unit: i.fe('jours', 'days')),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              for (final (on, today, l) in days)
                Expanded(
                  child: Column(children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: on ? rc.greenF : rc.fill,
                        border: today ? Border.all(color: rc.accent, width: 2) : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(l, style: TextStyle(fontSize: 12, color: rc.label2)),
                  ]),
                ),
            ]),
            const SizedBox(height: 10),
            Text(wkN >= weekMin ? i.t('bonusOk') : i.tn('bonusLeft', weekMin - wkN),
                style: TextStyle(fontSize: 15, color: rc.label2)),
          ]),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (k, v, l) in [
            (0, i.n(ys.km), i.t('kmRuck')),
            (1, i.n(ys.pu), i.t('pushups')),
            (2, '$sk', i.tn('streak', sk)),
          ]) ...[
            if (k > 0) const SizedBox(width: 10),
            Expanded(
              child: CardBox(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: rc.label)),
                  Text(l, maxLines: 2, style: TextStyle(fontSize: 13, color: rc.label2)),
                ]),
              ),
            ),
          ],
        ])),
        if (s.f('gps')) const RecordButton(),
        if (s.routine['on'] == true) const RoutineCard(),
        if (Plan(s).on)
          const Padding(padding: EdgeInsets.only(top: 12), child: PlanCell())
        else if (pg.on && pp.n < pp.tot)
          const Padding(padding: EdgeInsets.only(top: 12), child: ProgCell()),
        if (cxH)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Group([Cell(title: 'COROS', sub: corosChips(context), chevron: true, onTap: () => corosSheet(context))]),
          ),
        if (s.f('wallet')) const WalletCardSmall(),
        if (dec && s.f('advent')) ...[
          Header(i.t('advent')),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border(top: BorderSide(color: const Color(0xFFE53935).withValues(alpha: .8), width: 4)),
            ),
            child: Group([
              Cell(
                title: i.tn('adventSub', nAd),
                sub: i.t('adventHint'),
                chevron: true,
                onTap: () => openPage(context, const AdventView()),
              ),
            ]),
          ),
        ],
        if (s.mil) Header('${i.t('goal')} · ${i.tr(p.name)}'),
        if (s.mil) Group([
          Cell(
            lead: Text('${r.pc}%',
                style: TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w700, color: rc.lv(r.complete ? r.lvl : null))),
            title: readyTitle(r, i),
            sub: pr == null ? null : '${i.t('priority')}${i.lang == 'fr' ? ' : ' : ': '}${i.tr(Catalog.I.tests[pr.c.k]!.name)}',
            chevron: true,
            onTap: () => ShellState.of(context)?.goName('ready'),
          ),
          if (pr != null && Catalog.I.sugg[pr.c.k] != null)
            Cell(
              title: i.t('suggestion'),
              sub: i.tr(Catalog.I.advice[pr.c.k]),
              trail: Btn(i.t('start'), () => startSuggestion(context, pr.c.k), small: true),
            ),
        ]),
        Header(i.t('recent')),
        Group(recent.isEmpty
            ? [Empty(Icons.directions_walk_rounded, i.t('noSession'))]
            : [
                for (final x in recent.take(4)) SessCell(x, t0.per[x['id']] ?? 0),
                Cell(title: i.t('seeAll'), titleColor: rc.accent, chevron: true, onTap: () => ShellState.of(context)?.goName('log')),
              ]),
      ],
    );
  }
}

String readyTitle(Readiness r, I18n i) {
  if (!r.complete) return i.t('tested', {'a': r.tested, 'b': r.crit.length});
  if (r.ok) return i.t('readyLvl', {'l': i.t('lv${r.lvl > 2 ? 2 : r.lvl}')});
  return i.tn('below', r.below);
}

void startSuggestion(BuildContext context, String k) {
  final i = context.i;
  final eff = [for (final e in Catalog.I.sugg[k] ?? const <Map<String, dynamic>>[]) Map<String, dynamic>.from(e)];
  sessionSheet(context, null, preset: {'title': i.tr(Catalog.I.tests[k]!.name), 'efforts': eff});
}


/// Routine pompes : matin et soir, validée par la COROS ou à la main.
class RoutineCard extends StatelessWidget {
  const RoutineCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final r = s.routine;
    final td = isoDate(DateTime.now());
    final d = rtDone(s, td);
    final sk = rtStreak(s);
    Widget tile(String sl) {
      final x = sl == 'am' ? d.am : d.pm;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: x != null ? rc.greenF.withValues(alpha: .16) : rc.fill, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(sl == 'am' ? Icons.wb_sunny_rounded : Icons.nightlight_round, size: 20, color: sl == 'am' ? rc.orangeF : rc.accent),
              const SizedBox(width: 6),
              Expanded(child: Text(i.t(sl == 'am' ? 'rtAm' : 'rtPm'), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label))),
              Text('${r[sl]}', style: TextStyle(fontSize: 13, color: rc.label2)),
            ]),
            const SizedBox(height: 10),
            if (x != null) ...[
              Text('✓ ${i.t('rtDone')}', style: TextStyle(color: rc.green, fontWeight: FontWeight.w700)),
              Text('${i.n(numOf(((x['efforts'] as List).firstOrNull as Map?)?['reps'] ?? r['n']))} ${i.t('pushups')}${x['ext'] != null ? ' · COROS' : ''}',
                  style: TextStyle(fontSize: 13, color: rc.label2)),
            ] else
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: rc.card, foregroundColor: rc.accent, minimumSize: const Size(0, 38)),
                onPressed: () {
                  final x = <String, dynamic>{
                    'id': uid(),
                    'date': td,
                    'title': i.t(sl == 'am' ? 'rtAmT' : 'rtPmT'),
                    'efforts': [
                      <String, dynamic>{'t': 'pompes', 'reps': r['n']}
                    ],
                    'rpe': null,
                    'notes': '',
                    'routine': sl,
                  };
                  (s.st['sessions'] as List).add(x);
                  s.save();
                  haptic(context);
                  toast(context, i.t('rtSaved'), action: i.t('undo'), onAction: () => s.remove('sessions', x['id'] as String));
                },
                child: Text(i.t('rtDoIt')),
              ),
          ]),
        ),
      );
    }

    return CardBox(
      margin: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => routineSheet(context),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Expanded(child: Text(i.t('rtTitle', {'n': r['n']}), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label))),
              Text(sk > 0 ? i.tn('rtStreak', sk) : i.t('rtStreak0'), style: TextStyle(fontSize: 14, color: rc.label2)),
              Icon(Icons.chevron_right, color: rc.label3),
            ]),
          ),
        ),
        Row(children: [tile('am'), const SizedBox(width: 10), tile('pm')]),
      ]),
    );
  }
}
