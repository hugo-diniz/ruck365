/// Feuilles de réglage : routine pompes, notifications, COROS, présentation, rapport de plantage, formulaire.
library;

import '../core/hooks.dart';
import '../core/plan.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../core/coros.dart';
import '../core/features.dart';
import '../core/native.dart';
import '../core/store.dart';
import 'art.dart';
import 'kit.dart';
import 'tools.dart';

Future<String?> pickTime(BuildContext c, String cur) async {
  final (h, m) = hmOf(cur);
  final t = await showTimePicker(context: c, initialTime: TimeOfDay(hour: h, minute: m));
  if (t == null) return null;
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class TimeCell extends StatelessWidget {
  final String label, value;
  final ValueChanged<String> onPick;
  const TimeCell(this.label, this.value, this.onPick, {super.key});
  @override
  Widget build(BuildContext context) => Cell(
        title: label,
        trail: Text(value, style: TextStyle(fontSize: 17, color: context.rc.accent, fontWeight: FontWeight.w500)),
        onTap: () async {
          final v = await pickTime(context, value);
          if (v != null) onPick(v);
        },
      );
}

class SwCell extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const SwCell(this.label, this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => SwitchListTile(
        value: value,
        title: Text(label, style: TextStyle(fontSize: 17, color: context.rc.label)),
        activeTrackColor: context.rc.greenF,
        onChanged: onChanged,
      );
}

Widget sheetBody(BuildContext c, String title, List<Widget> children, {String? back, VoidCallback? onBack}) {
  final i = c.i;
  return Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
    child: DraggableScrollableSheet(
      expand: false,
      initialChildSize: .9,
      maxChildSize: .97,
      builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        SheetBar(title, left: back, onLeft: onBack, right: i.t('done'), onRight: () => Navigator.pop(c)),
        ...children,
      ]),
    ),
  );
}

/* ---------------- routine pompes ---------------- */

Future<void> routineSheet(BuildContext context) => openSheet(context, (c) => const _Routine());

class _Routine extends StatefulWidget {
  const _Routine();
  @override
  State<_Routine> createState() => _RoutineState();
}

