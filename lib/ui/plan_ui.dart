/// Plan jusqu'à la date des tests : questionnaire, vue du plan, séance du jour et contre-temps.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/catalog.dart';
import '../core/content.dart';
import '../core/features.dart';
import '../core/fmt.dart';
import '../core/plan.dart';
import 'art.dart';
import 'kit.dart';
import 'more_sheets.dart' show notifSheet;
import 'pages.dart' show ProgView, HelpView;
import 'sheets.dart';
import 'tools.dart';

const _dFr = ['', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
const _dEn = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _dFrL = ['', 'Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
const _dEnL = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _mFr = ['', 'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const _mEn = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String dLong(DateTime d, bool fr) =>
    fr ? '${_dFrL[d.weekday]} ${d.day} ${_mFr[d.month]}' : '${_dEnL[d.weekday]} ${_mEn[d.month]} ${d.day}';
String dMed(DateTime d, bool fr) => fr ? '${d.day} ${_mFr[d.month]} ${d.year}' : '${_mEn[d.month]} ${d.day}, ${d.year}';
String dShortW(DateTime d, bool fr) => fr ? '${_dFr[d.weekday]} ${d.day}' : '${_dEn[d.weekday]} ${d.day}';

const _phaseCols = {
  'fond': Color(0xFF2979FF),
  'dev': Color(0xFF34C759),
  'spe': Color(0xFFFF9500),
  'taper': Color(0xFFAF52DE),
  'day': Color(0xFFFF3B30),
};

void openPlan(BuildContext context) => openPage(context, const PlanView());

/* ---------------- questionnaire ---------------- */

void openPlanSetup(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Scaffold(body: PlanSetup())));

class PlanSetup extends StatefulWidget {
  const PlanSetup({super.key});
  @override
  State<PlanSetup> createState() => _PlanSetupState();
}

class _PlanSetupState extends State<PlanSetup> {
  late DateTime target, start;
  late int level, dur;
  late List<int> days;
  late Map<String, dynamic> gear;
  late List<String> inj;
  late List<String> off;
  bool fetes = true;
  late String track;
  int step = 0;

  @override
  void initState() {
    super.initState();
    final s = App.read(context);
    final old = Plan(s).p;
    target = old?['target'] != null ? parseDate('${old!['target']}') : DateTime(2027, 8, 2);
    start = old?['on'] == true && old?['start'] != null ? day0(parseDate('${old!['start']}')) : Plan.nextMonday();
    // niveau : intermédiaire si le programme 12 semaines est déjà bien avancé ou si l'entraînement est régulier
    final pg = Prog(s);
    final recent = s.sessions.where((x) => '${x['date']}'.compareTo(isoDate(DateTime.now().subtract(const Duration(days: 28)))) >= 0).length;
    level = numOf(old?['level'] ?? ((pg.level == 2 || (pg.on && pg.progress().pc >= 70) || recent >= 10) ? 2 : 1)).toInt();
    final nd = ((s.notif['prog'] as Map?)?['days'] as List?) ?? const [1, 3, 5];
    days = old?['days'] != null
        ? [for (final x in old!['days'] as List) (x as num).toInt()]
        : ([for (final x in nd) (x as num).toInt() == 0 ? 7 : (x).toInt()]..sort());
    if (days.length < 2) days = [1, 3, 5, 6];
    dur = numOf(old?['dur'] ?? 60).toInt();
    gear = {'bar': true, 'gym': false, 'pool': false, 'bag': true, 'kg': 15, ...?((old?['gear'] as Map?)?.cast<String, dynamic>())};
    inj = [for (final x in (old?['inj'] as List? ?? const [])) '$x'];
    off = [for (final x in (old?['off'] as List? ?? const [])) '$x'];
    fetes = old?['fetes'] ?? true;
    final g = Catalog.I.profile(s.me['goal'] as String? ?? '');
    track = '${old?['track'] ?? (Prog(s).specKinds(g).isNotEmpty ? g.id : '')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final top = MediaQuery.of(context).padding.top;
    final g = Catalog.I.profile(s.me['goal'] as String? ?? '');
    final weeks = daysBetween(mondayOf(start), mondayOf(target)) ~/ 7;
    final nm = Plan.nextMonday(), tom = day0(DateTime.now()).add(const Duration(days: 1));
    final steps = 5;

    Widget chip(String l, bool on, VoidCallback f) => ChipBtn(l, on, f);
    Widget title(String t, String sub) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: rc.label)),
          const SizedBox(height: 4),
          Text(sub, style: TextStyle(color: rc.label2)),
          const SizedBox(height: 16),
        ]);

    List<Widget> body;
    switch (step) {
      case 0:
        body = [
          title(fr ? 'Ton objectif' : 'Your goal', fr ? 'Le plan est construit à rebours depuis cette date.' : 'The plan is built backwards from this date.'),
          Group([
            Cell(
              title: fr ? 'Date des tests de sélection' : 'Selection test date',
              sub: '${dLong(target, fr)} ${target.year} · ${fr ? 'dans' : 'in'} $weeks ${fr ? 'semaines' : 'weeks'}',
              trail: Icon(Icons.edit_calendar_rounded, color: rc.accent),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: target,
                  firstDate: DateTime.now().add(const Duration(days: 28)),
                  lastDate: DateTime.now().add(const Duration(days: 730)),
                );
                if (d != null) setState(() => target = d);
              },
            ),
          ]),
          Header(fr ? 'Début du plan' : 'Plan start'),
          Wrap(children: [
            if (tom != nm) chip(fr ? 'Demain (${dShortW(tom, true)} ${_mFr[tom.month]})' : 'Tomorrow', start == tom, () => setState(() => start = tom)),
            chip(fr ? 'Lundi ${nm.day} ${_mFr[nm.month]}' : 'Monday ${_mEn[nm.month]} ${nm.day}', start == nm, () => setState(() => start = nm)),
            if (start != nm && start != tom) chip('${dShortW(start, fr)} ${fr ? _mFr[start.month] : _mEn[start.month]}', true, () {}),
            ActionChip(
              avatar: Icon(Icons.calendar_month_rounded, size: 18, color: rc.accent),
              label: Text(fr ? 'Autre date' : 'Other date'),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: start,
                  firstDate: day0(DateTime.now()).subtract(const Duration(days: 28)),
                  lastDate: target.subtract(const Duration(days: 42)),
                );
                if (d != null) setState(() => start = day0(d));
              },
            ),
          ]),
          const SizedBox(height: 6),
          Text(
              start.isBefore(day0(DateTime.now()))
                  ? (fr ? 'Date passée : les séances depuis cette date seront à rattraper.' : 'Past date: sessions since then will need catching up.')
                  : (fr
                      ? 'Départ le ${dLong(start, true).toLowerCase()}${start.weekday > 1 ? ' : la 1re semaine ne garde que tes jours à partir de là' : ''}, avec le bilan de départ.'
                      : 'Starts ${dLong(start, false)}, with the starting check.'),
              style: TextStyle(fontSize: 13, color: rc.label2)),
          if (weeks < 6)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(fr ? 'Moins de 6 semaines : le plan sera très resserré.' : 'Under 6 weeks: the plan will be very tight.',
                  style: const TextStyle(color: Color(0xFFFF9500))),
            ),
          Header(fr ? 'Poste visé' : 'Target role'),
          Text(fr ? 'Il ajoute une séance spécifique (course, ruck ou natation) selon les épreuves du poste.' : 'Adds a specific session based on the role tests.',
              style: TextStyle(fontSize: 13, color: rc.label2)),
          const SizedBox(height: 8),
          Wrap(children: [
            chip(fr ? 'Général' : 'General', track.isEmpty, () => setState(() => track = '')),
            for (final pr in Catalog.I.profiles)
              if (Prog(s).specKinds(pr).isNotEmpty || pr.id == g.id) chip(i.tr(pr.name), track == pr.id, () => setState(() => track = pr.id)),
          ]),
        ];
      case 1:
        final pg = Prog(s);
        final keys = pg.bilanKeys();
        final old = DateTime.now().subtract(const Duration(days: 42));
        body = [
          title(fr ? 'Ton profil' : 'Your profile', fr ? "Repris de l'app : vérifie que c'est à jour." : 'From the app: check it is up to date.'),
          Group([
            Cell(title: fr ? 'Sexe' : 'Sex', trail: Text(s.me['sex'] == 'F' ? (fr ? 'Femme' : 'Female') : (fr ? 'Homme' : 'Male'), style: TextStyle(color: rc.label))),
            Cell(title: fr ? 'Âge' : 'Age', trail: Text('${s.me['age']}', style: TextStyle(color: rc.label))),
            Cell(title: fr ? 'Poids' : 'Weight', trail: Text('${s.me['bw']} kg', style: TextStyle(color: rc.label))),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(fr ? 'À modifier dans Réglages › Profil si besoin.' : 'Change in Settings › Profile if needed.', style: TextStyle(fontSize: 12, color: rc.label3)),
          ),
          Header(fr ? 'Tes derniers tests' : 'Your latest tests'),
          Group([
            for (final k in keys)
              () {
                final rs = s.tests.where((r) => r['k'] == k).toList()..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
                final r = rs.lastOrNull;
                final fresh = r != null && !parseDate('${r['date']}').isBefore(old);
                return Cell(
                  title: testName(k, i.lang),
                  sub: r == null
                      ? (fr ? 'Jamais testé' : 'Never tested')
                      : '${i.dShort('${r['date']}')}${fresh ? '' : (fr ? ' · ancien' : ' · old')}',
                  trail: Text(r == null ? '–' : fmtV(k, numOf(r['v']), i.lang), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
                );
              }(),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
                fr
                    ? 'La 1re semaine commence par un bilan de ces épreuves : il sert de point de départ, puis un nouveau bilan revient toutes les 6 à 8 semaines.'
                    : 'Week 1 starts with a check of these tests, then a new check every 6 to 8 weeks.',
                style: TextStyle(fontSize: 13, color: rc.label2)),
          ),
          Header(fr ? 'Niveau de départ' : 'Starting level'),
          Seg<int>([(1, fr ? 'Débutant' : 'Beginner'), (2, fr ? 'Intermédiaire' : 'Intermediate')], level, (v) => setState(() => level = v)),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
                level == 1
                    ? (fr ? 'Niveau 1 du programme 12 semaines, puis niveau 2.' : 'Level 1 of the 12-week program, then level 2.')
                    : (fr ? 'Niveau 2, puis un second cycle niveau 2 plus chargé.' : 'Level 2, then a heavier second level-2 cycle.'),
                style: TextStyle(fontSize: 13, color: rc.label2)),
          ),
        ];
      case 2:
        body = [
          title(fr ? 'Tes disponibilités' : 'Your availability',
              fr ? 'Choisis les jours où tu peux t\'entraîner. Garde si possible un jour libre pour rattraper.' : 'Pick the days you can train. Keep a spare day if you can.'),
          Wrap(children: [
            for (var d = 1; d <= 7; d++)
              chip(fr ? _dFrL[d] : _dEnL[d], days.contains(d), () {
                setState(() {
                  days.contains(d) ? days.remove(d) : days.add(d);
                  days.sort();
                });
              }),
          ]),
          const SizedBox(height: 8),
          Text(
              days.length < 3
                  ? (fr ? 'Au moins 3 jours conseillés.' : 'At least 3 days advised.')
                  : (fr ? '${days.length} jours : ${math.min(days.length, 6)} séances par semaine au maximum.' : '${days.length} days.'),
              style: TextStyle(fontSize: 13, color: days.length < 3 ? const Color(0xFFFF9500) : rc.label2)),
          Header(fr ? 'Jours sans entraînement' : 'Days off'),
          Group([
            SwitchListTile(
              value: fetes,
              activeTrackColor: rc.greenF,
              title: Text(fr ? 'Fêtes de fin d\'année' : 'Year-end holidays', style: TextStyle(fontSize: 17, color: rc.label)),
              subtitle: Text(
                  fr
                      ? 'Rien les 24, 25, 31 décembre et 1er janvier ; ces deux semaines, seulement les 2 séances clés.'
                      : 'Nothing on Dec 24, 25, 31 and Jan 1; those two weeks, only the 2 key sessions.',
                  style: TextStyle(fontSize: 13, color: rc.label2)),
              onChanged: (v) => setState(() => fetes = v),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(children: [
            for (final d in off)
              Padding(
                padding: const EdgeInsets.only(right: 6, bottom: 6),
                child: InputChip(
                  label: Text(dShortW(parseDate(d), fr) + (fr ? ' ${_mFr[parseDate(d).month]}' : ' ${_mEn[parseDate(d).month]}')),
                  onDeleted: () => setState(() => off.remove(d)),
                ),
              ),
            ActionChip(
              avatar: Icon(Icons.event_busy_rounded, size: 18, color: rc.accent),
              label: Text(fr ? 'Ajouter un jour off' : 'Add a day off'),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: start.isAfter(DateTime.now()) ? start : DateTime.now(),
                  firstDate: day0(DateTime.now()),
                  lastDate: target,
                );
                if (d != null && !off.contains(isoDate(d))) setState(() => off = [...off, isoDate(d)]..sort());
              },
            ),
          ]),
          Text(fr ? 'Congés, famille, garde… les séances passent sur tes autres jours dispo.' : 'Leave, family, duty… sessions move to your other days.',
              style: TextStyle(fontSize: 13, color: rc.label2)),
          Header(fr ? 'Durée max d\'une séance' : 'Max session length'),
          Seg<int>([(45, '45 min'), (60, '1 h'), (90, '1 h 30')], dur, (v) => setState(() => dur = v)),
        ];
      case 3:
        SwitchListTile sw(String t, String sub, String k) => SwitchListTile(
              value: gear[k] == true,
              activeTrackColor: rc.greenF,
              title: Text(t, style: TextStyle(fontSize: 17, color: rc.label)),
              subtitle: Text(sub, style: TextStyle(fontSize: 13, color: rc.label2)),
              onChanged: (v) => setState(() => gear[k] = v),
            );
        body = [
          title(fr ? 'Ton matériel' : 'Your gear', fr ? 'Les exercices sont remplacés si tu n\'as pas le matériel.' : 'Exercises are swapped if you lack the gear.'),
          Group([
            sw(fr ? 'Barre de traction' : 'Pull-up bar', fr ? 'Sinon : rowing élastique ou poulie' : 'Otherwise: band row or pulldown', 'bar'),
            sw(fr ? 'Salle de sport' : 'Gym', fr ? 'Poulie haute, machines' : 'Lat pulldown, machines', 'gym'),
            sw(fr ? 'Piscine' : 'Pool', fr ? 'Pour les postes avec épreuve de natation' : 'For roles with a swim test', 'pool'),
            sw(fr ? 'Sac lesté' : 'Loaded pack', fr ? 'Pour les rucks' : 'For rucks', 'bag'),
          ]),
          if (gear['bag'] == true) ...[
            const SizedBox(height: 10),
            CardBox(
              child: Row(children: [
                Expanded(child: Text(fr ? 'Charge max du sac' : 'Max pack load', style: TextStyle(fontSize: 17, color: rc.label))),
                IconButton(onPressed: () => setState(() => gear['kg'] = math.max(5, numOf(gear['kg']) - 1)), icon: Icon(Icons.remove_circle_outline, color: rc.accent)),
                Text('${numOf(gear['kg']).toInt()} kg', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: rc.label)),
                IconButton(onPressed: () => setState(() => gear['kg'] = math.min(40, numOf(gear['kg']) + 1)), icon: Icon(Icons.add_circle_outline, color: rc.accent)),
              ]),
            ),
          ],
          if (track.isNotEmpty && Plan(s).specKindsOf(track).contains('swim') && gear['pool'] != true)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(fr ? 'Ton poste a une épreuve de natation : sans piscine, les séances de nage deviennent du footing.' : 'Your role has a swim test: without a pool, swims become runs.',
                  style: const TextStyle(color: Color(0xFFFF9500))),
            ),
        ];
      default:
        body = [
          title(fr ? 'Ta santé' : 'Your health', fr ? 'Les exercices à risque pour ces zones sont remplacés.' : 'Risky exercises for these areas are swapped.'),
          Wrap(children: [
            for (final (k, f, e) in const [('genoux', 'Genoux', 'Knees'), ('dos', 'Dos', 'Back'), ('epaules', 'Épaules', 'Shoulders'), ('chevilles', 'Chevilles', 'Ankles')])
              chip(fr ? f : e, inj.contains(k), () => setState(() => inj.contains(k) ? inj.remove(k) : inj.add(k))),
          ]),
          const SizedBox(height: 10),
          Text(
              fr
                  ? 'Douleur qui dure, blessure récente : vois un médecin ou un kiné avant de charger. Le plan ne remplace pas un avis médical.'
                  : 'Lasting pain or recent injury: see a doctor or physio first. The plan is not medical advice.',
              style: TextStyle(fontSize: 13, color: rc.label2)),
        ];
    }

    return ColoredBox(
      color: rc.bg,
      child: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(8, top + 6, 16, 0),
          child: Row(children: [
            IconButton(
                onPressed: () => step == 0 ? Navigator.maybePop(context) : setState(() => step--),
                icon: Icon(step == 0 ? Icons.close_rounded : Icons.arrow_back_rounded, color: rc.label)),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: (step + 1) / steps, minHeight: 6, color: rc.accent, backgroundColor: rc.fill),
              ),
            ),
          ]),
        ),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 20), children: body)),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(context).padding.bottom),
          child: Btn(
              step < steps - 1 ? (fr ? 'Continuer' : 'Continue') : (Plan(s).p?['on'] == true ? (fr ? 'Mettre à jour mon plan' : 'Update my plan') : (fr ? 'Créer mon plan' : 'Create my plan')),
              () {
            if (step == 2 && days.isEmpty) return;
            if (step < steps - 1) {
              setState(() => step++);
              return;
            }
            Plan.create(s, {
              'start': isoDate(start),
              'target': isoDate(target),
              'kind': 'tests',
              'level': level,
              'days': days,
              'dur': dur,
              'gear': gear,
              'inj': inj,
              'track': track,
              'off': off,
              'fetes': fetes,
            });
            Navigator.pop(context);
            toast(context, fr ? 'Plan prêt jusqu\'au ${dMed(target, true)}' : 'Plan ready until ${dMed(target, false)}');
          }),
        ),
      ]),
    );
  }
}

