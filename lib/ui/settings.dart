import 'dart:async';
import '../core/gps.dart' show fullExport, fullImport;
import 'package:flutter/material.dart';
import '../core/offline.dart';
import 'hike_map.dart' show clearTileCache;
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../core/store.dart';
import '../core/native.dart';
import '../core/coros.dart';
import '../core/fmt.dart';
import '../core/hooks.dart';
import 'more_sheets.dart';
import 'pages.dart';
import 'kit.dart';

const appVersion = '3.9.1';

Future<void> settingsSheet(BuildContext context) => openSheet(context, (c) => const _Settings());

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late final TextEditingController name, age, bw, wg, imp, hrm;
  bool showImport = false, armed = false;
  String icon = 'classic';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Native.I.str('getIcon').then((v) {
      if (mounted && v.isNotEmpty) setState(() => icon = v);
    });
  }

  @override
  void initState() {
    super.initState();
    final s = App.read(context);
    name = TextEditingController(text: '${s.me['name'] ?? ''}');
    age = TextEditingController(text: '${s.me['age'] ?? 25}');
    bw = TextEditingController(text: '${s.me['bw'] ?? 75}');
    hrm = TextEditingController(text: s.me['hrmax'] == null ? '' : '${s.me['hrmax']}');
    wg = TextEditingController(text: '${s.st['dayGoal'] ?? 5}');
    imp = TextEditingController();
  }

  @override
  void dispose() {
    for (final c in [name, age, bw, wg, imp, hrm]) {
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
          Header(i.fe("Version de l'app", 'App mode')),
          Seg<String>([('mil', i.fe('Militaire', 'Military')), ('civ', i.fe('Civil', 'Civilian'))], s.mil ? 'mil' : 'civ', (v) {
            s.st['mode'] = v;
            s.save();
          }),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
                s.mil
                    ? i.fe("Barèmes des tests d'entrée (Terre, Marine, Air), onglet Prêt ?, programme 12 semaines et rapport PDF.",
                        'Entry-test standards (Army, Navy, Air Force), Ready? tab, 12-week program and PDF report.')
                    : i.fe('Entraînement, rando, ruck et routine, sans la préparation aux sélections militaires. Tes données restent si tu changes.',
                        'Training, hiking, rucking and routine, without military selection prep. Your data stays if you switch.'),
                style: TextStyle(fontSize: 13, color: rc.label2)),
          ),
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
                  final n = int.tryParse(v.trim());
                  if (n == null || n < 16 || n > 70) return;
                  s.me['age'] = n;
                  s.save();
                })),
            InCell(
                i.t('weight'),
                Field(bw, kb: const TextInputType.numberWithOptions(decimal: true), onChanged: (v) {
                  // décimales acceptées (82,5) ; on n'enregistre qu'une valeur plausible, pas pendant la saisie
                  final n = double.tryParse(v.trim().replaceAll(',', '.'));
                  if (n == null || n < 35 || n > 200) return;
                  s.me['bw'] = n == n.roundToDouble() ? n.round() : (n * 10).round() / 10;
                  s.save();
                })),
            InCell(
                i.fe('FC max', 'Max HR'),
                Field(hrm, kb: TextInputType.number, hint: i.fe('auto', 'auto'), onChanged: (v) {
                  final n = int.tryParse(v.trim());
                  if (n == null || n < 120 || n > 230) {
                    s.me.remove('hrmax');
                  } else {
                    s.me['hrmax'] = n;
                  }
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
                i.fe("Jours d'entraînement visés par semaine", 'Training days per week'),
                Field(wg, kb: TextInputType.number, onChanged: (v) {
                  s.st['dayGoal'] = _clampInt(v, 1, 7, 5);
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
            if (Native.I.available)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(children: [
                  Expanded(child: Text(i.t('icon'), style: TextStyle(fontSize: 17, color: rc.label))),
                  SizedBox(
                    width: 190,
                    child: Seg<String>([('classic', i.t('classic')), ('nothing', 'Nothing')], icon, (v) {
                      setState(() => icon = v);
                      s.st['icon'] = v;
                      s.save();
                      Native.I.call('setIcon', [v]);
                      toast(context, i.t('iconChanged'));
                    }),
                  ),
                ]),
              ),
            SwCell(i.fe("Décor de saison sur l'accueil", 'Seasonal touch on Today'), s.st['season'] != false, (v) {
              s.st['season'] = v;
              s.save();
            }),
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
          Header(i.fe('Modules', 'Features')),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(i.fe("Désactive ce dont tu ne te sers pas : ça disparaît de l'app, tes données restent.",
                    "Turn off what you don't use: it disappears from the app, your data stays."),
                style: TextStyle(fontSize: 13, color: rc.label2)),
          ),
          for (final (g, mods) in moduleGroups(i.lang == 'fr')) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
              child: Text(g, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: rc.label3)),
            ),
            Group([
              for (final m in mods) ModuleCell(m),
            ]),
          ],
          Header(i.t('rtSet')),
          Group([
            Cell(
              title: i.t('rtTitle', {'n': s.routine['n']}),
              sub: s.routine['on'] == true ? '${s.routine['am']} · ${s.routine['pm']}' : i.t('rtOff'),
              chevron: true,
              onTap: () => routineSheet(context),
            ),
          ]),
          Header(i.t('cxWatch')),
          Group([
            Cell(
              title: 'COROS',
              sub: s.coros['on'] == true ? '${i.t('cxStatusOn')} · ${Coros.I.lastTxt()}' : i.t('cxSub'),
              chevron: true,
              onTap: () => corosSheet(context),
            ),
          ]),
          Header(i.t('nTitle')),
          Group([Cell(title: i.t('nTitle'), sub: Native.I.available ? i.t('nSub') : i.t('nApp'), chevron: true, onTap: () => notifSheet(context))]),
          Header(i.fe('Cartes hors ligne', 'Offline maps')),
          const _MapsCell(),
          Header(i.t('backup')),
          Group([
            if (Native.I.available) ...[
              SwCell(i.t('bkAuto'), s.m('backup')['auto'] != false, (v) {
                s.m('backup')['auto'] = v;
                s.save();
              }),
              Cell(
                title: i.t('bkNow'),
                titleColor: rc.accent,
                sub: ((s.m('backup')['at'] as num?) ?? 0) > 0
                    ? i.t('bkLast', {
                        'd': i.dShort(isoDate(DateTime.fromMillisecondsSinceEpoch((s.m('backup')['at'] as num).toInt()))),
                        'p': '${s.m('backup')['path'] ?? ''}'
                      })
                    : i.t('bkNever'),
                onTap: () async {
                  final m = ScaffoldMessenger.of(context);
                  final p = await Hooks.I.backup(force: true);
                  toastM(m, p.isNotEmpty ? i.t('bkDone', {'p': p}) : i.t('bkFail'));
                },
              ),
            ],
            Cell(
              title: i.t('export'),
              titleColor: rc.accent,
              onTap: () async {
                final m = ScaffoldMessenger.of(context);
                final txt = await fullExport(s);
                // gros fichier (tracés GPS) : on l'enregistre dans Téléchargements plutôt que de le partager en texte
                if (txt.length > 200000 && Native.I.available) {
                  final p = await Native.I.str('backupFile', ['ruck365-${isoDate(DateTime.now())}.json', txt]);
                  toastM(m, p.isNotEmpty ? i.t('bkDone', {'p': p}) : i.t('bkFail'));
                  return;
                }
                try {
                  await native.invokeMethod('share', txt);
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: txt));
                }
              },
            ),
            Cell(
              title: i.fe('Restaurer un fichier de sauvegarde', 'Restore a backup file'),
              titleColor: rc.accent,
              onTap: () async {
                if (!Native.I.available) {
                  toast(context, i.t('cxAppOnly'));
                  return;
                }
                final m = ScaffoldMessenger.of(context);
                final nav = Navigator.of(context);
                final done = Completer<String>();
                final sub = Native.I.events.listen((e) {
                  if (e.$1 == 'pickedFile' && !done.isCompleted) done.complete('${e.$2 ?? ''}');
                });
                Native.I.call('pickFile');
                final txt = await done.future.timeout(const Duration(minutes: 5), onTimeout: () => '');
                await sub.cancel();
                if (txt.isEmpty) return;
                if (!context.mounted) return;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text(i.fe('Remplacer toutes tes données ?', 'Replace all your data?')),
                    content: Text(i.fe('Les séances, tests, traces, segments et tracés GPS actuels seront remplacés par ceux du fichier.',
                        'Current sessions, tests, tracks, segments and GPS routes will be replaced by the file.')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(i.t('cancel'))),
                      TextButton(onPressed: () => Navigator.pop(d, true), child: Text(i.t('replaceAll'))),
                    ],
                  ),
                );
                if (ok != true) return;
                final r = await fullImport(s, txt);
                if (r) nav.pop();
                toastM(m, r ? i.t('imported') : i.t('badBackup'));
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
              final m = ScaffoldMessenger.of(context);
              final nav = Navigator.of(context);
              fullImport(s, imp.text).then((ok) {
                if (ok) nav.pop();
                toastM(m, ok ? i.t('imported') : i.t('badBackup'));
              });
            }),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(i.fe('Tes données restent sur ce téléphone.', 'Your data stays on this phone.'),
                style: TextStyle(fontSize: 13, color: rc.label3)),
          ),
          Header(i.fe('Aide', 'Help')),
          Group([
            Cell(title: i.fe('Aide et à propos', 'Help and about'), chevron: true, onTap: () => openPage(context, const HelpView())),
            Cell(title: i.fe("Revoir la présentation de l'app", 'See the app tour again'), titleColor: rc.accent, onTap: () => onboarding(context, only: true)),
          ]),
          Header(i.fe('À propos', 'About')),
          CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ruck 365 · v$appVersion', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: rc.label)),
              const SizedBox(height: 6),
              Text(
                  i.fe(
                      "Pour les militaires et futurs militaires : savoir à quel niveau tu es face aux tests de ton poste, et ce qu'il te manque. Version 3, réécrite en Flutter.",
                      "For soldiers and future soldiers: know where you stand against your post's tests, and what you're missing. Version 3, rewritten in Flutter."),
                  style: TextStyle(fontSize: 14, color: rc.label2, height: 1.45)),
            ]),
          ),
        ]),
      ),
    );
  }
}