class _RoutineState extends State<_Routine> {
  late final n = TextEditingController(text: '${App.read(context).routine['n']}');
  @override
  void dispose() {
    n.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final r = s.routine;
    final fr = i.lang == 'fr';
    final cx = Coros.I.has && s.coros['on'] == true;
    return sheetBody(context, i.t('rtSet'), [
      EmptyIl('pullup', '', i.t(cx ? 'rtHint' : 'rtHintNoCx', {'n': r['n']})),
      Group([
        Cell(
          lead: const SizedBox(width: 60, height: 40, child: MoveAnim('pushup', height: 40)),
          title: fr ? 'Voir le mouvement' : 'See the movement',
          titleColor: context.rc.accent,
          chevron: true,
          onTap: () => moveSheet(context, 'pushup'),
        ),
      ]),
      const SizedBox(height: 12),
      Group([
        SwCell(i.t('rtOn'), r['on'] == true, (v) {
          r['on'] = v;
          s.save();
        }),
        InCell(
            i.t('rtCount'),
            Field(n, kb: TextInputType.number, onChanged: (v) {
              r['n'] = (int.tryParse(v) ?? 25).clamp(1, 300);
              s.save();
            })),
      ]),
      Header(i.t('rtRem')),
      Group([
        SwCell(i.t('rtRem'), r['rem'] == true, (v) {
          r['rem'] = v;
          s.save();
        }),
        TimeCell(i.t('rtAmTime'), '${r['am']}', (v) {
          r['am'] = v;
          s.save();
        }),
        TimeCell(i.t('rtPmTime'), '${r['pm']}', (v) {
          r['pm'] = v;
          s.save();
        }),
      ]),
      const Header('COROS'),
      Group([
        SwCell(i.t('rtCx'), r['coros'] == true, (v) {
          r['coros'] = v;
          s.save();
        }),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
        child: Text(i.t('rtFoot'), style: TextStyle(fontSize: 13, color: context.rc.label3)),
      ),
    ]);
  }
}

/* ---------------- notifications ---------------- */

Future<void> notifSheet(BuildContext context) => openSheet(context, (c) => const _Notif());

class _Notif extends StatefulWidget {
  const _Notif();
  @override
  State<_Notif> createState() => _NotifState();
}

class _NotifState extends State<_Notif> {
  bool allowed = true;
  Map<String, dynamic>? diag;
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!Native.I.available) return;
    final ok = await Native.I.flag('notifAllowed');
    Map<String, dynamic>? dg;
    try {
      dg = (jsonDecode(await Native.I.str('notifDiag')) as Map).cast<String, dynamic>();
    } catch (_) {}
    if (mounted) {
      setState(() {
        allowed = ok;
        diag = dg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final n = s.notif, r = s.routine, rem = s.m('rem');
    final np = n['prog'] as Map, nw = n['week'] as Map, na = n['advent'] as Map;
    final dn = i.list('dayShort');
    const order = [1, 2, 3, 4, 5, 6, 0];
    final days = np['days'] as List;
    return sheetBody(context, i.t('nTitle'), [
      if (!Native.I.available)
        Padding(padding: const EdgeInsets.all(8), child: Text(i.t('nApp'), style: TextStyle(color: rc.label2)))
      else if (!allowed)
        CardBox(
          margin: const EdgeInsets.only(bottom: 12, top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.t('nOff'), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
            const SizedBox(height: 6),
            Text(i.t('nOffTxt'), style: TextStyle(color: rc.label2)),
            const SizedBox(height: 12),
            Btn(i.t('nAllow'), () async {
              s.st['notifAsked'] = true;
              s.save();
              await Native.I.call('notifRequest');
              Future.delayed(const Duration(milliseconds: 1500), _check);
            }),
          ]),
        ),
      if (Native.I.available && diag != null) ...[
        Header(fr ? 'État des rappels' : 'Reminder status'),
        Group([
          _diagCell(context, fr ? 'Autorisation' : 'Permission', diag!['perm'] == true && diag!['enabled'] == true,
              fr ? 'Ruck 365 peut afficher des notifications' : 'Ruck 365 can show notifications', fr ? 'Autoriser' : 'Allow', () async {
            await Native.I.call('notifRequest');
            Future.delayed(const Duration(milliseconds: 1500), _check);
          }),
          _diagCell(context, fr ? 'Canal « Séances du plan »' : '“Plan sessions” channel', !((diag!['blocked'] as List?) ?? const []).contains('plan'),
              fr ? 'Affichage en haut de l\'écran' : 'Heads-up display', fr ? 'Réglages' : 'Settings', () => Native.I.call('notifSettings')),
          _diagCell(context, fr ? 'À l\'heure pile' : 'On time', diag!['exact'] == true,
              fr ? 'Sinon, rappels à quelques minutes près' : 'Otherwise within a few minutes', fr ? 'Activer' : 'Enable', () async {
            await Native.I.call('exactSettings');
            Future.delayed(const Duration(seconds: 2), _check);
          }),
          _diagCell(context, fr ? 'Batterie' : 'Battery', diag!['battery'] == true,
              fr
                  ? 'Samsung, Xiaomi, Huawei… peuvent bloquer les rappels : mets Ruck 365 en « Non restreinte »'
                  : 'Some phones block reminders: set Ruck 365 to “Unrestricted”',
              fr ? 'Réglages' : 'Settings', () async {
            await Native.I.call('batterySettings');
            Future.delayed(const Duration(seconds: 2), _check);
          }),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
              diag!['next'] == null
                  ? (fr ? '${diag!['n']} rappels programmés.' : '${diag!['n']} reminders scheduled.')
                  : (fr
                      ? 'Prochain rappel : ${_when(DateTime.fromMillisecondsSinceEpoch((diag!['next'] as num).toInt()), true)} · ${diag!['nextTitle']}'
                      : 'Next: ${_when(DateTime.fromMillisecondsSinceEpoch((diag!['next'] as num).toInt()), false)} · ${diag!['nextTitle']}'),
              style: TextStyle(fontSize: 13, color: rc.label2)),
        ),
        if (notifErr != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text('${fr ? 'Erreur' : 'Error'} : $notifErr', style: const TextStyle(fontSize: 13, color: Color(0xFFFF3B30))),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), foregroundColor: rc.accent),
          onPressed: () {
            Native.I.call('notifSoon', [
              fr ? 'Ruck 365 · rappel test' : 'Ruck 365 · test reminder',
              fr ? 'Les rappels programmés arrivent bien, même app fermée. 💪' : 'Scheduled reminders work, even with the app closed. 💪'
            ]);
            toast(context, fr ? 'Rappel test dans 1 minute : ferme l\'app et verrouille l\'écran.' : 'Test reminder in 1 minute: close the app and lock the screen.');
          },
          icon: const Icon(Icons.alarm_rounded),
          label: Text(fr ? 'Rappel test dans 1 minute' : 'Test reminder in 1 minute'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), foregroundColor: rc.accent),
          onPressed: () {
            Hooks.I.rearm();
            Future.delayed(const Duration(seconds: 1), _check);
            toast(context, fr ? 'Rappels reprogrammés' : 'Reminders rescheduled');
          },
          icon: const Icon(Icons.refresh_rounded),
          label: Text(fr ? 'Reprogrammer les rappels' : 'Reschedule reminders'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), foregroundColor: rc.accent),
          onPressed: () {
            Native.I.call('notifTest', [
              'plan',
              fr ? 'Ruck 365 · test' : 'Ruck 365 · test',
              fr ? 'Si tu lis ceci, les rappels arrivent bien. 💪' : 'If you can read this, reminders work. 💪'
            ]);
            Future.delayed(const Duration(seconds: 2), _check);
          },
          icon: const Icon(Icons.notifications_active_outlined),
          label: Text(fr ? 'Envoyer une notification test' : 'Send a test notification'),
        ),
      ],
      Header(i.t('nDaily')),
      Group([
        SwCell(i.t('nDaily'), rem['on'] == true, (v) {
          rem['on'] = v;
          s.save();
        }),
        TimeCell(i.t('nTime'), '${rem['h'].toString().padLeft(2, '0')}:${rem['m'].toString().padLeft(2, '0')}', (v) {
          final (h, m) = hmOf(v);
          rem['h'] = h;
          rem['m'] = m;
          s.save();
        }),
      ]),
      Header(i.t('nRoutine')),
      Group([
        SwCell(i.t('nRoutine'), r['on'] == true && r['rem'] == true, (v) {
          r['rem'] = v;
          if (v) r['on'] = true;
          s.save();
        }),
        TimeCell(i.t('rtAm'), '${r['am']}', (v) {
          r['am'] = v;
          s.save();
        }),
        TimeCell(i.t('rtPm'), '${r['pm']}', (v) {
          r['pm'] = v;
          s.save();
        }),
      ]),
      Header(Plan(s).on ? (fr ? 'Séances du plan' : 'Plan sessions') : i.t('nProg')),
      Group([
        SwCell(Plan(s).on ? (fr ? 'Rappels du plan' : 'Plan reminders') : i.t('nProg'), np['on'] == true, (v) {
          np['on'] = v;
          s.save();
        }),
        if (!Plan(s).on) Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(children: [
            Expanded(child: Text(i.t('nDays'), style: TextStyle(fontSize: 17, color: rc.label))),
            for (final d in order)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: GestureDetector(
                  onTap: () {
                    if (days.contains(d)) {
                      days.remove(d);
                    } else {
                      days.add(d);
                    }
                    s.save();
                  },
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: days.contains(d) ? rc.accent : rc.fill,
                    child: Text(dn.length > d ? dn[d].substring(0, 1).toUpperCase() : '$d',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: days.contains(d) ? rc.onAccent : rc.label)),
                  ),
                ),
              ),
          ]),
        ),
        TimeCell(i.t('nTime'), '${np['t']}', (v) {
          np['t'] = v;
          s.save();
        }),
      ]),
      if (Plan(s).on)
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
                fr
                    ? 'Les jours d\'entraînement de ton plan, à cette heure : la séance du jour avec boutons Commencer / Version courte / Demain, un rattrapage à 20 h 30 si ce n\'est pas fait, la semaine à venir le dimanche à 19 h, les bilans et le compte à rebours.'
                    : 'Your plan days, at this time: today\'s session with Start / Short / Tomorrow buttons, a catch-up at 8:30 pm, next week on Sunday 7 pm, checks and countdown.',
                style: TextStyle(fontSize: 13, color: rc.label2)))
      else if (s.prog?['on'] != true)
        Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text(i.t('nProgOff'), style: TextStyle(fontSize: 13, color: rc.label3))),
      Header(fr ? "Défi de l'Avent" : 'Advent challenge'),
      Group([
        SwCell(fr ? 'Porte du jour (1er au 24 déc.)' : 'Daily door (Dec 1–24)', na['on'] == true, (v) {
          na['on'] = v;
          s.save();
        }),
        TimeCell(i.t('nTime'), '${na['t']}', (v) {
          na['t'] = v;
          s.save();
        }),
      ]),
      Header(i.t('nWeek')),
      Group([
        SwCell(i.t('nWeek'), nw['on'] == true, (v) {
          nw['on'] = v;
          s.save();
        }),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(children: [
            Expanded(child: Text(i.t('nDay'), style: TextStyle(fontSize: 17, color: rc.label))),
            SizedBox(
              width: 200,
              child: Seg<int>([for (final d in [5, 6, 0]) (d, dn.length > d ? dn[d] : '$d')], (nw['day'] as num).toInt(), (v) {
                nw['day'] = v;
                s.save();
              }),
            ),
          ]),
        ),
        TimeCell(i.t('nTime'), '${nw['t']}', (v) {
          nw['t'] = v;
          s.save();
        }),
      ]),
      if (Native.I.available) ...[
        const SizedBox(height: 12),
        Group([
          Cell(
              title: i.t('nTest'),
              titleColor: rc.accent,
              onTap: () => Native.I.call('notifTest', ['rappels', i.t('nTestT'), i.t('nTestB')])),
          Cell(title: i.t('nAndroid'), titleColor: rc.accent, onTap: () => Native.I.call('notifSettings')),
        ]),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
        child: Text(i.t('nFoot'), style: TextStyle(fontSize: 13, color: rc.label3)),
      ),
    ]);
  }
}