/* ---------------- vue du plan ---------------- */

class PlanView extends StatefulWidget {
  const PlanView({super.key});
  @override
  State<PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends State<PlanView> {
  int? openW;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final pl = Plan(s);
    if (!pl.on) return _intro(context);
    final now = day0(DateTime.now());
    final wNow = math.max(0, pl.weekNow);
    final wk = wNow <= pl.targetWeek ? pl.week(wNow) : null;
    final left = daysBetween(now, pl.target);
    final ad = pl.adherence();
    openW ??= -1;

    return RPage(
      title: fr ? 'Mon plan' : 'My plan',
      back: i.t('ready'),
      actions: [IconBtn(Icons.tune_rounded, fr ? 'Modifier' : 'Edit', () => openPlanSetup(context))],
      children: [
        // compte à rebours
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: rc.accent, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fr ? 'Tests de sélection' : 'Selection tests', style: TextStyle(color: rc.onAccent.withValues(alpha: .9))),
                if (pl.notStarted)
                  Text(fr ? 'Démarre le ${dLong(pl.first, true).toLowerCase()}' : 'Starts ${dLong(pl.first, false)}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: rc.onAccent)),
                Text(left > 0 ? 'J-$left' : (left == 0 ? (fr ? "C'est aujourd'hui !" : "It's today!") : (fr ? 'Passé' : 'Past')),
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: rc.onAccent)),
                Text(dMed(pl.target, fr), style: TextStyle(color: rc.onAccent)),
              ]),
            ),
            Column(children: [
              Text(ad.due == 0 ? '–' : '${(ad.done / ad.due * 100).round()} %', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: rc.onAccent)),
              Text(fr ? 'assiduité' : 'adherence', style: TextStyle(fontSize: 12, color: rc.onAccent.withValues(alpha: .9))),
              Text('${ad.done}/${ad.due}', style: TextStyle(fontSize: 12, color: rc.onAccent.withValues(alpha: .9))),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        _Timeline(pl),
        if (!pl.notStarted && ad.done == 0 && !s.sessions.any((x) => '${x['prog'] ?? ''}'.startsWith('P'))) ...[
          const SizedBox(height: 12),
          Group([
            Cell(
              lead: Icon(Icons.event_repeat_rounded, color: rc.accent),
              title: fr ? 'Pas encore commencé ?' : 'Not started yet?',
              sub: fr ? 'Faire démarrer le plan lundi ${Plan.nextMonday().day} ${_mFr[Plan.nextMonday().month]}' : 'Start the plan next Monday',
              chevron: true,
              onTap: () {
                Plan.create(s, {...pl.p!, 'start': isoDate(Plan.nextMonday())});
                toast(context, fr ? 'Le plan démarre lundi ${Plan.nextMonday().day} ${_mFr[Plan.nextMonday().month]}' : 'The plan starts next Monday');
              },
            ),
          ]),
        ],
        if (pl.paused) ...[
          const SizedBox(height: 12),
          CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.healing_rounded, color: Color(0xFFFF9500)),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(
                        fr
                            ? 'En pause depuis le ${i.dShort('${(pl.p!['pause'] as Map)['from']}')}'
                            : 'Paused since ${i.dShort('${(pl.p!['pause'] as Map)['from']}')}',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label))),
              ]),
              const SizedBox(height: 6),
              Text(
                  fr
                      ? 'Repose-toi. Quand tu reprends, le plan repart là où tu en étais, avec une reprise progressive si l\'arrêt a duré 5 jours ou plus, et se resserre pour finir à temps.'
                      : 'Rest. When you resume, the plan picks up where you were, with a gradual return after 5+ days off.',
                  style: TextStyle(color: rc.label2)),
              const SizedBox(height: 10),
              Btn(fr ? 'Je reprends' : "I'm back", () {
                pl.resume();
                toast(context, fr ? 'Bon retour ! Le plan est recalé.' : 'Welcome back! Plan adjusted.');
              }),
            ]),
          ),
        ],
        if (wk != null) ...[
          Header(pl.notStarted
              ? '${fr ? 'Semaine 1' : 'Week 1'} · ${phaseName(wk.phase, fr)}'
              : '${fr ? 'Cette semaine' : 'This week'} · ${phaseName(wk.phase, fr)}'),
          _weekNotes(context, pl, wk),
          for (final x in wk.sessions) SessRow(pl, x),
          if (wk.sessions.isEmpty)
            CardBox(child: Text(phaseTip(wk.phase, fr), style: TextStyle(color: rc.label2))),
          const SizedBox(height: 6),
          _weekActions(context, pl, wk),
        ],
        Header(fr ? 'Semaines à venir' : 'Coming weeks'),
        for (var w = wNow + 1; w <= pl.targetWeek; w++) ...[
          () {
            final ph = pl.phaseOf(w);
            final mon = pl.start.add(Duration(days: w * 7));
            final open = openW == w;
            final x = open ? pl.week(w) : null;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Group([
                  Cell(
                    lead: Container(width: 10, height: 36, decoration: BoxDecoration(color: _phaseCols[ph], borderRadius: BorderRadius.circular(5))),
                    titleW: Text.rich(TextSpan(style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: rc.label), children: [
                      TextSpan(text: '${fr ? 'Semaine' : 'Week'} ${w + 1} · ${phaseName(ph, fr)}'),
                    ])),
                    sub: '${fr ? 'du' : 'from'} ${dShortW(mon, fr)} ${fr ? _mFr[mon.month] : _mEn[mon.month]}'
                        '${pl.deloadOf(w) ? (fr ? ' · allégée' : ' · light') : ''}'
                        '${_hasBilan(pl, w) ? (fr ? ' · bilan' : ' · check') : ''}'
                        '${(pl.p!['busy'] as List? ?? const []).contains(w) ? (fr ? ' · chargée' : ' · busy') : ''}'
                        '${(pl.p!['travel'] as List? ?? const []).contains(w) ? (fr ? ' · déplacement' : ' · travel') : ''}',
                    trail: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: rc.label3),
                    onTap: () => setState(() => openW = open ? -1 : w),
                  ),
                ]),
              ),
              if (x != null) ...[
                _weekNotes(context, pl, x),
                for (final y in x.sessions) SessRow(pl, y),
                _weekActions(context, pl, x),
                const SizedBox(height: 8),
              ],
            ]);
          }(),
        ],
        const SizedBox(height: 14),
        Group([
          Cell(
              title: fr ? 'Modifier mon plan' : 'Edit my plan',
              sub: fr ? 'Début, date des tests, jours, matériel, santé' : 'Start, test date, days, gear, health',
              chevron: true,
              onTap: () => openPlanSetup(context)),
          Cell(
              title: fr ? 'Rappels' : 'Reminders',
              sub: fr ? 'Séance du jour, rattrapage, semaine à venir' : 'Today, catch-up, next week',
              chevron: true,
              onTap: () => notifSheet(context)),
          Cell(title: fr ? 'Bien exécuter les épreuves, conseils' : 'Test technique and tips', chevron: true, onTap: () => openPage(context, const HelpView(open: 'prog'))),
          Cell(
            title: fr ? 'Arrêter le plan' : 'Stop the plan',
            titleColor: const Color(0xFFFF3B30),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text(fr ? 'Arrêter le plan ?' : 'Stop the plan?'),
                  content: Text(fr ? 'Tes séances faites restent dans le journal. Tu pourras recréer un plan.' : 'Your done sessions stay in the log.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: Text(i.t('cancel'))),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: Text(fr ? 'Arrêter' : 'Stop')),
                  ],
                ),
              );
              if (ok == true) {
                (s.st['plan'] as Map)['on'] = false;
                s.save();
              }
            },
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
              fr
                  ? 'Plan construit sur le programme 12 semaines (mêmes exercices et bilans). Vérifie les épreuves exactes de ta sélection auprès de ton CIRFA.'
                  : 'Plan built on the 12-week program. Check the exact tests with your recruiter.',
              style: TextStyle(fontSize: 13, color: rc.label3)),
        ),
      ],
    );
  }

  Widget _intro(BuildContext context) {
    final i = context.i;
    final fr = i.lang == 'fr';
    final s = context.store;
    return RPage(
      title: fr ? 'Programme sélection' : 'Selection program',
      back: i.t('ready'),
      children: [
        CardBox(
          child: Column(children: [
            EmptyIl('shield', fr ? 'Ton plan jusqu\'au jour des tests' : 'Your plan up to test day',
                fr
                    ? 'Construit sur le programme 12 semaines, étalé jusqu\'à ta date : phases, bilans réguliers, semaines allégées, affûtage final. Il s\'adapte à tes contre-temps.'
                    : 'Built on the 12-week program, spread up to your date, adapting to setbacks.'),
            Btn(fr ? 'Créer mon plan' : 'Create my plan', () => openPlanSetup(context)),
          ]),
        ),
        if (Prog(s).on) ...[
          const SizedBox(height: 12),
          Group([
            Cell(
              title: fr ? 'Programme 12 semaines (en cours)' : '12-week program (ongoing)',
              sub: fr ? 'Ta progression reste visible ici' : 'Your progress stays here',
              chevron: true,
              onTap: () => openPage(context, const ProgView()),
            ),
          ]),
        ],
      ],
    );
  }
}

