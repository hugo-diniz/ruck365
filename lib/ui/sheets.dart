import 'package:flutter/material.dart';

import '../core/catalog.dart';
import '../core/fmt.dart';
import '../core/i18n.dart';
import 'kit.dart';
import 'hike.dart';

num _clean(double v) => v == v.roundToDouble() ? v.toInt() : v;

Future<void> sessionSheet(BuildContext context, Map<String, dynamic>? s, {Map<String, dynamic>? preset}) =>
    openSheet(context, (c) => _SessionSheet(s, preset));

class _SessionSheet extends StatefulWidget {
  final Map<String, dynamic>? s;
  final Map<String, dynamic>? preset;
  const _SessionSheet(this.s, this.preset);
  @override
  State<_SessionSheet> createState() => _SessionSheetState();
}

class _SessionSheetState extends State<_SessionSheet> {
  late Map<String, dynamic> d;
  late bool isNew;
  late TextEditingController title, notes;
  final ctl = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    isNew = widget.s == null;
    final src = widget.s ?? widget.preset ?? {};
    d = {
      'id': widget.s?['id'] ?? uid(),
      'date': widget.s?['date'] ?? isoDate(DateTime.now()),
      'title': src['title'] ?? '',
      'efforts': [for (final e in (src['efforts'] as List?) ?? []) Map<String, dynamic>.from(e as Map)],
      'rpe': widget.s?['rpe'],
      'notes': widget.s?['notes'] ?? '',
    };
    if (widget.s != null) {
      // garder les champs inconnus (COROS, Avent, programme…)
      widget.s!.forEach((k, v) => d.putIfAbsent(k, () => v));
    }
    title = TextEditingController(text: d['title'] as String);
    notes = TextEditingController(text: d['notes'] as String);
  }

  @override
  void dispose() {
    title.dispose();
    notes.dispose();
    for (final c in ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get eff => [for (final e in d['efforts'] as List) e as Map<String, dynamic>];

  TextEditingController _c(int k, String f) {
    final key = '${eff[k]['_id'] ??= uid()}$f';
    return ctl.putIfAbsent(key, () {
      final v = eff[k][f];
      return TextEditingController(text: v == null ? '' : fmtDec2(numOf(v), 'en').replaceAll(',', ''));
    });
  }

  double get pts => eff.fold<double>(0, (a, e) => a + (Catalog.I.fx.containsKey(e['t']) ? fxPts(e) : 0));

  void _save() {
    final i = context.i;
    final store = App.read(context);
    if (eff.isEmpty) {
      toast(context, i.t('needEffort'));
      return;
    }
    d['title'] = title.text.trim();
    d['notes'] = notes.text.trim();
    for (final e in eff) {
      e.remove('_id');
    }
    store.upsert('sessions', d);
    haptic(context);
    final p = pts;
    final m = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    toastM(m, i.t('saved', {'p': i.n(p)}));
  }

  void _delete() {
    final i = context.i;
    final store = App.read(context);
    final old = store.remove('sessions', d['id'] as String);
    final ad = (store.st['advent'] as Map?)?['done'] as Map?;
    if (d['advent'] != null && ad != null) ad.remove(d['advent']);
    final cx = store.st['coros'] as Map?;
    if (d['ext'] != null && cx != null) {
      final skip = (cx['skip'] as List?) ?? (cx['skip'] = []);
      if (!skip.contains(d['ext'])) skip.add(d['ext']);
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(i.t('deleted')),
      action: old == null
          ? null
          : SnackBarAction(
              label: i.t('undo'),
              onPressed: () {
                store.upsert('sessions', old);
                if (old['advent'] != null && ad != null) ad[old['advent']] = old['id'];
                if (old['ext'] != null && cx != null) (cx['skip'] as List?)?.remove(old['ext']);
              }),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final bw = numOf(App.read(context).me['bw']);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .92,
        maxChildSize: .97,
        builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          SheetBar(isNew ? i.t('newSession') : i.t('editSession'),
              left: i.t('cancel'), onLeft: () => Navigator.pop(context), right: i.t('save'), onRight: _save),
          const SizedBox(height: 8),
          Group([
            Cell(
              title: i.t('date'),
              trail: Text('${i.dShort(d['date'] as String)} ${(d['date'] as String).substring(0, 4)}',
                  style: TextStyle(fontSize: 17, color: rc.accent)),
              onTap: () async {
                final cur = parseDate(d['date'] as String);
                final p = await showDatePicker(
                    context: context, initialDate: cur, firstDate: DateTime(2015), lastDate: DateTime(2100));
                if (p != null) setState(() => d['date'] = isoDate(p));
              },
            ),
            InCell(i.t('title'), Field(title, hint: i.t('titlePh'))),
          ]),
          Header(i.t('efforts')),
          for (var k = 0; k < eff.length; k++) ...[
            Group([
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                child: Row(children: [
                  Expanded(
                    child: Text.rich(TextSpan(children: [
                      TextSpan(
                          text: '${i.tr(Catalog.I.fx[eff[k]['t']]?.name ?? eff[k]['t'])} · ',
                          style: TextStyle(fontWeight: FontWeight.w700, color: rc.label, fontSize: 16)),
                      TextSpan(
                          text: '${i.n(fxPts(eff[k]))} ${i.t('pts')}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: rc.accent, fontSize: 16)),
                      if (eff[k]['t'] == 'ruck' && numOf(eff[k]['kg']) > 0 && bw > 0)
                        TextSpan(
                            text: ' · ${i.t('ofBw', {'p': jsRound(numOf(eff[k]['kg']) / bw * 100)})}',
                            style: TextStyle(color: rc.label2, fontSize: 14)),
                    ])),
                  ),
                  TextButton(
                    onPressed: () => setState(() => (d['efforts'] as List).removeAt(k)),
                    style: TextButton.styleFrom(foregroundColor: rc.red),
                    child: Text(i.t('remove')),
                  ),
                ]),
              ),
              for (final f in Catalog.I.fx[eff[k]['t']]?.fields ?? const <List<String>>[])
                InCell(
                  f[1],
                  Field(_c(k, f[0]),
                      hint: '0',
                      kb: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (v) => setState(() {
                            final x = parseNum(v);
                            if (x == null) {
                              eff[k].remove(f[0]);
                            } else {
                              eff[k][f[0]] = _clean(x);
                            }
                          })),
                ),
            ]),
            const SizedBox(height: 10),
          ],
          Wrap(children: [
            for (final fx in Catalog.I.fx.values)
              ChipBtn('+ ${i.tr(fx.name)}', false, () {
                setState(() {
                  final e = <String, dynamic>{'t': fx.id, '_id': uid()};
                  if (fx.id == 'ruck') e['kg'] = (App.read(context).st['advent'] as Map?)?['kg'] ?? 10;
                  (d['efforts'] as List).add(e);
                });
              }),
          ]),
          Header('${i.t('feel')} · ${i.t('feelHint')}'),
          Row(children: [
            for (var n = 1; n <= 10; n++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Material(
                    color: d['rpe'] == n ? rc.accent : rc.card,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => d['rpe'] = d['rpe'] == n ? null : n),
                      child: SizedBox(
                        height: 40,
                        child: Center(
                            child: Text('$n',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, color: d['rpe'] == n ? rc.onAccent : rc.label))),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          Header(i.t('notes')),
          Group([
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Field(notes, hint: i.t('notesPh'), align: TextAlign.left),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text.rich(TextSpan(style: TextStyle(color: rc.label2, fontSize: 15), children: [
              TextSpan(text: '${i.t('total')} : '),
              TextSpan(text: i.n(pts), style: TextStyle(fontWeight: FontWeight.w700, color: rc.accent)),
              TextSpan(text: ' ${i.t('pts')}'),
            ])),
          ),
          if (!isNew &&
              '${d['ext'] ?? ''}'.startsWith('coros:') &&
              eff.isNotEmpty &&
              const ['rando', 'marche', 'ruck', 'trail', 'course', 'velo'].contains(eff.first['t'])) ...[
            const SizedBox(height: 16),
            Group([
              Cell(
                lead: Icon(Icons.map_outlined, color: rc.accent),
                title: i.fe('Voir la trace GPS', 'See the GPS track'),
                titleColor: rc.accent,
                chevron: true,
                onTap: () async {
                  final m = ScaffoldMessenger.of(context);
                  final nav = Navigator.of(context);
                  final outer = nav.context;
                  final tr = await coursesTrack(App.read(context), d, i, onMsg: (t) => toastM(m, t));
                  if (tr != null) {
                    nav.pop();
                    if (outer.mounted) openTrack(outer, tr['id'] as String);
                  }
                },
              ),
            ]),
          ],
          if (!isNew) ...[
            const SizedBox(height: 16),
            Group([
              Cell(
                title: i.t('duplicate'),
                titleColor: rc.accent,
                onTap: () {
                  final copy = <String, dynamic>{
                    'title': title.text.trim(),
                    'efforts': [for (final e in eff) Map<String, dynamic>.from(e)..remove('_id')],
                  };
                  final nav = Navigator.of(context);
                  final outer = nav.context;
                  nav.pop();
                  sessionSheet(outer, null, preset: copy);
                },
              ),
              Cell(title: i.t('deleteS'), titleColor: rc.red, onTap: _delete),
            ]),
          ],
        ]),
      ),
    );
  }
}

Future<void> testSheet(BuildContext context, Map<String, dynamic>? r, {String? k0}) =>
    openSheet(context, (c) => _TestSheet(r, k0));

class _TestSheet extends StatefulWidget {
  final Map<String, dynamic>? r;
  final String? k0;
  const _TestSheet(this.r, this.k0);
  @override
  State<_TestSheet> createState() => _TestSheetState();
}

String unitName(String k, I18n i) => switch (Catalog.I.tests[k]!.unit) {
      'reps' => i.t('unitReps'),
      'palier' => i.t('unitPalier'),
      's' => i.t('unitS'),
      'time' => i.t('unitTime'),
      _ => 'm',
    };

String fmtV(String k, num? v, String lang) {
  if (v == null || v.isNaN) return '–';
  final d = Catalog.I.tests[k];
  if (d == null) return fmtDec(v, lang);
  if (d.time) return fmtTime(v);
  if (d.dec == 2) return fmtDec2(v, lang);
  if (d.dec == 1) return fmtDec(v, lang);
  return fmtN(v, lang);
}

class _TestSheetState extends State<_TestSheet> {
  late Map<String, dynamic> d;
  late TextEditingController val;
  late bool isNew;

  @override
  void initState() {
    super.initState();
    isNew = widget.r == null;
    d = widget.r != null
        ? Map<String, dynamic>.from(widget.r!)
        : {'id': uid(), 'date': isoDate(DateTime.now()), 'k': widget.k0 ?? 'lucleger', 'v': null};
    val = TextEditingController(text: d['v'] == null ? '' : fmtV(d['k'] as String, numOf(d['v']), 'fr'));
  }

  @override
  void dispose() {
    val.dispose();
    super.dispose();
  }

  String unitOf(String k, I18n i) => unitName(k, i);

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final x = Catalog.I.tests[d['k']]!;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetBar(i.t('test'), left: i.t('cancel'), onLeft: () => Navigator.pop(context), right: i.t('save'), onRight: () {
            final raw = val.text;
            final v = x.time ? parseTime(raw) : (parseNum(raw) ?? double.nan);
            if (!v.isFinite || v <= 0) {
              toast(context, x.time ? i.t('badTime') : i.t('badVal'));
              return;
            }
            d['v'] = _clean(v);
            App.read(context).upsert('tests', d);
            haptic(context);
            final m = ScaffoldMessenger.of(context);
            Navigator.pop(context);
            toastM(m, i.t('testSaved'));
          }),
          const SizedBox(height: 8),
          Group([
            InCell(
              i.t('event'),
              DropdownButton<String>(
                value: d['k'] as String,
                isExpanded: true,
                underline: const SizedBox(),
                alignment: AlignmentDirectional.centerEnd,
                items: [
                  for (final t in Catalog.I.tests.values)
                    DropdownMenuItem(value: t.id, child: Text(i.tr(t.name), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() {
                  d['k'] = v;
                  d['v'] = null;
                  val.clear();
                }),
              ),
            ),
            Cell(
              title: i.t('date'),
              trail: Text('${i.dShort(d['date'] as String)} ${(d['date'] as String).substring(0, 4)}',
                  style: TextStyle(fontSize: 17, color: rc.accent)),
              onTap: () async {
                final p = await showDatePicker(
                    context: context,
                    initialDate: parseDate(d['date'] as String),
                    firstDate: DateTime(2015),
                    lastDate: DateTime(2100));
                if (p != null) setState(() => d['date'] = isoDate(p));
              },
            ),
            InCell(
                '${i.t('result')} (${unitOf(x.id, i)})',
                Field(val,
                    hint: x.hint ?? '0',
                    kb: x.time ? TextInputType.datetime : const TextInputType.numberWithOptions(decimal: true))),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(
                x.time ? i.t('timeHelp') : (x.unit == 'palier' ? i.t('palierHelp') : i.t('repsHelp')),
                style: TextStyle(fontSize: 14, color: rc.label2)),
          ),
          if (!isNew) ...[
            const SizedBox(height: 16),
            Group([
              Cell(
                  title: i.t('deleteT'),
                  titleColor: rc.red,
                  onTap: () {
                    final store = App.read(context);
                    final old = store.remove('tests', d['id'] as String);
                    final m = ScaffoldMessenger.of(context);
                    Navigator.pop(context);
                    m.hideCurrentSnackBar();
                    m.showSnackBar(SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text(i.t('deleteT')),
                        action: old == null
                            ? null
                            : SnackBarAction(label: i.t('undo'), onPressed: () => store.upsert('tests', old))));
                  }),
            ]),
          ],
        ]),
      ),
    );
  }
}