/* ---------------- COROS ---------------- */

Future<void> corosSheet(BuildContext context) => openSheet(context, (c) => const _CorosSheet());

class _CorosSheet extends StatefulWidget {
  const _CorosSheet();
  @override
  State<_CorosSheet> createState() => _CorosSheetState();
}

class _CorosSheetState extends State<_CorosSheet> {
  bool armed = false, log = false;
  String logTxt = '';
  TextEditingController? kgCtl;

  @override
  void dispose() {
    kgCtl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final c = s.coros;
    final on = Coros.I.has && c['on'] == true;
    final h = (c['h'] as Map?) ?? {};
    final res = c['res'] as Map?;
    final err = '${c['err'] ?? ''}';
    List<Widget> body;
    if (!Coros.I.has) {
      body = [EmptyIl('watch', i.t('cxSub'), i.t('cxAppOnly'))];
    } else if (!on) {
      body = [
        EmptyIl('watch', i.t('cxSub'), i.t('cxIntro')),
        Header(i.t('cxRegion')),
        Seg<String>([('', i.t('auto')), ('eu', i.t('cxEurope')), ('us', i.t('cxUSA')), ('cn', i.t('cxChina'))], '${c['region'] ?? ''}', (v) {
          c['region'] = v;
          s.save();
        }),
        Header(i.t('cxFirst')),
        Seg<String>([('30', i.t('cxDays30')), ('90', i.t('cxDays90')), ('year', i.t('cxYear'))], '${c['first']}', (v) {
          c['first'] = v == 'year' ? 'year' : int.parse(v);
          s.save();
        }),
        const SizedBox(height: 16),
        Btn(i.t('cxConnect'), () {
          c['err'] = '';
          c['last'] = '';
          s.save();
          Native.I.call('corosConnect', ['${c['region'] ?? ''}']);
          toast(context, i.t('cxOpening'));
        }),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(err, style: TextStyle(color: rc.red))),
        Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Text(i.t('cxPrivacy'), style: TextStyle(fontSize: 13, color: rc.label3))),
      ];
    } else {
      body = [
        const SizedBox(height: 8),
        Group([
          Cell(
            title: i.t('cxStatusOn'),
            sub: Coros.I.busy ? i.t('cxSyncing') : Coros.I.lastTxt(),
            trail: Btn(Coros.I.busy ? '…' : i.t('cxSync'), Coros.I.busy ? null : () => Coros.I.sync(), small: true),
          ),
          if (h.isNotEmpty) Cell(title: 'COROS', sub: corosChips(context)),
        ]),
        if (err.isNotEmpty)
          Padding(padding: const EdgeInsets.all(8), child: Text(err, style: TextStyle(color: rc.red)))
        else if (res != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
                i.t('cxRes', {'f': res['found'], 'a': res['added']}) +
                    (res['found'] == 0 && ((res['chars'] as num?) ?? 0) > 40 ? ' ${i.t('cxResBad')}' : ''),
                style: TextStyle(fontSize: 13, color: rc.label3)),
          ),
        if (Coros.I.modes().isNotEmpty) ...[
          Header(i.fe('Tes modes de la montre', 'Your watch modes')),
          Group([
            for (final (nm, ty) in Coros.I.modes())
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                child: Row(children: [
                  Expanded(child: Text(nm, style: TextStyle(fontSize: 17, color: rc.label))),
                  DropdownButton<String>(
                    value: ty,
                    underline: const SizedBox(),
                    items: [
                      for (final k in const ['ruck', 'course', 'trail', 'marche', 'rando', 'velo', 'natation', 'muscu', 'cardio', 'rameur', 'corde', 'combat', 'sportco', 'skifond', 'ski', 'pagaie', 'yoga', 'autre'])
                        if (Catalog.I.fx.containsKey(k)) DropdownMenuItem(value: k, child: Text(i.tr(Catalog.I.fx[k]!.name))),
                    ],
                    onChanged: (v) async {
                      if (v == null || v == ty) return;
                      toast(context, i.fe('$nm → ${i.tr(Catalog.I.fx[v]!.name)} : réimport en cours…', '$nm → ${i.tr(Catalog.I.fx[v]!.name)}: re-importing…'));
                      await Coros.I.remap(nm, v);
                    },
                  ),
                ]),
              ),
            InCell(
                i.fe('Charge du ruck importé (kg)', 'Imported ruck load (kg)'),
                Field(kgCtl ??= TextEditingController(text: '${c['kg'] ?? 10}'), kb: TextInputType.number, onChanged: (v) {
                  c['kg'] = (int.tryParse(v) ?? 10).clamp(0, 60);
                  s.save();
                })),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
                i.fe("Un mode personnalisé de ta montre (comme « Sport(9807) ») : choisis ce qu'il représente. Ses séances sont réimportées avec ce type, et les prochaines aussi.",
                    'A custom mode on your watch (like “Sport(9807)”): pick what it is. Its sessions are re-imported with that type, and future ones too.'),
                style: TextStyle(fontSize: 13, color: rc.label3)),
          ),
        ],
        Header(i.t('cxMapping')),
        Group([
          SwCell(i.t('cxAuto'), c['auto'] != false, (v) {
            c['auto'] = v;
            s.save();
          }),
          SwCell(i.t('cxBg'), c['bg'] != false, (v) {
            c['bg'] = v;
            s.save();
            Native.I.call('setCorosBackground', [v]);
          }),
        ]),
        const SizedBox(height: 12),
        Group([
          Cell(
              title: i.t('cxLog'),
              titleColor: rc.accent,
              onTap: () async {
                final l = await Native.I.str('corosLog');
                setState(() {
                  log = !log;
                  logTxt = 'Ruck 365 · ${DateTime.now().toIso8601String()}\n$l\n--- ${i.fe('dernière réponse', 'last response')}\n${Coros.I.raw.isEmpty ? '—' : Coros.I.raw}';
                });
              }),
          Cell(
              title: armed ? i.t('cxSure') : i.t('cxDisconnect'),
              titleColor: rc.red,
              onTap: () {
                if (!armed) {
                  setState(() => armed = true);
                  return;
                }
                Native.I.call('corosDisconnect');
              }),
        ]),
        if (log) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(14)),
            constraints: const BoxConstraints(maxHeight: 260),
            child: SingleChildScrollView(child: SelectableText(logTxt, style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: rc.label))),
          ),
          Padding(padding: const EdgeInsets.all(6), child: Text(i.t('cxLogHint'), style: TextStyle(fontSize: 13, color: rc.label3))),
          OutlinedButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: logTxt));
              toast(context, i.t('copied'));
            },
            child: Text(i.t('copy')),
          ),
        ],
      ];
    }
    return sheetBody(context, 'COROS', body);
  }
}