bool _hasBilan(Plan pl, int w) {
  if (w == 0) return true;
  final a = pl.posOf(w - 1).round(), b = pl.posOf(w).round();
  for (var k = a + 1; k <= b; k++) {
    final bb = pl.seq[k.clamp(0, pl.seq.length - 1)].bilan;
    if (bb != null && bb != 'final') return true;
  }
  return false;
}

Widget _weekNotes(BuildContext context, Plan pl, PWeek wk) {
  final rc = context.rc;
  final i = context.i;
  final fr = i.lang == 'fr';
  final notes = <(IconData, Color, String)>[];
  if (wk.bilan != null) {
    notes.add((
      Icons.flag_rounded,
      const Color(0xFF2979FF),
      fr
          ? 'Semaine de bilan : mesure tes épreuves (${Prog(pl.s).bilanKeys().map((k) => testName(k, 'fr')).join(', ')}). Le plan s\'appuie dessus.'
          : 'Check week: measure your tests.'
    ));
  }
  if (wk.reprise) {
    notes.add((Icons.healing_rounded, const Color(0xFFFF9500), fr ? 'Semaine de reprise : volumes réduits après ton arrêt.' : 'Return week: reduced volume after your break.'));
  }
  if (wk.deload) {
    notes.add((Icons.battery_charging_full_rounded, const Color(0xFF34C759), fr ? 'Semaine allégée : moins de séries pour assimiler.' : 'Light week: fewer sets to absorb the work.'));
  }
  if (wk.busy) notes.add((Icons.event_busy_rounded, const Color(0xFFFF9500), fr ? 'Semaine chargée : seulement les 2 séances clés.' : 'Busy week: only the 2 key sessions.'));
  if (wk.travel) notes.add((Icons.luggage_rounded, const Color(0xFFAF52DE), fr ? 'Déplacement : exercices sans matériel.' : 'Travel: no-gear exercises.'));
  if (pl.inj.isNotEmpty) {
    notes.add((Icons.health_and_safety_rounded, rc.label2, fr ? 'Adapté pour : ${pl.inj.join(', ')}' : 'Adapted for: ${pl.inj.join(', ')}'));
  }
  if (notes.isEmpty) {
    notes.add((Icons.info_outline_rounded, rc.label2, phaseTip(wk.phase, fr)));
  }
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(children: [
      for (final (ic, c, t) in notes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ic, size: 18, color: c),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: TextStyle(fontSize: 14, color: rc.label2))),
          ]),
        ),
      if (wk.bilan != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => testSheet(context, null, k0: Prog(pl.s).bilanKeys().first),
            icon: const Icon(Icons.add_rounded),
            label: Text(fr ? 'Noter un test' : 'Log a test'),
          ),
        ),
    ]),
  );
}

