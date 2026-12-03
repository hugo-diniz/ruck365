/// Minuteur (intervalles, tenue, repos, Luc Léger) et fiche mouvement.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../core/content.dart';
import '../core/fmt.dart';
import '../core/native.dart';
import '../core/store.dart';
import 'art.dart';
import 'kit.dart';

void beep(double f, [double d = .12, double at = 0, double vol = .8]) => Native.I.call('beep', [f, d, at, vol]);

String tmFmt(num s) {
  final v = math.max(0, s.ceil());
  return '${v ~/ 60}:${pad2(v % 60)}';
}

class Phase {
  final String k, l;
  final int d, i, of;
  Phase(this.k, this.l, this.d, [this.i = 0, this.of = 0]);
}

List<Phase> tmPlan(Map<String, dynamic> o, String lang) {
  final fr = lang == 'fr';
  final mode = o['mode'];
  final n = (o['n'] as num).toInt(), on = (o['on'] as num).toInt(), off = (o['off'] as num? ?? 0).toInt();
  if (mode == 'rest') return [Phase('rest', fr ? 'Repos' : 'Rest', on, 1, 1)];
  final p = [Phase('prep', fr ? 'Prêt' : 'Get ready', 5)];
  if (mode == 'int') {
    for (var i = 0; i < n; i++) {
      p.add(Phase('work', o['lw'] as String? ?? (fr ? 'Rapide' : 'Fast'), on, i + 1, n));
      if (off > 0) p.add(Phase('rest', o['lr'] as String? ?? (fr ? 'Marche' : 'Walk'), off, i + 1, n));
    }
  }
  if (mode == 'hold') {
    for (var i = 0; i < n; i++) {
      p.add(Phase('work', o['lw'] as String? ?? (fr ? 'Tiens' : 'Hold'), on, i + 1, n));
      if (i < n - 1) p.add(Phase('rest', fr ? 'Repos' : 'Rest', off > 0 ? off : 45, i + 1, n));
    }
  }
  return p;
}

class Bip {
  final double t;
  final int s, k, n;
  final bool first;
  Bip(this.t, this.s, this.k, this.n, this.first);
}

/// Luc Léger : palier 1 à 8,5 km/h, +0,5 km/h par palier d'environ 1 min, navettes de 20 m.
List<Bip> llPlan(bool warm) {
  final b = <Bip>[];
  double t = 0;
  for (var s = warm ? 0 : 1; s <= 21; s++) {
    final v = 8 + .5 * s, tt = 72 / v;
    final n = math.max(1, (60 / tt).round());
    for (var k = 1; k <= n; k++) {
      t += tt;
      b.add(Bip(t, s, k, n, k == 1));
    }
  }
  return b;
}

Future<void> timerSheet(BuildContext context, [Map<String, dynamic>? o]) => openSheet(context, (c) => TimerSheet(o));

class TimerSheet extends StatefulWidget {
  final Map<String, dynamic>? o;
  const TimerSheet(this.o, {super.key});
  @override
  State<TimerSheet> createState() => _TimerSheetState();
}

class _TimerSheetState extends State<TimerSheet> {
  late Map<String, dynamic> o = {'mode': 'int', 'n': 6, 'on': 30, 'off': 30, ...?widget.o};
  Timer? tick;
  Stopwatch? sw;
  double offset = 0; // secondes avant le départ (Luc Léger : 5 s)
  bool paused = false;
  List<Phase>? plan;
  List<Bip>? bips;
  int idx = -1, beeped = -1, sched = -1;
  String label = '', big = '–', small = '', cls = '';
  double prog = 0;
  bool doneLL = false;
  int llS = 1;
  double llSec = 0;
  final ctl = <String, TextEditingController>{};

  bool get running => sw != null;

  TextEditingController _c(String k) => ctl.putIfAbsent(k, () => TextEditingController(text: '${o[k] ?? ''}'));

