/// Échange du classement avec les potes à proximité (Bluetooth / Wi-Fi via Nearby Connections),
/// et QR code en secours.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/features.dart';
import '../core/i18n.dart';
import '../core/native.dart';
import '../core/store.dart';
import 'kit.dart';

void openNearby(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Scaffold(body: NearbyPage())));

/// Ajoute ou met à jour un pote à partir de son code ; renvoie son nom.
String addFriendCode(Store s, String code, I18n i) {
  final o = readCode(code, i);
  if (o['id'] == s.me['id']) throw i.t('ownCode');
  (s.st['friends'] as Map)[o['id']] = o;
  s.save();
  return '${o['n']}';
}

class _Peer {
  final String eid;
  String name, s;
  String? friend; // nom lu dans son code une fois reçu
  _Peer(this.eid, this.name, this.s);
}

class NearbyPage extends StatefulWidget {
  const NearbyPage({super.key});
  @override
  State<NearbyPage> createState() => _NearbyPageState();
}

class _NearbyPageState extends State<NearbyPage> with SingleTickerProviderStateMixin {
  late final AnimationController radar = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  StreamSubscription? sub;
  String state = 'starting';
  String? err;
  final peers = <String, _Peer>{};
  final asked = <String>{};

  @override
  void initState() {
    super.initState();
    sub = Native.I.events.listen(_event);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!Native.I.available) {
      setState(() => state = 'noapp');
      return;
    }
    final s = App.read(context);
    setState(() => state = 'starting');
    Native.I.call('nbStart', ['${myObj(s)['n']}', myCode(s)]);
  }

  @override
  void dispose() {
    sub?.cancel();
    radar.dispose();
    Native.I.call('nbStop');
    super.dispose();
  }

  void _event((String, dynamic) e) {
    if (!mounted) return;
    final s = App.read(context);
    final i = I18n(s.lang);
    final fr = s.lang == 'fr';
    switch (e.$1) {
      case 'resume':
        // retour des réglages Bluetooth : on relance
        if (state == 'btoff' || state == 'denied') _start();
      case 'nbState':
        final o = jsonDecode('${e.$2}') as Map;
        setState(() {
          state = '${o['s']}';
          err = o['msg'] as String?;
        });
      case 'nbPeer':
        final o = jsonDecode('${e.$2}') as Map;
        final eid = '${o['eid']}', st = '${o['s']}', nm = '${o['name']}';
        if (st == 'ask') {
          _ask(eid, nm, '${o['x'] ?? ''}');
          return;
        }
        setState(() {
          final p = peers[eid];
          if (st == 'lost') {
            if (p != null && p.s != 'done') peers.remove(eid);
            return;
          }
          if (p == null) {
            peers[eid] = _Peer(eid, nm, st == 'idle' ? 'found' : st);
          } else {
            if (nm.isNotEmpty) p.name = nm;
            // une fois l'échange fait, la déconnexion ne doit pas effacer le ✓
            if (!(p.s == 'done' && (st == 'idle' || st == 'found'))) p.s = st == 'idle' ? 'found' : st;
          }
        });
        if (st == 'rejected') toast(context, fr ? '$nm a refusé l\'échange' : '$nm declined');
        if (st == 'failed') toast(context, fr ? 'Échange avec $nm interrompu, réessaie.' : 'Exchange with $nm failed, try again.');
      case 'nbData':
        final o = jsonDecode('${e.$2}') as Map;
        final eid = '${o['eid']}';
        try {
          final n = addFriendCode(s, '${o['code']}', i);
          setState(() {
            final p = peers[eid] ??= _Peer(eid, n, 'done');
            p.friend = n;
          });
          haptic(context);
          toast(context, fr ? 'Points de $n reçus ✓' : 'Got $n\'s points ✓');
        } catch (x) {
          toast(context, '$x');
        }
    }
  }

  Future<void> _ask(String eid, String name, String digits) async {
    final fr = App.read(context).lang == 'fr';
    if (asked.contains(eid)) return;
    asked.add(eid);
    haptic(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        icon: const Icon(Icons.sync_alt_rounded, size: 34),
        title: Text(fr ? '$name veut échanger vos points' : '$name wants to swap points'),
        content: Text(fr
            ? 'Vous recevrez chacun l\'avancement de l\'autre dans le classement.${digits.isNotEmpty ? '\n\nVérifiez que le même code s\'affiche chez vous deux : $digits' : ''}'
            : 'You will each get the other\'s progress in the ranking.${digits.isNotEmpty ? '\n\nCheck you both see the same code: $digits' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(fr ? 'Refuser' : 'Decline')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(fr ? 'Accepter' : 'Accept')),
        ],
      ),
    );
    asked.remove(eid);
    if (!mounted) return;
    Native.I.call('nbCode', [myCode(App.read(context))]);
    Native.I.call('nbAnswer', [eid, ok == true]);
    if (ok == true) {
      setState(() => (peers[eid] ??= _Peer(eid, name, 'sending')).s = 'sending');
    }
  }

  void _swap(_Peer p) {
    Native.I.call('nbCode', [myCode(App.read(context))]);
    Native.I.call('nbRequest', [p.eid]);
    setState(() => p.s = 'asking');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final rc = context.rc;
    final i = context.i;
    final fr = i.lang == 'fr';
    final top = MediaQuery.of(context).padding.top;
    final me = myObj(s);
    final list = peers.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final open = list.where((p) => p.s == 'found' || p.s == 'rejected' || p.s == 'failed').toList();
    final friends = (s.st['friends'] as Map).values.map((x) => x as Map).toList();
    Map? known(String n) => friends.where((f) => '${f['n']}'.toLowerCase() == n.toLowerCase()).firstOrNull;

    String? banner;
    VoidCallback? fix;
    String? fixL;
    switch (state) {
      case 'noapp':
        banner = fr ? "L'échange à proximité marche dans l'app Android. Ici, utilise le QR code." : 'Nearby exchange works in the Android app. Use the QR code here.';
      case 'btoff':
        banner = fr ? 'Allume le Bluetooth pour trouver tes potes à proximité.' : 'Turn on Bluetooth to find nearby friends.';
        fix = () => Native.I.call('nbBluetooth');
        fixL = fr ? 'Allumer le Bluetooth' : 'Turn on Bluetooth';
      case 'denied':
        banner = fr
            ? "Autorise « Appareils à proximité » pour échanger sans internet."
            : 'Allow “Nearby devices” to swap without internet.';
        fix = _start;
        fixL = fr ? 'Autoriser' : 'Allow';
      case 'nobt':
        banner = fr ? "Ce téléphone n'a pas de Bluetooth : utilise le QR code." : 'This phone has no Bluetooth: use the QR code.';
      case 'error':
        banner = fr
            ? "L'échange à proximité ne démarre pas (services Google absents ou à jour ?). Utilise le QR code.${err != null ? '\n($err)' : ''}"
            : 'Nearby exchange cannot start (Google services missing?). Use the QR code.${err != null ? '\n($err)' : ''}';
    }
    final searching = state == 'searching' || state == 'starting';

    return ColoredBox(
      color: rc.bg,
      child: ListView(padding: EdgeInsets.fromLTRB(16, top + 8, 16, 30), children: [
        Row(children: [
          IconButton(onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_back_rounded, color: rc.label)),
          Expanded(
            child: Text(fr ? 'Potes à proximité' : 'Nearby friends',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label)),
          ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 210,
          child: AnimatedBuilder(
            animation: radar,
            builder: (c, _) => CustomPaint(
              painter: _RadarP(searching ? radar.value : -1, rc.accent),
              child: Center(
                child: Container(
                  width: 74,
                  height: 74,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: rc.accent, shape: BoxShape.circle, border: Border.all(color: rc.bg, width: 4)),
                  child: Text(_ini('${me['n']}'), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: rc.onAccent)),
                ),
              ),
            ),
          ),
        ),
        Text(
            banner ??
                (list.isEmpty
                    ? (fr
                        ? 'Recherche… Demande à ton pote d\'ouvrir Progrès › Classement › Échanger à proximité.'
                        : 'Searching… Ask your friend to open Progress › Ranking › Swap nearby.')
                    : (fr ? 'Touche un pote pour échanger vos points.' : 'Tap a friend to swap your points.')),
            textAlign: TextAlign.center,
            style: TextStyle(color: banner != null ? rc.label : rc.label2, fontSize: 15)),
        if (fix != null) ...[
          const SizedBox(height: 12),
          Btn(fixL!, fix),
        ],
        const SizedBox(height: 14),
        if (list.isNotEmpty)
          Group([
            for (final p in list)
              Cell(
                lead: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: rc.fill, shape: BoxShape.circle),
                  child: Text(_ini(p.name), style: TextStyle(fontWeight: FontWeight.w800, color: rc.accent)),
                ),
                title: p.name,
                sub: switch (p.s) {
                  'asking' => fr ? 'En attente de son accord…' : 'Waiting for them to accept…',
                  'sending' => fr ? 'Échange en cours…' : 'Swapping…',
                  'done' => fr ? 'Points échangés ✓' : 'Points swapped ✓',
                  'rejected' => fr ? 'A refusé' : 'Declined',
                  'failed' => fr ? 'Échec, réessaie' : 'Failed, try again',
                  _ => known(p.name) != null
                      ? (fr ? 'Dans ton classement · code du ${i.dShort('${known(p.name)!['u']}')}' : 'In your ranking · code from ${i.dShort('${known(p.name)!['u']}')}')
                      : (fr ? 'Pas encore dans ton classement' : 'Not in your ranking yet'),
                },
                trail: switch (p.s) {
                  'asking' || 'sending' => SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: rc.accent)),
                  'done' => const Icon(Icons.check_circle_rounded, color: Color(0xFF34C759)),
                  _ => FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: rc.accent, visualDensity: VisualDensity.compact),
                      onPressed: () => _swap(p),
                      child: Text(fr ? 'Échanger' : 'Swap')),
                },
              ),
          ]),
        if (open.length >= 2) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), foregroundColor: rc.accent),
            onPressed: () {
              for (final p in open) {
                _swap(p);
              }
            },
            icon: const Icon(Icons.groups_rounded),
            label: Text(fr ? 'Échanger avec tous (${open.length})' : 'Swap with everyone (${open.length})'),
          ),
        ],
        Header(fr ? 'Sans Bluetooth' : 'Without Bluetooth'),
        Group([
          Cell(
            lead: Icon(Icons.qr_code_2_rounded, color: rc.accent),
            title: fr ? 'Montrer mon QR code' : 'Show my QR code',
            sub: fr ? 'Ton pote le scanne depuis son app' : 'Your friend scans it from their app',
            chevron: true,
            onTap: () => showMyQr(context),
          ),
          Cell(
            lead: Icon(Icons.qr_code_scanner_rounded, color: rc.accent),
            title: fr ? 'Scanner le QR code d\'un pote' : 'Scan a friend\'s QR code',
            chevron: true,
            onTap: () => scanFriendQr(context),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
              fr
                  ? 'Rien ne passe par internet : vos téléphones se parlent directement (Bluetooth et Wi-Fi). Seuls ton pseudo et tes totaux (km, pompes, tractions, série, badges) sont envoyés.'
                  : 'Nothing goes through the internet: your phones talk directly (Bluetooth and Wi-Fi). Only your nickname and totals are sent.',
              style: TextStyle(fontSize: 13, color: rc.label3)),
        ),
      ]),
    );
  }
}