/// Place prise par les cartes (hors ligne + cache réseau) et bouton pour la libérer.
class _MapsCell extends StatefulWidget {
  const _MapsCell();
  @override
  State<_MapsCell> createState() => _MapsCellState();
}

class _MapsCellState extends State<_MapsCell> {
  Future<int>? sz;

  @override
  void initState() {
    super.initState();
    sz = Offline.I.size();
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    return FutureBuilder<int>(
      future: sz,
      builder: (c, snap) {
        final n = snap.data;
        final nt = ((context.store.st['tracks'] as List?) ?? const []).where((t) => (t as Map)['offline'] != null).length;
        return Group([
          Cell(
            title: fr ? 'Place utilisée' : 'Space used',
            sub: fr
                ? 'Cartes téléchargées pour $nt trace${nt > 1 ? 's' : ''}. Elles se téléchargent seules quand tu importes une trace en France ou lances la navigation.'
                : 'Maps downloaded for $nt track${nt > 1 ? 's' : ''}. They download by themselves when you import a track in France or start navigation.',
            trail: Text(n == null ? '…' : fmtMo(n), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
          ),
          Cell(
            title: fr ? 'Vider le cache des cartes' : 'Clear map cache',
            titleColor: const Color(0xFFFF3B30),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text(fr ? 'Vider le cache des cartes ?' : 'Clear map cache?'),
                  content: Text(fr
                      ? 'Les cartes hors ligne et les cartes déjà vues sont supprimées. Tes traces restent ; il faudra du réseau pour revoir la carte ou la retélécharger.'
                      : 'Offline maps and cached maps are deleted. Your tracks stay; you will need a network to see or re-download the map.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: Text(i.t('cancel'))),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: Text(fr ? 'Vider' : 'Clear', style: const TextStyle(color: Color(0xFFFF3B30)))),
                  ],
                ),
              );
              if (ok != true) return;
              await Offline.I.clear();
              await clearTileCache();
              if (!mounted) return;
              setState(() => sz = Offline.I.size());
              toast(context, fr ? 'Cache des cartes vidé' : 'Map cache cleared');
            },
          ),
        ]);
      },
    );
  }
}