  @override
  void dispose() {
    _stop();
    for (final c in ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _stop() {
    tick?.cancel();
    tick = null;
    sw?.stop();
    Native.I.call('keepAwake', [false]);
  }

  void _read() {
    int g(String k, int lo, int def) => math.max(lo, int.tryParse(ctl[k]?.text ?? '') ?? def);
    if (ctl.containsKey('n')) o['n'] = g('n', 1, 1);
    if (ctl.containsKey('on')) o['on'] = g('on', 5, 30);
    if (ctl.containsKey('off')) o['off'] = g('off', 0, 0);
  }

  void _start() {
    _read();
    final lang = App.read(context).lang;
    Native.I.call('keepAwake', [true]);
    beep(660, .08, 0, .2);
    if (o['mode'] == 'll') {
      bips = llPlan(o['warm'] == true);
      offset = 5;
      for (var i = 0; i < 3; i++) {
        beep(520, .1, 1.6 + i * 1.1);
      }
      beep(880, .4, 5);
    } else {
      plan = tmPlan(o, lang);
      offset = 0;
    }
    idx = -1;
    sched = -1;
    paused = false;
    doneLL = false;
    sw = Stopwatch()..start();
    tick = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    _tick();
  }

  void _tick() {
    if (!mounted || sw == null || paused) return;
    final fr = App.read(context).lang == 'fr';
    final now = sw!.elapsedMilliseconds / 1000 - offset;
    if (bips != null && o['mode'] == 'll') {
      if (now < 0) {
        setState(() {
          label = fr ? 'Départ dans' : 'Starting in';
          big = tmFmt(-now);
          small = '';
        });
        return;
      }
      final b = bips!;
      final j = b.indexWhere((x) => x.t > now);
      if (j < 0) {
        _llEnd();
        return;
      }
      for (var q = math.max(sched + 1, j); q < b.length && b[q].t - now < 1.2; q++) {
        final dt = b[q].t - now;
        final nx = q + 1 < b.length ? b[q + 1] : null;
        if (nx != null && nx.first) {
          beep(880, .12, dt);
          beep(880, .12, dt + .25);
          beep(880, .12, dt + .5);
        } else {
          beep(880, .22, dt);
        }
        sched = q;
      }
      final cur = b[j];
      final prev = j > 0 ? b[j - 1].t : 0.0;
      final stStart = b.firstWhere((x) => x.s == cur.s).t - 72 / (8 + .5 * cur.s);
      llS = cur.s;
      llSec = math.max(0, now - stStart);
      setState(() {
        final kmh = (8 + .5 * cur.s).toStringAsFixed(1);
        label = '${fr ? 'Palier ' : 'Stage '}${cur.s} · ${fr ? kmh.replaceAll('.', ',') : kmh} km/h';
        big = tmFmt(now);
        small = '${fr ? 'Navette ' : 'Shuttle '}${cur.k}/${cur.n}';
        prog = math.min(1, (now - prev) / (cur.t - prev));
        cls = 'work';
      });
      return;
    }
    final p = plan!;
    double acc = 0;
    var i = 0;
    for (; i < p.length; i++) {
      if (now < acc + p[i].d) break;
      acc += p[i].d;
    }
    if (i >= p.length) {
      // fin : trois notes montantes puis un long bip, et une vibration
      beep(660, .18, 0, 1);
      beep(880, .18, .25, 1);
      beep(1100, .18, .5, 1);
      beep(1100, .7, .8, 1);
      HapticFeedback.vibrate();
      Future.delayed(const Duration(milliseconds: 400), HapticFeedback.vibrate);
      _stop();
      setState(() {
        label = fr ? 'Terminé' : 'Done';
        big = '0:00';
        small = '';
        prog = 1;
      });
      return;
    }
    final ph = p[i];
    final left = acc + ph.d - now;
    if (i != idx) {
      idx = i;
      beeped = -1;
      if (ph.k == 'work') {
        beep(1000, .12);
        beep(1000, .12, .18);
      } else if (ph.k == 'rest') {
        beep(500, .3);
      }
      haptic(context);
    }
    final sec = left.ceil();
    if (sec <= 3 && sec >= 1 && beeped != sec && ph.d > 4) {
      beeped = sec;
      beep(760, .07);
    }
    setState(() {
      label = ph.l;
      big = tmFmt(left);
      small = ph.of > 1 || ph.i > 0 ? '${ph.i > 0 ? ph.i : ''}${ph.of > 0 ? ' / ${ph.of}' : ''}' : '';
      prog = (ph.d - left) / ph.d;
      cls = ph.k;
    });
  }

  void _llEnd() {
    beep(440, .7, 0, 1);
    HapticFeedback.vibrate();
    _stop();
    setState(() => doneLL = true);
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    Widget body;
    if (doneLL) {
      final sec = jsRound(llSec);
      final v = jsRound((llS + math.min(59, sec) / 60) * 2) / 2;
      body = CardBox(
        margin: const EdgeInsets.only(top: 14),
        child: Column(children: [
          Text(fr ? 'Ton résultat' : 'Your result', style: TextStyle(color: rc.label2)),
          const SizedBox(height: 6),
          Text('${fr ? 'Palier ' : 'Stage '}$llS + $sec s', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: rc.label)),
          const SizedBox(height: 12),
          Btn(fr ? 'Enregistrer ${i.dec(v)} dans mes tests' : 'Save ${i.dec(v)} to my tests', () {
            final s = App.read(context);
            (s.st['tests'] as List).add(<String, dynamic>{'id': uid(), 'date': isoDate(DateTime.now()), 'k': 'lucleger', 'v': v});
            s.save();
            haptic(context);
            final m = ScaffoldMessenger.of(context);
            Navigator.pop(context);
            toastM(m, i.t('saved', {'p': i.dec(v)}));
          }),
        ]),
      );
    } else if (!running) {
      final mode = o['mode'] as String;
      Widget num(String k, String l) => InCell(l, Field(_c(k), kb: TextInputType.number));
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Seg<String>([
          ('int', fr ? 'Intervalles' : 'Intervals'),
          ('hold', fr ? 'Tenue' : 'Hold'),
          ('rest', fr ? 'Repos' : 'Rest'),
          ('ll', 'Luc Léger'),
        ], mode, (v) {
          _read();
          setState(() {
            o['mode'] = v;
            if (v == 'hold' && o['on'] == 30 && o['off'] == 30) {
              o['n'] = 3;
              o['off'] = 45;
            }
            for (final c in ctl.values) {
              c.dispose();
            }
            ctl.clear();
          });
        }),
        const SizedBox(height: 14),
        if (mode == 'll') ...[
          CardBox(
              child: Text(
                  fr
                      ? "Navettes de 20 m au rythme des bips. Palier 1 à 8,5 km/h, puis +0,5 km/h par palier d'environ 1 minute ; 3 bips annoncent chaque nouveau palier. Pose le téléphone à portée d'oreille, volume à fond."
                      : '20 m shuttles to the beeps. Stage 1 at 8.5 km/h, then +0.5 km/h per ~1 minute stage; 3 beeps announce each new stage. Put the phone within earshot, volume up.',
                  style: TextStyle(color: rc.label2, height: 1.5))),
          const SizedBox(height: 12),
          Group([
            SwitchListTile(
              value: o['warm'] == true,
              title: Text(fr ? "Palier 0 d'échauffement (8 km/h)" : 'Warm-up stage 0 (8 km/h)', style: TextStyle(color: rc.label)),
              onChanged: (v) => setState(() => o['warm'] = v),
            ),
          ]),
        ] else if (mode == 'rest')
          Group([num('on', fr ? 'Durée (s)' : 'Duration (s)')])
        else
          Group([
            num('n', mode == 'hold' ? (fr ? 'Séries' : 'Sets') : (fr ? 'Répétitions' : 'Reps')),
            num('on', mode == 'hold' ? (fr ? 'Tenue (s)' : 'Hold (s)') : (fr ? 'Effort (s)' : 'Work (s)')),
            num('off', fr ? 'Repos (s)' : 'Rest (s)'),
          ]),
        const SizedBox(height: 16),
        Btn(fr ? 'Démarrer' : 'Start', _start),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
              fr
                  ? "L'écran reste allumé pendant le minuteur. Bips : 2 aigus = effort, 1 grave = repos, 3 courts = dernières secondes."
                  : 'The screen stays on while the timer runs. Beeps: 2 high = work, 1 low = rest, 3 short = last seconds.',
              style: TextStyle(fontSize: 13, color: rc.label3)),
        ),
      ]);
    } else {
      final bg = cls == 'work' ? rc.accent : (cls == 'rest' ? rc.greenF : rc.card);
      final fg = cls == 'work' || cls == 'rest' ? Colors.white : rc.label;
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Column(children: [
            Text(label, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: fg)),
            FittedBox(child: Text(big, style: TextStyle(fontSize: 96, fontWeight: FontWeight.w700, color: fg, height: 1.1))),
            Text(small, style: TextStyle(fontSize: 16, color: fg.withValues(alpha: .8))),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: prog.clamp(0, 1), minHeight: 8, color: fg, backgroundColor: fg.withValues(alpha: .25)),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52), foregroundColor: rc.label),
              onPressed: () {
                setState(() => paused = !paused);
                if (paused) {
                  sw!.stop();
                } else {
                  sched = -1;
                  sw!.start();
                }
              },
              child: Text(paused ? (fr ? 'Reprendre' : 'Resume') : 'Pause'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52), backgroundColor: rc.redF),
              onPressed: () {
                if (o['mode'] == 'll' && bips != null) {
                  _llEnd();
                } else {
                  _stop();
                  setState(() {
                    sw = null;
                    plan = null;
                  });
                }
              },
              child: Text(o['mode'] == 'll' ? (fr ? "J'arrête" : "I'm out") : (fr ? 'Arrêter' : 'Stop')),
            ),
          ),
        ]),
      ]);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar(fr ? 'Minuteur' : 'Timer', right: i.t('done'), onRight: () {
            _stop();
            Navigator.pop(context);
          }),
          const SizedBox(height: 8),
          body,
        ]),
      ),
    );
  }
}