String corosChips(BuildContext context) {
  final i = context.i;
  final h = (context.store.coros['h'] as Map?) ?? {};
  return [
    for (final (k, l, u) in [('rec', i.t('cxRec'), '%'), ('vo2', i.t('cxVo2'), ''), ('rhr', i.t('cxRhr'), '')])
      if (h[k] != null) '$l ${h[k]}$u'
  ].join(' · ');
}

/* ---------------- formulaire simple ---------------- */

Future<void> formSheet(BuildContext context, String title, List<(String, String, bool, String)> fields,
    bool Function(Map<String, String>) onSave) {
  return openSheet(context, (c) => _Form(title, fields, onSave));
}

class _Form extends StatefulWidget {
  final String title;
  final List<(String, String, bool, String)> fields;
  final bool Function(Map<String, String>) onSave;
  const _Form(this.title, this.fields, this.onSave);
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final ctl = {for (final f in widget.fields) f.$1: TextEditingController()};
  @override
  void dispose() {
    for (final c in ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(children: [
          SheetBar(widget.title, left: i.t('cancel'), onLeft: () => Navigator.pop(context), right: i.t('save'), onRight: () {
            if (widget.onSave({for (final e in ctl.entries) e.key: e.value.text})) Navigator.pop(context);
          }),
          const SizedBox(height: 8),
          Group([
            for (final (k, l, isNum, ph) in widget.fields)
              InCell(l, Field(ctl[k]!, hint: ph, kb: isNum ? TextInputType.number : TextInputType.text)),
          ]),
        ]),
      ),
    );
  }
}