Widget _weekActions(BuildContext context, Plan pl, PWeek wk) {
  final fr = context.i.lang == 'fr';
  final rc = context.rc;
  if (wk.phase == 'day') return const SizedBox();
  return Wrap(spacing: 8, children: [
    FilterChip(
      label: Text(fr ? 'Semaine chargée' : 'Busy week'),
      selected: wk.busy,
      selectedColor: rc.accent.withValues(alpha: .2),
      onSelected: (v) => pl.setBusy(wk.w, v),
    ),
    FilterChip(
      label: Text(fr ? 'Déplacement' : 'Travel'),
      selected: wk.travel,
      selectedColor: rc.accent.withValues(alpha: .2),
      onSelected: (v) => pl.setTravel(wk.w, v),
    ),
  ]);
}

/// Frise des phases jusqu'à la date des tests, avec la position du jour.
class _Timeline extends StatelessWidget {
  final Plan pl;
  const _Timeline(this.pl);
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final fr = context.i.lang == 'fr';
    final n = pl.targetWeek + 1;
    final cur = pl.weekNow.clamp(0, n - 1);
    final ph = [for (var w = 0; w < n; w++) pl.phaseOf(w)];
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('${fr ? 'Semaine' : 'Week'} ${cur + 1}/$n', style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
          const Spacer(),
          Text(phaseName(ph[cur], fr), style: TextStyle(fontWeight: FontWeight.w700, color: _phaseCols[ph[cur]])),
        ]),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (c, bc) => Stack(clipBehavior: Clip.none, children: [
            Row(children: [
              for (var w = 0; w < n; w++)
                Expanded(
                  child: Container(
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: .5),
                    decoration: BoxDecoration(
                      color: _phaseCols[ph[w]]!.withValues(alpha: w < cur ? 1 : .35),
                      borderRadius: BorderRadius.horizontal(left: Radius.circular(w == 0 ? 6 : 0), right: Radius.circular(w == n - 1 ? 6 : 0)),
                    ),
                  ),
                ),
            ]),
            Positioned(
              left: (bc.maxWidth * (cur + .5) / n) - 6,
              top: -4,
              child: Container(
                  width: 12,
                  height: 20,
                  decoration: BoxDecoration(color: rc.label, borderRadius: BorderRadius.circular(4), border: Border.all(color: rc.card, width: 2))),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 4, children: [
          for (final k in ['fond', 'dev', 'spe', 'taper'])
            if (ph.contains(k))
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: _phaseCols[k], shape: BoxShape.circle)),
                const SizedBox(width: 4),
                Text(phaseName(k, fr), style: TextStyle(fontSize: 12, color: rc.label2)),
              ]),
        ]),
      ]),
    );
  }
}

