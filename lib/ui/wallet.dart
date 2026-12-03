/// Ruck Me : banque fictive de tes entraînements (violet, comme en v2).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/content.dart';
import '../core/features.dart';
import '../core/fmt.dart';
import '../core/logic.dart';
import 'art.dart';
import 'kit.dart';
import 'more_sheets.dart';

Color _c(String h) => Color(int.parse('FF${h.substring(1)}', radix: 16));

/// Thème violet de Ruck Me (indépendant de la couleur d'accent).
Widget rmTheme(BuildContext context, Widget child) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final base = RC.of(context);
  final rc = dark
      ? RC(
          bg: const Color(0xFF0C0B14),
          card: const Color(0xFF1A1826),
          label: const Color(0xFFF2F0FA),
          label2: const Color(0xFFB3AFC8),
          label3: const Color(0xFF8C88A3),
          sep: const Color(0x29B4AAE6),
          fill: const Color(0x24A894FF),
          accent: const Color(0xFFA894FF),
          onAccent: const Color(0xFF0C0B14),
          red: base.red,
          orange: base.orange,
          green: base.green,
          redF: base.redF,
          orangeF: base.orangeF,
          greenF: base.greenF)
      : RC(
          bg: const Color(0xFFF3F2F9),
          card: Colors.white,
          label: const Color(0xFF14112B),
          label2: const Color(0xFF57536E),
          label3: const Color(0xFF8C88A3),
          sep: const Color(0x243C3278),
          fill: const Color(0x145B3FE0),
          accent: const Color(0xFF5B3FE0),
          onAccent: Colors.white,
          red: const Color(0xFFC4001A),
          orange: base.orange,
          green: base.green,
          redF: base.redF,
          orangeF: base.orangeF,
          greenF: base.greenF);
  return Theme(data: Theme.of(context).copyWith(extensions: [rc]), child: child);
}

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});
  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  String v = 'home';
  bool splash = true;
  bool party = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => splash = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _milestone());
  }

  void _milestone() {
    final s = App.read(context);
    final wl = Wallet(s);
    final w = wl.state(s.lang);
    final last = (wl.w['lastDone'] as num?)?.toInt() ?? -1;
    if (last >= 0 && w.done > last) {
      final m = (wl.w['miles'] as List)[w.done - 1] as Map;
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (!mounted) return;
        setState(() => party = true);
        toast(context, context.i.t('rmMilestone', {'n': context.i.tr(m['n'])}));
      });
    }
    if (last != w.done) {
      wl.w['lastDone'] = w.done;
      s.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return rmTheme(
      context,
      Builder(builder: (context) {
        final rc = context.rc;
        return PopScope(
          canPop: v == 'home',
          onPopInvokedWithResult: (did, _) {
            if (!did) setState(() => v = 'home');
          },
          child: Scaffold(
            backgroundColor: rc.bg,
            body: Stack(children: [
              _body(context),
              if (party) const Positioned(top: 200, left: 0, right: 0, child: Center(child: Burst())),
              if (splash && !MediaQuery.of(context).disableAnimations)
                GestureDetector(
                  onTap: () => setState(() => splash = false),
                  child: Container(
                    color: const Color(0xFF5B3FE0),
                    alignment: Alignment.center,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: .6, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.elasticOut,
                      builder: (_, k, child) => Transform.scale(scale: k, child: child),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        SvgPicture.string(walletLogo(Colors.white, const Color(0xFF5B3FE0)), width: 150),
                        const SizedBox(height: 10),
                        const Text('Ruck Me', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _body(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final rc = context.rc;
    final wl = Wallet(s);
    final w = wl.state(s.lang);
    final miles = wl.w['miles'] as List;
    Widget hdr(String? title) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            if (title != null) ...[
              IconButton(onPressed: () => setState(() => v = 'home'), icon: Icon(Icons.chevron_left, size: 30, color: rc.accent)),
              Expanded(child: Text(title, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: rc.label))),
            ] else ...[
              GestureDetector(
                onTap: () => Navigator.maybePop(context),
                child: SvgPicture.string(walletLogo(rc.accent, rc.card), width: 46),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _tierInfo(context, w),
                child: Pill(wl.cardName(w.card), Colors.white, _c((Content.I.cardc[w.card] as List)[1] as String)),
              ),
              const Spacer(),
              CircleAvatar(
                backgroundColor: rc.accent,
                child: Text(((s.me['name'] as String?) ?? '?').trim().isEmpty ? '?' : (s.me['name'] as String).trim().substring(0, 1).toUpperCase(),
                    style: TextStyle(color: rc.onAccent, fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
        );
    Widget money(double n, {double size = 44, Color? color}) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: n),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, x, __) => Text(wl.money(x), style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color ?? Colors.white)),
        );
    Widget card(Widget inner) {
      final cc = [for (final x in Content.I.cardc[w.card] as List) _c(x as String)];
      return Container(
        constraints: const BoxConstraints(minHeight: 190),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(colors: cc, begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: cc[1].withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 8))],
        ),
        child: Stack(children: [
          Positioned(right: -40, bottom: -40, child: Opacity(opacity: .12, child: SvgPicture.string(walletLogo(Colors.white, cc[1]), width: 220))),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('Ruck Me', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18)),
              const SizedBox(width: 8),
              Text(wl.cardName(w.card), style: TextStyle(color: Colors.white.withValues(alpha: .8))),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  wl.w['cur'] = wl.w['cur'] == '€' ? r'$' : '€';
                  s.save();
                },
                child: Pill('${wl.w['cur'] == '€' ? 'EUR' : 'USD'} ⇄', Colors.white, Colors.white.withValues(alpha: .18)),
              ),
            ]),
            const SizedBox(height: 18),
            inner,
          ]),
        ]),
      );
    }

    Widget glass(Widget child, {EdgeInsets pad = const EdgeInsets.all(18)}) => Container(
          margin: const EdgeInsets.only(top: 12),
          padding: pad,
          decoration: BoxDecoration(color: rc.card, borderRadius: BorderRadius.circular(22)),
          child: child,
        );
    Widget row(IconData ic, String l, VoidCallback onTap, {bool light = false}) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Material(
            color: light ? rc.fill : Colors.white.withValues(alpha: .16),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(ic, color: light ? rc.accent : Colors.white),
                  const SizedBox(width: 10),
                  Text(l, style: TextStyle(fontWeight: FontWeight.w700, color: light ? rc.accent : Colors.white)),
                  const Spacer(),
                  Icon(Icons.chevron_right, color: light ? rc.accent : Colors.white),
                ]),
              ),
            ),
          ),
        );
    Widget hero(double size) {
      final mb = [for (final x in Content.I.moodbg[w.mood] as List) _c(x as String)];
      return Container(
        height: size + 20,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: LinearGradient(colors: mb, begin: Alignment.topCenter, end: Alignment.bottomCenter)),
        alignment: Alignment.center,
        child: Mascot(w.mood, size: size),
      );
    }

    Widget prog() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: w.pct / 100),
              duration: const Duration(milliseconds: 900),
              builder: (_, x, __) => LinearProgressIndicator(value: x, minHeight: 10, color: rc.accent, backgroundColor: rc.fill),
            ),
          ),
        );
    String toNext() => w.next != null ? i.t('rmToNext', {'a': wl.money(w.left)}) : i.t('rmAllDone');
    Widget dock(List<Widget> b) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [for (var k = 0; k < b.length; k++) ...[if (k > 0) const SizedBox(width: 8), Expanded(child: b[k])]]),
        );
    Widget btn(String l, VoidCallback f, {bool pri = false}) => pri
        ? FilledButton(
            style: FilledButton.styleFrom(backgroundColor: rc.accent, foregroundColor: rc.onAccent, minimumSize: const Size(0, 50)),
            onPressed: f,
            child: Text(l, textAlign: TextAlign.center))
        : OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), foregroundColor: rc.accent), onPressed: f, child: Text(l, textAlign: TextAlign.center));
    final fake = Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text('${i.t('fake')}.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: rc.label3)),
    );

    void move(bool toSav) {
      formSheet(context, toSav ? i.t('rmSetAside') : i.t('rmTakeOut'), [('amt', i.t('amount'), true, '')], (val) {
        final a = int.tryParse(val['amt'] ?? '') ?? 0;
        final mx = toSav ? w.bal : w.sav;
        if (a <= 0 || a > mx) {
          toast(context, a > mx ? i.t('tooPoor') : i.t('badAmount'));
          return false;
        }
        (wl.w['mv'] as List).add(<String, dynamic>{
          'id': uid(),
          'd': isoDate(DateTime.now()),
          'l': toSav ? i.t('rmMovedTo') : i.t('rmMovedFrom'),
          'a': toSav ? -a : a,
          'sv': toSav ? a : -a,
          'k': 'g'
        });
        haptic(context);
        s.save();
        return true;
      });
    }

    List<Widget> page;
    switch (v) {
      case 'checking':
        page = [
          hdr(i.t('rmChecking')),
          card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            money(w.bal),
            Text('${i.t('lifetime')} · ${wl.money(w.earned)}', style: TextStyle(color: Colors.white.withValues(alpha: .8))),
          ])),
          dock([btn(i.t('rmSetAside'), () => move(true), pri: true), btn(i.t('rmPerks'), () => setState(() => v = 'perks')), btn(i.t('rmTx'), () => setState(() => v = 'txs'))]),
          glass(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.t('rmEarnTitle'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: rc.label)),
            const SizedBox(height: 6),
            Text(i.t('earnRules'), style: TextStyle(color: rc.label2, height: 1.4)),
          ])),
          fake,
        ];
      case 'savings':
        page = [
          hdr(i.t('rmSav')),
          Stack(children: [
            hero(190),
            Positioned(
                left: 12,
                top: 12,
                child: Pill(w.done > 0 ? i.tr((miles[w.done - 1] as Map)['n']) : i.t('rmBase'), rc.accent, Colors.white)),
            if (w.prem) const Positioned(right: 12, top: 12, child: Pill('Premium', Colors.white, Color(0xFF5B3FE0))),
          ]),
          glass(Column(children: [
            money(w.sav, color: rc.label),
            const SizedBox(height: 10),
            Row(children: [
              for (var k = 0; k < miles.length; k++)
                Expanded(
                  child: Column(children: [
                    CircleAvatar(
                        radius: 16,
                        backgroundColor: k < w.done ? rc.greenF : rc.fill,
                        child: Text(k < w.done ? '✓' : '🔒', style: const TextStyle(fontSize: 13, color: Colors.white))),
                    const SizedBox(height: 4),
                    Text('${i.tr((miles[k] as Map)['n'])}\n${wl.money(numOf((miles[k] as Map)['a']))}',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: rc.label2)),
                  ]),
                ),
            ]),
            prog(),
            Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${i.t('rmMood${w.mood}')} ', style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
                  TextSpan(text: toNext(), style: TextStyle(color: rc.label2)),
                ]),
                textAlign: TextAlign.center),
          ])),
          dock([btn(i.t('rmSetAside'), () => move(true), pri: true), btn(i.t('rmTakeOut'), () => move(false))]),
          fake,
        ];
      case 'perks':
        final perks = wl.w['perks'] as List;
        final own = (wl.w['own'] as Map?) ?? {};
        page = [
          hdr(i.t('rmPerks')),
          card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.t('rmCard', {'n': wl.cardName(w.card)}), style: TextStyle(color: Colors.white.withValues(alpha: .85))),
            money(w.bal, size: 34),
          ])),
          glass(
              perks.isEmpty
                  ? Text(i.t('noPerk'), style: TextStyle(color: rc.label2))
                  : Column(children: [
                      for (final k0 in perks)
                        () {
                          final k = k0 as Map;
                          final tier = (k['tier'] as num? ?? 0).toInt();
                          final lock = tier > w.card;
                          final o = (own[k['id']] as num?) ?? 0;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(children: [
                              Text('${k['e']}', style: const TextStyle(fontSize: 28)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(i.tr(k['n']), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
                                  Text(
                                      '${wl.money(numOf(k['p']))}${tier > 0 ? ' · ${wl.cardName(tier)}' : ''}${o > 0 ? ' · ${i.t('rmOwned', {'n': o})}' : ''}',
                                      style: TextStyle(fontSize: 13, color: rc.label2)),
                                ]),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: rc.accent, foregroundColor: rc.onAccent),
                                onPressed: lock
                                    ? null
                                    : () {
                                        final st = wl.state(s.lang);
                                        if (st.bal < numOf(k['p'])) {
                                          toast(context, i.t('tooPoor'));
                                          return;
                                        }
                                        final mv = <String, dynamic>{
                                          'id': uid(),
                                          'd': isoDate(DateTime.now()),
                                          'l': i.t('rmPerkBought', {'n': i.tr(k['n'])}),
                                          'a': -numOf(k['p']),
                                          'k': 'p',
                                          'e': k['e']
                                        };
                                        (wl.w['mv'] as List).add(mv);
                                        final ow = (wl.w['own'] ??= <String, dynamic>{}) as Map;
                                        ow[k['id']] = ((ow[k['id']] as num?) ?? 0) + 1;
                                        s.save();
                                        haptic(context);
                                        setState(() => party = true);
                                        toast(context, i.t('bought', {'n': i.tr(k['n'])}), action: i.t('undo'), onAction: () {
                                          (wl.w['mv'] as List).remove(mv);
                                          ow[k['id']] = ((ow[k['id']] as num?) ?? 1) - 1;
                                          s.save();
                                        });
                                      },
                                child: Text(lock ? '🔒 ${wl.cardName(tier)}' : i.t('buy')),
                              ),
                              IconButton(
                                onPressed: () {
                                  final idx = perks.indexOf(k);
                                  perks.removeAt(idx);
                                  s.save();
                                  toast(context, i.tr(k['n']), action: i.t('undo'), onAction: () {
                                    perks.insert(idx, k);
                                    s.save();
                                  });
                                },
                                icon: Icon(Icons.close, color: rc.label3),
                              ),
                            ]),
                          );
                        }(),
                    ])),
          dock([
            btn('+ ${i.t('newPerk')}', () {
              formSheet(context, i.t('newPerk'), [
                ('n', i.t('goalName'), false, i.t('perkPh')),
                ('e', i.t('rmEmoji'), false, '🎁'),
                ('p', i.t('price'), true, '1500'),
                ('tier', '${i.t('rmTierReq')} (0-4)', true, '0'),
              ], (val) {
                final pr = int.tryParse(val['p'] ?? '') ?? 0;
                final ti = (int.tryParse(val['tier'] ?? '') ?? 0).clamp(0, 4);
                final nm = (val['n'] ?? '').trim();
                if (nm.isEmpty || pr <= 0) {
                  toast(context, i.t('badAmount'));
                  return false;
                }
                final e = (val['e'] ?? '').trim();
                perks.add(<String, dynamic>{
                  'id': uid(),
                  'n': nm.length > 30 ? nm.substring(0, 30) : nm,
                  'e': e.isEmpty ? '🎁' : e.characters.take(2).toString(),
                  'p': pr,
                  'tier': ti
                });
                s.save();
                return true;
              });
            }),
          ]),
          fake,
        ];
      case 'txs':
        final h = w.e.where((e) => '${e['d']}'.isNotEmpty).toList()..sort((a, b) => '${b['d']}'.compareTo('${a['d']}'));
        String ic(Map e) => switch (e['k']) {
              'p' => '${e['e'] ?? '🎁'}',
              'g' => '🎒',
              'r' => '📈',
              'w' => '⚡',
              'a' => '🎄',
              'b' => '🏅',
              't' => '💪',
              'c' => '🎯',
              _ => '',
            };
        page = [
          hdr(i.t('rmTx')),
          glass(
              h.isEmpty
                  ? EmptyIl('coins', '', i.t('ilNoTx'))
                  : Column(children: [
                      for (final e in h.take(80))
                        () {
                          final amt = e['k'] == 'g' ? -numOf(e['sv']) : numOf(e['a']);
                          final icon = ic(e);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(children: [
                              SizedBox(
                                  width: 30,
                                  child: icon.isEmpty
                                      ? Container(
                                          width: 14,
                                          height: 14,
                                          decoration: BoxDecoration(color: catColors[e['c']] ?? catColors['other'], shape: BoxShape.circle))
                                      : Text(icon, style: const TextStyle(fontSize: 18))),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${e['l']}', style: TextStyle(fontWeight: FontWeight.w700, color: rc.label)),
                                  Text('${i.dShort('${e['d']}')} ${'${e['d']}'.substring(0, 4)}', style: TextStyle(fontSize: 13, color: rc.label2)),
                                ]),
                              ),
                              Text('${amt >= 0 ? '+' : ''}${wl.money(amt)}',
                                  style: TextStyle(fontWeight: FontWeight.w700, color: amt >= 0 ? rc.green : rc.red)),
                            ]),
                          );
                        }(),
                    ])),
          fake,
        ];
      default:
        final (per, _) = scoreAll(s.sessions);
        final ch = chalWeek(s, isoWeek(DateTime.now()), per);
        page = [
          hdr(null),
          card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            money(w.bal),
            row(Icons.credit_card, i.t('rmChecking'), () => setState(() => v = 'checking')),
          ])),
          glass(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            hero(140),
            const SizedBox(height: 8),
            Center(child: money(w.sav, size: 32, color: rc.label)),
            prog(),
            Text(toNext(), textAlign: TextAlign.center, style: TextStyle(color: rc.label2)),
            row(Icons.lock_outline, i.t('rmSav'), () => setState(() => v = 'savings'), light: true),
          ])),
          glass(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(i.fe('Défis de la semaine', "This week's challenges"), style: TextStyle(fontWeight: FontWeight.w700, color: rc.label))),
              Pill(r'+200 $ ' + i.fe('chacun', 'each'), rc.accent, rc.fill),
            ]),
            for (final r in ch)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                        child: Text('${r.done ? '✓ ' : ''}${chalName(r.c, s.lang)}',
                            style: TextStyle(color: r.done ? rc.green : rc.label, fontWeight: r.done ? FontWeight.w700 : FontWeight.w400))),
                    Text('${i.n(math.min(r.v, numOf(r.c['g'])))}/${i.n(numOf(r.c['g']))}', style: TextStyle(fontSize: 13, color: rc.label2)),
                  ]),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                        value: math.min(1, r.v / numOf(r.c['g'])), minHeight: 6, color: r.done ? rc.greenF : rc.accent, backgroundColor: rc.fill),
                  ),
                ]),
              ),
          ])),
          glass(
            Cell(lead: const Text('🎁', style: TextStyle(fontSize: 24)), title: i.t('rmPerks'), trail: Pill('${(wl.w['perks'] as List).length}', rc.accent, rc.fill), chevron: true, onTap: () => setState(() => v = 'perks')),
            pad: EdgeInsets.zero,
          ),
          glass(
            Cell(
                lead: const Text('🧾', style: TextStyle(fontSize: 24)),
                title: i.t('rmTx'),
                trail: Pill('${w.e.where((e) => '${e['d']}'.isNotEmpty).length}', rc.accent, rc.fill),
                chevron: true,
                onTap: () => setState(() => v = 'txs')),
            pad: EdgeInsets.zero,
          ),
          fake,
        ];
    }
    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: page),
    );
  }

  void _tierInfo(BuildContext context, WalletState w) {
    final s = App.read(context);
    final wl = Wallet(s);
    final i = context.i;
    final miles = wl.w['miles'] as List;
    final cond = [
      i.t('rmBase'),
      i.t('rmInSav', {'a': wl.money(numOf(Content.I.prem['on']))}),
      for (final m in miles.skip(1)) i.t('rmInSav', {'a': wl.money(numOf((m as Map)['a']))}),
    ];
    openSheet(context, (c) {
      return rmTheme(
          c,
          Builder(
              builder: (c) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                    child: Column(children: [
                      SheetBar(i.t('rmCard', {'n': wl.cardName(w.card)}), right: i.t('done'), onRight: () => Navigator.pop(c)),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(i.t('rmCardInfo', {'k': wl.money(numOf(Content.I.prem['keep']))}), style: TextStyle(color: c.rc.label2)),
                      ),
                      Group([
                        for (var k = 0; k < 5; k++)
                          Cell(
                            lead: Container(
                              width: 36,
                              height: 24,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(5),
                                gradient: LinearGradient(colors: [for (final x in Content.I.cardc[k] as List) _c(x as String)]),
                              ),
                            ),
                            title: '${k <= w.card ? '' : '🔒 '}${wl.cardName(k)}',
                            trail: Text(k < cond.length ? cond[k] : '', style: TextStyle(fontSize: 13, color: c.rc.label2)),
                          ),
                      ]),
                    ]),
                  )));
    });
  }
}

/// Carte Ruck Me compacte (accueil).
class WalletCardSmall extends StatelessWidget {
  const WalletCardSmall({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final wl = Wallet(s);
    final w = wl.state(s.lang);
    final cc = [for (final x in Content.I.cardc[w.card] as List) _c(x as String)];
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletPage())),
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(colors: cc, begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Text('Ruck Me', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Text(wl.cardName(w.card), style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 13)),
              ]),
              const SizedBox(height: 10),
              Text(wl.money(w.bal), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700)),
            ]),
          ),
          Opacity(opacity: .25, child: SvgPicture.string(walletLogo(Colors.white, cc[1]), width: 64)),
        ]),
      ),
    );
  }
}