/// Un module : clé, nom, description.
typedef Mod = (String, String, String);

List<(String, List<Mod>)> moduleGroups(bool fr) => [
      (
        fr ? 'ENTRAÎNEMENT' : 'TRAINING',
        [
          ('gps', fr ? 'Sorties GPS' : 'GPS outings', fr ? 'Bouton Démarrer, tracés et carte des séances' : 'Start button, session routes and maps'),
          ('voice', fr ? 'Coach vocal' : 'Voice coach', fr ? 'Annonce chaque kilomètre pendant une sortie ou une navigation' : 'Announces every kilometre while recording'),
          ('best', fr ? 'Meilleurs efforts' : 'Best efforts', fr ? 'Tes records sur 1 km, 5 km, 10 km, semi, marathon' : 'Your records over 1 km, 5 km, 10 km…'),
          ('form', fr ? 'Forme et fatigue' : 'Fitness and fatigue', fr ? "Charge d'entraînement, fraîcheur et risque de surcharge (Progrès › Corps)" : 'Training load and freshness (Progress › Body)'),
          ('kcal', 'Calories', fr ? 'Selon ton poids, ton sac et la pente' : 'From your weight, pack and slope'),
          ('hr', fr ? 'Fréquence cardiaque' : 'Heart rate', fr ? 'FC et zones depuis ta montre COROS' : 'HR and zones from your COROS watch'),
        ]
      ),
      (
        fr ? 'RANDO ET CARTES' : 'HIKING AND MAPS',
        [
          ('hike', fr ? 'Onglet Rando' : 'Hiking tab', fr ? 'Traces GPX, navigation, cartes hors ligne' : 'GPX tracks, navigation, offline maps'),
          ('segs', 'Segments', fr ? 'Tes portions favorites chronométrées, records et classement' : 'Timed favourite stretches and records'),
          ('heat', fr ? 'Ma carte' : 'My map', fr ? 'Toutes tes sorties superposées (Rando › Ma carte)' : 'All your outings on one map'),
        ]
      ),
      (
        fr ? 'JEU ET POTES' : 'GAME AND FRIENDS',
        [
          ('wallet', 'Ruck Me', fr ? "Pièces gagnées à l'entraînement et défis" : 'Coins earned by training, challenges'),
          ('rank', fr ? 'Classement' : 'Ranking', fr ? 'Classement entre potes (Progrès › Classement)' : 'Friends ranking (Progress › Ranking)'),
          ('nearby', fr ? 'Échange à proximité' : 'Nearby swap', fr ? 'Échanger les points en Bluetooth ou QR code' : 'Swap points over Bluetooth or QR code'),
          ('advent', fr ? "Calendrier de l'Avent" : 'Advent calendar', fr ? 'Une porte par jour en décembre' : 'One door a day in December'),
        ]
      ),
    ];

class ModuleCell extends StatelessWidget {
  final Mod m;
  const ModuleCell(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final rc = context.rc;
    final fr = context.i.lang == 'fr';
    final (k, name, desc) = m;
    final needs = Store.featNeeds[k] ?? const <String>[];
    final missing = needs.where((n) => !s.f(n)).toList();
    final own = s.feat[k] == null ? !Store.featOff.contains(k) : s.feat[k] != false;
    String nameOf(String x) {
      for (final (_, l) in moduleGroups(fr)) {
        for (final (kk, nn, _) in l) {
          if (kk == x) return nn;
        }
      }
      return x;
    }

    return SwitchListTile(
      value: own && missing.isEmpty,
      activeTrackColor: rc.greenF,
      title: Text(name, style: TextStyle(fontSize: 17, color: missing.isEmpty ? rc.label : rc.label3)),
      subtitle: Text(
          missing.isEmpty ? desc : (fr ? 'Nécessite : ${missing.map(nameOf).join(', ')}' : 'Needs: ${missing.map(nameOf).join(', ')}'),
          style: TextStyle(fontSize: 13, color: rc.label2)),
      onChanged: missing.isNotEmpty
          ? null
          : (v) {
              s.feat[k] = v;
              s.save();
            },
    );
  }
}