/* ---------------- rapport de plantage ---------------- */

Future<void> crashSheet(BuildContext context, String txt) => openSheet(context, (c) {
      final i = c.i;
      final fr = i.lang == 'fr';
      return sheetBody(c, fr ? 'Rapport de plantage' : 'Crash report', [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 12),
          child: Text(
              fr
                  ? "L'app s'est fermée ou a rencontré une erreur. Envoie ce rapport pour que je corrige : il ne contient aucune donnée perso."
                  : 'The app closed or hit an error. Send this report so it can be fixed: it holds no personal data.',
              style: TextStyle(color: c.rc.label2, height: 1.45)),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          constraints: const BoxConstraints(maxHeight: 300),
          decoration: BoxDecoration(color: c.rc.card, borderRadius: BorderRadius.circular(14)),
          child: SingleChildScrollView(child: SelectableText(txt, style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: c.rc.label))),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Btn(i.t('share'), () => native.invokeMethod('share', txt))),
          const SizedBox(width: 10),
          Expanded(
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: txt));
                    toast(c, i.t('copied'));
                  },
                  child: Text(i.t('copy')))),
        ]),
      ]);
    });

/* ---------------- présentation (premier lancement) ---------------- */

Future<void> onboarding(BuildContext context, {bool only = false}) =>
    openSheet(context, (c) => _Onboarding(only));