String _ini(String n) {
  final t = n.trim();
  return t.isEmpty ? '?' : String.fromCharCodes(t.runes.take(1)).toUpperCase();
}

class _RadarP extends CustomPainter {
  final double t;
  final Color c;
  _RadarP(this.t, this.c);
  @override
  void paint(Canvas cv, Size s) {
    final o = s.center(Offset.zero);
    final r = math.min(s.width, s.height) / 2;
    for (var k = 1; k <= 3; k++) {
      cv.drawCircle(o, r * k / 3, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = c.withValues(alpha: .15));
    }
    if (t < 0) return;
    for (var k = 0; k < 3; k++) {
      final f = (t + k / 3) % 1;
      cv.drawCircle(o, 38 + (r - 38) * f, Paint()..color = c.withValues(alpha: .22 * (1 - f)));
    }
  }

  @override
  bool shouldRepaint(_RadarP o) => o.t != t;
}

/* ---------------- QR code ---------------- */

void showMyQr(BuildContext context) {
  final s = App.read(context);
  final fr = s.lang == 'fr';
  final code = myCode(s);
  openSheet(context, (c) {
    final rc = c.rc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetBar(fr ? 'Mon QR code' : 'My QR code', right: fr ? 'OK' : 'Done', onRight: () => Navigator.pop(c)),
        const SizedBox(height: 10),
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: QrImageView(data: code, version: QrVersions.auto, size: 250, backgroundColor: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        Text(
            fr
                ? 'Ton pote ouvre Progrès › Classement › Échanger à proximité › Scanner. Scanne ensuite le sien pour avoir ses points.'
                : 'Your friend opens Progress › Ranking › Swap nearby › Scan. Then scan theirs to get their points.',
            textAlign: TextAlign.center,
            style: TextStyle(color: rc.label2)),
        const SizedBox(height: 12),
        Btn(fr ? 'Scanner le sien' : 'Scan theirs', () {
          Navigator.pop(c);
          scanFriendQr(context);
        }),
      ]),
    );
  });
}

Future<void> scanFriendQr(BuildContext context) async {
  final s = App.read(context);
  final i = I18n(s.lang);
  final fr = s.lang == 'fr';
  final m = ScaffoldMessenger.of(context);
  if (!Native.I.available) {
    toastM(m, i.t('cxAppOnly'));
    return;
  }
  final done = Completer<(String, String)>();
  final sub = Native.I.events.listen((e) {
    if ((e.$1 == 'qrScan' || e.$1 == 'qrErr') && !done.isCompleted) done.complete((e.$1, '${e.$2 ?? ''}'));
  });
  Native.I.call('scanQr');
  final (k, v) = await done.future.timeout(const Duration(minutes: 3), onTimeout: () => ('qrScan', ''));
  await sub.cancel();
  if (k == 'qrErr') {
    toastM(m, fr ? 'Scanner indisponible ($v). Mets à jour les services Google Play.' : 'Scanner unavailable ($v).');
    return;
  }
  if (v.isEmpty) return;
  try {
    final n = addFriendCode(s, v, i);
    toastM(m, fr ? 'Points de $n ajoutés ✓' : '$n\'s points added ✓');
  } catch (e) {
    toastM(m, '$e');
  }
}