/* ---------------- séance ---------------- */

class SessRow extends StatelessWidget {
  final Plan pl;
  final PSess x;
  const SessRow(this.pl, this.x, {super.key});

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final (lab, col) = switch (x.state) {
      'done' => (fr ? 'Fait' : 'Done', rc.greenF),
      'today' => (fr ? "Aujourd'hui" : 'Today', rc.accent),
      'late' => (fr ? 'À rattraper' : 'To catch up', const Color(0xFFFF9500)),
      'missed' => (fr ? 'Ratée' : 'Missed', const Color(0xFFFF3B30)),
      'skipped' => (fr ? 'Sautée' : 'Skipped', rc.label3),
      'paused' => (fr ? 'En pause' : 'Paused', rc.label3),
      _ => (fr ? 'Prévue' : 'Planned', rc.label2),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: x.state == 'today' ? rc.accent.withValues(alpha: .08) : rc.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => planSessSheet(context, pl, x),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              SizedBox(
                width: 46,
                child: Column(children: [
                  Text(fr ? _dFr[x.date.weekday] : _dEn[x.date.weekday], style: TextStyle(fontSize: 12, color: rc.label2)),
                  Text('${x.date.day}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: rc.label)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                        child: Text(x.title(i.lang),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: x.state == 'skipped' ? rc.label3 : rc.label,
                                decoration: x.state == 'skipped' ? TextDecoration.lineThrough : null))),
                    if (x.keyS) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(Icons.star_rounded, size: 15, color: rc.accent)),
                  ]),
                  const SizedBox(height: 2),
                  Text(
                      [
                        '~${pl.minutesOf(x) + 15} min',
                        if (x.carried) (fr ? 'rattrapage' : 'catch-up'),
                        if (x.short) (fr ? 'version courte' : 'short'),
                        if (x.light && !x.short) (fr ? 'allégée' : 'light'),
                      ].join(' · '),
                      style: TextStyle(fontSize: 13, color: rc.label2)),
                ]),
              ),
              Pill(lab, Colors.white, col),
            ]),
          ),
        ),
      ),
    );
  }
}