/// Fiche d'un mouvement : animation, points clés, minuteur, vidéos.
Future<void> moveSheet(BuildContext context, String k, [Map<String, dynamic>? tm]) {
  final m = Content.I.mv[k] as Map?;
  if (m == null) return Future.value();
  return openSheet(context, (c) {
    final i = c.i;
    final rc = c.rc;
    final fr = i.lang == 'fr';
    final cues = m['c'] as List;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetBar(i.tr(m['n']), right: i.t('done'), onRight: () => Navigator.pop(c)),
        const SizedBox(height: 8),
        CardBox(padding: const EdgeInsets.all(8), child: Center(child: MoveAnim(k, height: 200))),
        Header(fr ? 'Points clés' : 'Key points'),
        Group([
          for (var n = 0; n < cues.length; n++)
            Cell(
              lead: CircleAvatar(radius: 14, backgroundColor: rc.fill, child: Text('${n + 1}', style: TextStyle(fontWeight: FontWeight.w700, color: rc.accent))),
              title: i.tr(cues[n]),
            ),
        ]),
        if (tm != null) ...[
          const SizedBox(height: 12),
          Btn(tm['mode'] == 'll' ? (fr ? 'Lancer la bande Luc Léger' : 'Start the beep test') : (fr ? 'Lancer le minuteur' : 'Start the timer'), () {
            final nav = Navigator.of(c);
            final outer = nav.context;
            nav.pop();
            timerSheet(outer, tm);
          }),
        ],
        const SizedBox(height: 12),
        Group([
          Cell(
            title: fr ? 'Voir des vidéos de démonstration' : 'Watch demo videos',
            titleColor: rc.accent,
            chevron: true,
            onTap: () => native.invokeMethod('openUrl', 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(m['q'] as String)}'),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
              fr
                  ? "Recherche YouTube : choisis une vidéo d'un coach ou d'une source militaire et regarde surtout la posture."
                  : 'YouTube search: pick a video from a coach or military source and focus on form.',
              style: TextStyle(fontSize: 13, color: rc.label3)),
        ),
      ]),
    );
  });
}

String testName(String k, String lang) => tr(Catalog.I.tests[k]?.name ?? k, lang);