class _Onboarding extends StatefulWidget {
  final bool only;
  const _Onboarding(this.only);
  @override
  State<_Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<_Onboarding> {
  late int step;
  late final name = TextEditingController(text: '${App.read(context).me['name'] ?? ''}');
  late final age = TextEditingController(text: '${App.read(context).me['age'] ?? 25}');
  late final bw = TextEditingController(text: '${App.read(context).me['bw'] ?? 75}');
  bool prog = true;

  bool get cx => Coros.I.has;
  List<String> get flow {
    final s = App.read(context);
    return ['mode', 'me', if (s.mil) 'goal', if (cx) 'coros', 'tuto', 'notif'];
  }

  int get steps => flow.length;
  String get cur => flow[step.clamp(0, flow.length - 1)];

  @override
  void initState() {
    super.initState();
    step = widget.only ? flow.indexOf('tuto') : 0;
    prog = App.read(context).prog?['on'] != false;
  }

  @override
  void dispose() {
    name.dispose();
    age.dispose();
    bw.dispose();
    super.dispose();
  }

  void _fin() {
    final s = App.read(context);
    s.st['onboarded'] = true;
    s.save();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    var next = fr ? 'Continuer' : 'Continue';
    List<Widget> body;
    Widget modeCard(String id, IconData ic, String t, String sub) {
      final on = (s.mil ? 'mil' : 'civ') == id;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: on ? rc.accent.withValues(alpha: .12) : rc.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18), side: BorderSide(color: on ? rc.accent : Colors.transparent, width: 2)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              s.st['mode'] = id;
              s.save();
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(ic, size: 36, color: on ? rc.accent : rc.label2),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label)),
                    const SizedBox(height: 3),
                    Text(sub, style: TextStyle(fontSize: 14, color: rc.label2)),
                  ]),
                ),
                Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: on ? rc.accent : rc.label3),
              ]),
            ),
          ),
        ),
      );
    }

    if (cur == 'mode') {
      body = [
        EmptyIl('walker', fr ? 'Bienvenue dans Ruck 365' : 'Welcome to Ruck 365',
            fr ? 'Quelle version de l\'app veux-tu ? Tu pourras changer à tout moment dans Réglages.' : 'Which version of the app do you want? You can switch anytime in Settings.'),
        modeCard('mil', Icons.military_tech_rounded, fr ? 'Militaire' : 'Military',
            fr
                ? "Tu vises une sélection ou tu es déjà engagé : barèmes des tests d'entrée Terre, Marine, Air, onglet Prêt ?, programme 12 semaines, rapport PDF."
                : 'You aim for a selection or already serve: Army, Navy and Air Force entry-test standards, Ready? tab, 12-week program, PDF report.'),
        modeCard('civ', Icons.hiking_rounded, fr ? 'Civil' : 'Civilian',
            fr
                ? 'Pour le sport, la rando et le ruck : séances, score, routine, traces et navigation, sans la partie militaire.'
                : 'For fitness, hiking and rucking: sessions, score, routine, tracks and navigation, without the military part.'),
      ];
    } else if (cur == 'me') {
      body = [
        EmptyIl('walker', fr ? 'Ton profil' : 'Your profile',
            fr ? 'Il sert à calculer ton score et tes niveaux.' : 'Used to compute your score and levels.'),
        Group([
          InCell(i.t('nickname'), Field(name, hint: '—', maxLength: 24)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(children: [
              Expanded(child: Text(i.t('sex'), style: TextStyle(fontSize: 17, color: rc.label))),
              SizedBox(
                  width: 190,
                  child: Seg<String>([('H', i.t('male')), ('F', i.t('female'))], '${s.me['sex']}', (v) {
                    s.me['sex'] = v;
                    s.save();
                  })),
            ]),
          ),
          InCell(i.t('age'), Field(age, kb: TextInputType.number)),
          InCell(i.t('weight'), Field(bw, kb: const TextInputType.numberWithOptions(decimal: true))),
        ]),
      ];
    } else if (cur == 'goal') {
      body = [
        EmptyIl('shield', fr ? 'Ton objectif' : 'Your goal',
            fr ? "L'onglet Prêt ? compare tes tests aux barèmes de cette sélection." : "The Ready? tab compares your tests with this selection's standards."),
        for (final a in Catalog.I.armies) ...[
          Header(i.tr(a[1])),
          Wrap(children: [
            for (final p in Catalog.I.profiles.where((x) => x.army == a[0]))
              ChipBtn(i.tr(p.name), s.me['goal'] == p.id, () {
                s.me['goal'] = p.id;
                s.save();
              }),
          ]),
        ],
        const SizedBox(height: 10),
        Group([SwCell(fr ? 'Suivre le programme 12 semaines' : 'Follow the 12-week program', prog, (v) => setState(() => prog = v))]),
      ];
    } else if (cur == 'coros') {
      final on = s.coros['on'] == true;
      next = fr ? (on ? 'Continuer' : 'Plus tard') : (on ? 'Continue' : 'Later');
      body = [
        EmptyIl('watch', 'COROS', i.t('cxIntro')),
        Btn(on ? i.t('cxStatusOn') : i.t('cxConnect'), on
            ? null
            : () {
                Native.I.call('corosConnect', ['${s.coros['region'] ?? ''}']);
                toast(context, i.t('cxOpening'));
              }),
        Padding(padding: const EdgeInsets.all(8), child: Text(i.t('cxPrivacy'), style: TextStyle(fontSize: 13, color: rc.label3))),
      ];
    } else if (cur == 'tuto') {
      final it = [
        ('+', fr ? 'Ajouter une séance (ou laisse ta COROS le faire)' : 'Log a session (or let your COROS do it)'),
        ('⏱', fr ? 'Minuteur : intervalles, gainage, bande Luc Léger' : 'Timer: intervals, planks, beep test'),
        ('✓', fr ? "Routine pompes : matin et soir, sur l'accueil" : 'Push-up routine: morning and evening, on Today'),
        if (s.mil) ('🛡', fr ? 'Prêt ? : tes barèmes, le programme 12 semaines, le rapport PDF' : 'Ready?: your standards, the 12-week program, the PDF report'),
        ('🥾', fr ? 'Rando : tes traces GPX ou COROS, carte, météo et navigation GPS' : 'Hiking: GPX or COROS tracks, map, weather and GPS navigation'),
        (r'$', fr ? 'Ruck Me : tes points en dollars fictifs, défis de la semaine' : 'Ruck Me: your points as fake dollars, weekly challenges'),
        ('⚙', fr ? 'Réglages : COROS, notifications, sauvegarde' : 'Settings: COROS, notifications, backup'),
      ];
      body = [
        Text(fr ? "L'app en 30 secondes" : 'The app in 30 seconds', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label)),
        const SizedBox(height: 4),
        Text(fr ? 'Tout le reste se découvre en touchant.' : 'Everything else, just tap around.', style: TextStyle(color: rc.label2)),
        const SizedBox(height: 12),
        Group([
          for (final (ic, l) in it)
            Cell(lead: CircleAvatar(radius: 15, backgroundColor: rc.fill, child: Text(ic, style: TextStyle(color: rc.accent, fontWeight: FontWeight.w700))), title: l),
        ]),
      ];
      if (widget.only) next = fr ? 'Compris' : 'Got it';
    } else {
      next = fr ? "C'est parti" : "Let's go";
      body = [
        EmptyIl('calendar', i.t('nTitle'),
            fr
                ? "Rappel du jour, routine pompes matin et soir, séance du programme et objectif de la semaine. Chaque rappel saute si c'est déjà fait ; tout se règle dans Réglages › Notifications."
                : 'Daily reminder, morning and evening push-ups, program session and weekly goal. Each one is skipped when done; adjust everything in Settings › Notifications.'),
        if (Native.I.available)
          Btn(i.t('nAllow'), () {
            s.st['notifAsked'] = true;
            s.save();
            Native.I.call('notifRequest');
          }),
      ];
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar(
            '${step + 1} / $steps',
            left: step > 0 && !widget.only ? '‹' : null,
            onLeft: () => setState(() => step--),
            right: fr ? 'Passer' : 'Skip',
            onRight: _fin,
          ),
          ...body,
          const SizedBox(height: 18),
          Btn(next, () {
            if (cur == 'me') {
              s.me['name'] = name.text.trim();
              s.me['age'] = (int.tryParse(age.text) ?? 25).clamp(16, 60);
              final n = double.tryParse(bw.text.trim().replaceAll(',', '.'));
              if (n != null && n >= 35 && n <= 200) s.me['bw'] = n == n.roundToDouble() ? n.round() : (n * 10).round() / 10;
              s.save();
            }
            if (cur == 'goal') {
              final pg = Prog(s);
              if (prog && !pg.on) pg.start(1);
              if (!prog && s.prog != null) {
                s.prog!['on'] = false;
                s.save();
              }
            }
            if (widget.only || step >= steps - 1) {
              _fin();
            } else {
              setState(() => step++);
            }
          }),
        ]),
      ),
    );
  }
}


Widget _diagCell(BuildContext context, String t, bool ok, String sub, String fixL, VoidCallback fix) {
  final rc = context.rc;
  return Cell(
    lead: Icon(ok ? Icons.check_circle_rounded : Icons.error_rounded, color: ok ? rc.greenF : const Color(0xFFFF9500)),
    title: t,
    sub: sub,
    trail: ok ? null : TextButton(onPressed: fix, child: Text(fixL)),
  );
}

String _when(DateTime d, bool fr) {
  const df = ['', 'lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  const de = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return fr ? '${df[d.weekday]} ${d.day}/${d.month} à $hm' : '${de[d.weekday]} ${d.month}/${d.day} at $hm';
}