void planSessSheet(BuildContext context, Plan pl, PSess x) {
  final i = context.i;
  final fr = i.lang == 'fr';
  openSheet(context, (c) {
    final rc = c.rc;
    final s = c.store;
    // relit l'état à jour (contre-temps appliqués)
    final wk = Plan(s).week(x.week + (x.carried ? 1 : 0));
    final y = wk.sessions.where((z) => z.key == x.key).firstOrNull ?? x;
    final done = y.state == 'done';
    final tomorrow = day0(DateTime.now()).add(const Duration(days: 1));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetBar(y.title(i.lang), right: fr ? 'Fermer' : 'Close', onRight: () => Navigator.pop(c)),
        Text('${dLong(y.date, fr)} · ${fr ? 'semaine' : 'week'} ${y.week + 1} · ~${Plan(s).minutesOf(y) + 15} min${y.keyS ? (fr ? ' · séance clé' : ' · key session') : ''}',
            style: TextStyle(color: rc.label2)),
        const SizedBox(height: 10),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Theme(
              data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(fr ? 'Échauffement' : 'Warm-up', style: TextStyle(fontSize: 14, color: rc.label2)),
                children: [
                  for (final t in [...Content.I.pwu, if (y.slot != 's2') Content.I.pwuRun])
                    Align(alignment: Alignment.centerLeft, child: Text('• ${i.tr(t)}', style: TextStyle(fontSize: 14, color: rc.label2))),
                ],
              ),
            ),
            for (final it in y.items)
              () {
                final kk = it[0] as String;
                final a = it.sublist(1);
                final mv = Content.I.pxMv[kk] as String?;
                final px = (Content.I.px[kk] as Map?) ?? const {};
                return InkWell(
                  onTap: mv == null ? null : () => moveSheet(c, mv, tmFromItem(kk, a, i.lang)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      SizedBox(width: 54, height: 36, child: mv == null ? null : MoveAnim(mv, height: 36)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(i.tr(px['n']), style: TextStyle(fontSize: 15, color: rc.label))),
                      Text(pxDesc(kk, a, i.lang), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: rc.label)),
                    ]),
                  ),
                );
              }(),
            Theme(
              data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(fr ? 'Retour au calme' : 'Cool-down', style: TextStyle(fontSize: 14, color: rc.label2)),
                children: [
                  for (final t in Content.I.pcd) Align(alignment: Alignment.centerLeft, child: Text('• ${i.tr(t)}', style: TextStyle(fontSize: 14, color: rc.label2))),
                ],
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (done)
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () {
              Navigator.pop(c);
              sessionSheet(context, y.log);
            },
            child: Text(fr ? 'Voir la séance faite' : 'View the session'),
          )
        else if (y.state != 'paused') ...[
          Btn(fr ? 'Faire cette séance' : 'Do this session', () {
            Navigator.pop(c);
            sessionSheet(context, null, preset: Plan(s).preset(y, i.lang));
          }),
          if (y.cat != 'str')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  fr
                      ? 'Une ${y.cat == 'ruck' ? 'sortie ruck' : (y.cat == 'swim' ? 'séance de natation' : 'course')} enregistrée (COROS, GPS ou journal) la veille, le jour même ou le lendemain la valide automatiquement.'
                      : 'A matching outing logged the day before, same day or day after validates it automatically.',
                  style: TextStyle(fontSize: 12, color: rc.label3)),
            ),
          Header(fr ? 'Contre-temps ?' : 'Setback?'),
          Group([
            Cell(
              lead: Icon(Icons.timer_outlined, color: rc.accent),
              title: y.short ? (fr ? 'Revenir à la version complète' : 'Back to the full version') : (fr ? 'Pas le temps : version courte' : 'No time: short version'),
              sub: fr ? 'Environ 30 min, l\'essentiel de la séance' : 'About 30 min, the essentials',
              onTap: () {
                Plan(s).setShort(y, !y.short);
                Navigator.pop(c);
                planSessSheet(context, Plan(s), y);
              },
            ),
            Cell(
              lead: Icon(Icons.event_repeat_rounded, color: rc.accent),
              title: fr ? 'Reporter' : 'Move',
              sub: fr ? 'Choisis un autre jour' : 'Pick another day',
              onTap: () async {
                final d = await showDatePicker(
                  context: c,
                  initialDate: tomorrow.isAfter(y.date) ? tomorrow : y.date.add(const Duration(days: 1)),
                  firstDate: day0(DateTime.now()),
                  lastDate: day0(DateTime.now()).add(const Duration(days: 13)),
                );
                if (d == null) return;
                Plan(s).move(y, d);
                if (c.mounted) Navigator.pop(c);
                if (context.mounted) toast(context, fr ? 'Reportée au ${dLong(d, true)}' : 'Moved to ${dLong(d, false)}');
              },
            ),
            Cell(
              lead: Icon(Icons.redo_rounded, color: rc.accent),
              title: fr ? 'Reporter à demain' : 'Move to tomorrow',
              onTap: () {
                Plan(s).move(y, tomorrow);
                Navigator.pop(c);
                toast(context, fr ? 'Reportée à demain' : 'Moved to tomorrow');
              },
            ),
            Cell(
              lead: Icon(Icons.not_interested_rounded, color: rc.label2),
              title: fr ? 'Sauter cette séance' : 'Skip this session',
              sub: y.keyS
                  ? (fr ? 'Séance clé : mieux vaut la version courte' : 'Key session: the short version is better')
                  : (fr ? 'Séance complémentaire, sans conséquence' : 'Optional session, no harm'),
              onTap: () {
                Plan(s).skip(y, true);
                Navigator.pop(c);
              },
            ),
            Cell(
              lead: const Icon(Icons.healing_rounded, color: Color(0xFFFF9500)),
              title: fr ? 'Malade ou blessé' : 'Sick or injured',
              sub: fr ? 'Met le plan en pause, puis reprise progressive' : 'Pauses the plan, then a gradual return',
              onTap: () {
                Plan(s).pauseNow('sick');
                Navigator.pop(c);
                toast(context, fr ? 'Plan en pause. Soigne-toi bien.' : 'Plan paused. Get well.');
              },
            ),
          ]),
        ] else
          Text(fr ? 'Plan en pause.' : 'Plan paused.', style: TextStyle(color: rc.label2)),
        if (y.state == 'skipped')
          TextButton(
            onPressed: () {
              Plan(s).skip(y, false);
              Navigator.pop(c);
            },
            child: Text(fr ? 'Annuler : remettre la séance' : 'Undo: restore the session'),
          ),
      ]),
    );
  });
}

