import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../core/store.dart';
import 'kit.dart';

const appVersion = '3.0.0';

Future<void> settingsSheet(BuildContext context) => openSheet(context, (c) => const _Settings());

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late final TextEditingController name, age, bw, wg, imp;
  bool showImport = false, armed = false;

  @override
  void initState() {
    super.initState();
    final s = App.read(context);
    name = TextEditingController(text: '${s.me['name'] ?? ''}');
    age = TextEditingController(text: '${s.me['age'] ?? 25}');
    bw = TextEditingController(text: '${s.me['bw'] ?? 75}');
    wg = TextEditingController(text: '${s.st['weekGoal'] ?? 3}');
    imp = TextEditingController();
  }

  @override
  void dispose() {
    for (final c in [name, age, bw, wg, imp]) {
      c.dispose();
    }
    super.dispose();
  }

  int _clampInt(String v, int lo, int hi, int def) {
    final n = int.tryParse(v.trim());
    if (n == null) return def;
    return n < lo ? lo : (n > hi ? hi : n);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .92,
        maxChildSize: .97,
        builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
          SheetBar(i.t('settings'), right: i.t('done'), onRight: () => Navigator.pop(context)),
          Header(i.t('profile')),
          Group([
            InCell(
                i.t('nickname'),
                Field(name, hint: '—', maxLength: 24, onChanged: (v) {
                  s.me['name'] = v.trim();
                  s.save();
                })),
            InCell(
                i.t('age'),
                Field(age, kb: TextInputType.number, onChanged: (v) {
                  s.me['age'] = _clampInt(v, 16, 60, 25);
                  s.save();
                })),
            InCell(
                i.t('weight'),
                Field(bw, kb: TextInputType.number, onChanged: (v) {
                  s.me['bw'] = _clampInt(v, 35, 160, 75);
                  s.save();
                })),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(children: [
                Expanded(child: Text(i.t('sex'), style: TextStyle(fontSize: 17, color: rc.label))),
                SizedBox(
                  width: 190,
                  child: Seg<String>([('H', i.t('male')), ('F', i.t('female'))], s.me['sex'] as String? ?? 'H', (v) {
                    s.me['sex'] = v;
                    s.save();
                  }),
                ),
              ]),
            ),
            InCell(
                i.t('weeklyGoal'),
                Field(wg, kb: TextInputType.number, onChanged: (v) {
                  s.st['weekGoal'] = _clampInt(v, 1, 14, 3);
                  s.save();
                })),
          ]),
          Header(i.t('language')),
          Seg<String>([('auto', i.t('auto')), ('fr', 'Français'), ('en', 'English')], s.st['lang'] as String? ?? 'auto',
              (v) {
            s.st['lang'] = v;
            s.save();
          }),
          Header(i.t('appearance')),
          Seg<String>([('auto', i.t('auto')), ('light', i.t('light')), ('dark', i.t('dark'))],
              s.st['theme'] as String? ?? 'auto', (v) {
            s.st['theme'] = v;
            s.save();
          }),
          const SizedBox(height: 12),
          Group([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.fe('Couleur', 'Colour'), style: TextStyle(fontSize: 17, color: rc.label)),
                const SizedBox(height: 10),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final a in Catalog.I.accents)
                    Tooltip(
                      message: i.tr(a.name),
                      child: GestureDetector(
                        onTap: () {
                          haptic(context);
                          s.st['accent'] = a.id;
                          s.save();
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(Theme.of(context).brightness == Brightness.dark ? a.dark : a.light),
                            border: Border.all(color: s.st['accent'] == a.id ? rc.label : Colors.transparent, width: 3),
                          ),
                        ),
                      ),
                    ),
                ]),
              ]),
            ),
            SwitchListTile(
              value: s.st['haptic'] != false,
              title: Text(i.t('haptics'), style: TextStyle(fontSize: 17, color: rc.label)),
              activeTrackColor: rc.greenF,
              onChanged: (v) {
                s.st['haptic'] = v;
                s.save();
              },
            ),
          ]),
          Header(i.t('backup')),
          Group([
            Cell(
              title: i.t('export'),
              titleColor: rc.accent,
              onTap: () async {
                final txt = s.exportJson();
                try {
                  await native.invokeMethod('share', txt);
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: txt));
                }
              },
            ),
            Cell(title: i.t('import'), titleColor: rc.accent, onTap: () => setState(() => showImport = true)),
          ]),
          if (showImport) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(14)),
              child: TextField(
                controller: imp,
                maxLines: 6,
                style: TextStyle(fontSize: 13, color: rc.label, fontFamily: 'monospace'),
                decoration: InputDecoration(
                    hintText: i.t('importPh'), border: InputBorder.none, hintStyle: TextStyle(color: rc.label3)),
              ),
            ),
            const SizedBox(height: 10),
            Btn(armed ? i.t('confirm') : i.t('replaceAll'), () {
              if (!armed) {
                setState(() => armed = true);
                return;
              }
              final ok = s.importJson(imp.text);
              final m = ScaffoldMessenger.of(context);
              if (ok) Navigator.pop(context);
              toastM(m, ok ? i.t('imported') : i.t('badBackup'));
            }),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(i.fe('Tes données restent sur ce téléphone.', 'Your data stays on this phone.'),
                style: TextStyle(fontSize: 13, color: rc.label3)),
          ),
          Header(i.fe('À propos', 'About')),
          CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ruck 365 · v$appVersion', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: rc.label)),
              const SizedBox(height: 6),
              Text(
                  i.fe(
                      "Pour les militaires et futurs militaires : savoir à quel niveau tu es face aux tests de ton poste, et ce qu'il te manque.\n\nVersion 3, réécrite en Flutter. Les modules suivants reviennent dans les prochaines versions : montre COROS, programme 12 semaines, minuteur, routine pompes, notifications, widget, défi de l'Avent, Ruck Me et classement. Leurs données sont gardées en attendant.",
                      "For soldiers and future soldiers: know where you stand against your post's tests, and what you're missing.\n\nVersion 3, rewritten in Flutter. These modules come back in the next versions: COROS watch, 12-week program, timer, push-up routine, notifications, widget, Advent challenge, Ruck Me and leaderboard. Their data is kept meanwhile."),
                  style: TextStyle(fontSize: 14, color: rc.label2, height: 1.45)),
            ]),
          ),
        ]),
      ),
    );
  }
}