/// Ligne de l'accueil et de Prêt ? : séance du jour du plan.
class PlanCell extends StatelessWidget {
  const PlanCell({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final fr = i.lang == 'fr';
    final pl = Plan(s);
    if (!pl.on) {
      return Group([
        Cell(
          title: fr ? 'Programme jusqu\'à ta sélection' : 'Program up to your selection',
          sub: fr ? 'Ton plan jusqu\'au jour des tests, qui s\'adapte à tes contre-temps' : 'Your plan up to test day, adapting to setbacks',
          chevron: true,
          onTap: () => openPlan(context),
        ),
      ]);
    }
    final left = daysBetween(DateTime.now(), pl.target);
    if (pl.paused) {
      return Group([
        Cell(
          title: fr ? 'Plan en pause' : 'Plan paused',
          sub: fr ? 'J-$left · touche « Je reprends » quand tu vas mieux' : 'D-$left · tap “I\'m back” when better',
          chevron: true,
          onTap: () => openPlan(context),
        ),
      ]);
    }
    final x = pl.nextSession();
    if (pl.notStarted) {
      return Group([
        Cell(
          title: fr ? 'Plan · démarre ${dLong(pl.first, true).toLowerCase()}' : 'Plan · starts ${dLong(pl.first, false)}',
          sub: x == null ? 'J-$left' : '${fr ? '1re séance' : 'First session'} : ${x.title(i.lang)} · ${dLong(x.date, fr)} · J-$left',
          trail: Icon(Icons.chevron_right_rounded, color: rc.label3),
          onTap: () => openPlan(context),
        ),
      ]);
    }
    final today = x != null && (x.state == 'today' || x.state == 'late');
    return Group([
      Cell(
        title: x == null
            ? (fr ? 'Plan · J-$left' : 'Plan · D-$left')
            : (today ? '${fr ? "Aujourd'hui" : 'Today'} : ${x.title(i.lang)}' : '${fr ? 'Prochaine' : 'Next'} : ${x.title(i.lang)}'),
        sub: x == null
            ? (fr ? 'Rien de prévu' : 'Nothing planned')
            : '${today ? (x.state == 'late' ? (fr ? 'à rattraper' : 'to catch up') : '~${pl.minutesOf(x) + 15} min') : dLong(x.date, fr)} · ${phaseName(pl.phaseOf(x.week), fr)} · J-$left',
        trail: x != null && today
            ? Btn(i.t('start'), () => planSessSheet(context, pl, x), small: true)
            : Icon(Icons.chevron_right_rounded, color: rc.label3),
        onTap: () => openPlan(context),
      ),
    ]);
  }
}

/// Action venue d'un bouton de notification : ouvrir la séance, passer en version courte, reporter à demain.
void planGo(BuildContext context, String act, String key) {
  final s = App.read(context);
  final pl = Plan(s);
  if (!pl.on) return;
  final fr = s.lang == 'fr';
  PSess? x;
  final w = math.max(0, pl.weekNow);
  for (var k = math.max(0, w - 1); k <= math.min(w + 2, pl.targetWeek) && x == null; k++) {
    x = pl.week(k).sessions.where((y) => y.key == key).firstOrNull;
  }
  openPlan(context);
  if (x == null) return;
  final y = x;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    if (act == 'move') {
      final t = day0(DateTime.now()).add(const Duration(days: 1));
      pl.move(y, t);
      toast(context, fr ? '${y.title('fr')} reportée à demain' : '${y.title('en')} moved to tomorrow');
      return;
    }
    if (act == 'short' && !y.short) pl.setShort(y, true);
    planSessSheet(context, Plan(s), y);
  });
}
