/// Briques d'interface communes : couleurs, groupes de cellules, en-têtes, anneau, médailles.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../core/i18n.dart';
import '../core/store.dart';

class RC extends ThemeExtension<RC> {
  final Color bg, card, label, label2, label3, sep, fill, accent, onAccent, red, orange, green, redF, orangeF, greenF;
  const RC({
    required this.bg,
    required this.card,
    required this.label,
    required this.label2,
    required this.label3,
    required this.sep,
    required this.fill,
    required this.accent,
    required this.onAccent,
    required this.red,
    required this.orange,
    required this.green,
    required this.redF,
    required this.orangeF,
    required this.greenF,
  });

  static RC of(BuildContext c) => Theme.of(c).extension<RC>()!;

  static RC build(bool dark, Color accent) => dark
      ? RC(
          bg: const Color(0xFF0B0B0C),
          card: const Color(0xFF1A1A1C),
          label: const Color(0xFFF4F4F5),
          label2: const Color(0xFFB4B4BA),
          label3: const Color(0xFF8A8A8F),
          sep: const Color(0x21FFFFFF),
          fill: accent.withValues(alpha: .13),
          accent: accent,
          onAccent: const Color(0xFF0B0B0C),
          red: const Color(0xFFFF7B73),
          orange: const Color(0xFFFFB340),
          green: const Color(0xFF30D158),
          redF: const Color(0xFFFF453A),
          orangeF: const Color(0xFFFF9F0A),
          greenF: const Color(0xFF30D158))
      : RC(
          bg: const Color(0xFFF2F2F0),
          card: Colors.white,
          label: const Color(0xFF151515),
          label2: const Color(0xFF55555A),
          label3: const Color(0xFF8A8A8F),
          sep: const Color(0x243C3C43),
          fill: accent.withValues(alpha: .07),
          accent: accent,
          onAccent: Colors.white,
          red: const Color(0xFFA30015),
          orange: const Color(0xFFA84B00),
          green: const Color(0xFF1E7B34),
          redF: const Color(0xFFFF3B30),
          orangeF: const Color(0xFFFF9500),
          greenF: const Color(0xFF34C759));

  /// Couleur d'un niveau : rouge sous le minimum, orange au minimum, vert au-delà.
  Color lv(int? l) => l == null ? label2 : (l < 0 ? red : (l == 0 ? orange : green));
  Color lvFill(int? l) => l == null ? label3 : (l < 0 ? redF : (l == 0 ? orangeF : greenF));

  @override
  RC copyWith() => this;
  @override
  RC lerp(RC? other, double t) => other ?? this;
}

const catColors = {
  'cardio': Color(0xFFFF2D55),
  'ruck': Color(0xFFA2845E),
  'upper': Color(0xFFAF52DE),
  'legs': Color(0xFFFF9500),
  'core': Color(0xFF30B0C7),
  'other': Color(0xFF8E8E93),
};

/// Accès rapide au store et aux textes depuis un widget.
class App extends InheritedNotifier<Store> {
  const App({super.key, required Store store, required super.child}) : super(notifier: store);
  static Store of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<App>()!.notifier!;
  static Store read(BuildContext c) => (c.getInheritedWidgetOfExactType<App>())!.notifier!;
}

extension Ctx on BuildContext {
  Store get store => App.of(this);
  I18n get i => I18n(App.of(this).lang);
  RC get rc => RC.of(this);
}

void haptic(BuildContext c) {
  if (App.read(c).st['haptic'] != false) HapticFeedback.lightImpact();
}

/// Page : titre et boutons sur une ligne sous la barre d'état, contenu défilant.
class RPage extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final Widget? leading;
  final List<Widget> children;
  final String? back;
  final Widget? overlay;
  const RPage(
      {super.key, required this.title, this.actions = const [], this.leading, required this.children, this.back, this.overlay});

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final list = SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            if (back != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => Navigator.maybePop(context),
                  style: TextButton.styleFrom(foregroundColor: rc.accent, padding: const EdgeInsets.symmetric(horizontal: 2)),
                  child: Text('‹ $back', style: const TextStyle(fontSize: 17)),
                ),
              ),
            SizedBox(
              height: 56,
              child: Row(children: [
                if (leading != null) leading!,
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: rc.label, height: 1.1)),
                ),
                ...actions,
              ]),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ));
    return ColoredBox(
      color: rc.bg,
      child: overlay == null ? list : Stack(children: [Positioned(top: 0, left: 0, right: 0, height: 300, child: overlay!), list]),
    );
  }
}

/// Ouvre une page plein écran (Avent, Ruck Me, programme, rapport, aide).
Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => Scaffold(body: page)));

class IconBtn extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const IconBtn(this.icon, this.tip, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: tip,
        icon: Icon(icon, size: 27, color: context.rc.accent),
      );
}

class Header extends StatelessWidget {
  final String text;
  const Header(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.rc.label2)),
      );
}

class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.margin = EdgeInsets.zero});
  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(color: context.rc.card, borderRadius: BorderRadius.circular(22)),
        child: child,
      );
}

/// Liste groupée façon réglages : cellules séparées par un filet.
class Group extends StatelessWidget {
  final List<Widget> children;
  const Group(this.children, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final items = <Widget>[];
    for (var k = 0; k < children.length; k++) {
      if (k > 0) items.add(Divider(height: 1, thickness: 1, indent: 16, color: rc.sep));
      items.add(children[k]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(color: rc.card, child: Column(children: items)),
    );
  }
}

class Cell extends StatelessWidget {
  final Widget? lead;
  final String? title;
  final Widget? titleW;
  final String? sub;
  final Widget? trail;
  final bool chevron;
  final VoidCallback? onTap;
  final Color? titleColor;
  const Cell(
      {super.key, this.lead, this.title, this.titleW, this.sub, this.trail, this.chevron = false, this.onTap, this.titleColor});

  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(children: [
            if (lead != null) ...[lead!, const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (titleW != null) titleW!,
                if (title != null)
                  Text(title!,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: titleColor ?? rc.label)),
                if (sub != null && sub!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(sub!, style: TextStyle(fontSize: 15, color: rc.label2, height: 1.3)),
                  ),
              ]),
            ),
            if (trail != null) ...[const SizedBox(width: 10), trail!],
            if (chevron) ...[const SizedBox(width: 6), Icon(Icons.chevron_right, color: rc.label3)],
          ]),
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color fg, bg;
  const Pill(this.text, this.fg, this.bg, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
      );
}

/// Bouton plein (couleur d'accent) ; small = pastille arrondie.
class Btn extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool small;
  const Btn(this.text, this.onTap, {super.key, this.small = false});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: rc.accent,
        foregroundColor: rc.onAccent,
        minimumSize: Size(small ? 0 : double.infinity, small ? 38 : 52),
        padding: EdgeInsets.symmetric(horizontal: small ? 16 : 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(small ? 99 : 14)),
        textStyle: TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w700, fontSize: small ? 15 : 17),
      ),
      child: Text(text),
    );
  }
}

/// Choix exclusif en pastilles (segments).
class Seg<T> extends StatelessWidget {
  final List<(T, String)> opts;
  final T cur;
  final ValueChanged<T> onPick;
  const Seg(this.opts, this.cur, this.onPick, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: rc.fill, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final (v, l) in opts)
          Expanded(
            child: GestureDetector(
              onTap: () {
                haptic(context);
                onPick(v);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: v == cur ? rc.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: v == cur ? [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 4)] : null,
                ),
                child: Text(l,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14, fontWeight: v == cur ? FontWeight.w700 : FontWeight.w500, color: rc.label)),
              ),
            ),
          ),
      ]),
    );
  }
}

class ChipBtn extends StatelessWidget {
  final String text;
  final bool on;
  final VoidCallback onTap;
  const ChipBtn(this.text, this.on, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 8),
      child: Material(
        color: on ? rc.accent : rc.card,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () {
            haptic(context);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(text,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: on ? rc.onAccent : rc.label)),
          ),
        ),
      ),
    );
  }
}

/// Anneau de l'objectif de la semaine.
class Ring extends StatelessWidget {
  final int n, g;
  final String? unit;
  const Ring(this.n, this.g, {super.key, this.unit});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return SizedBox(
      width: 92,
      height: 92,
      child: CustomPaint(
        painter: _RingP(math.min(1, n / math.max(1, g)), rc.fill, rc.greenF),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$n/$g', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: rc.label, height: 1.1)),
            if (unit != null) Text(unit!, style: TextStyle(fontSize: 11, color: rc.label2)),
          ]),
        ),
      ),
    );
  }
}

class _RingP extends CustomPainter {
  final double p;
  final Color bg, fg;
  _RingP(this.p, this.bg, this.fg);
  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2 - 6;
    final o = s.center(Offset.zero);
    final pb = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..color = bg;
    c.drawCircle(o, r, pb);
    if (p > 0) {
      c.drawArc(Rect.fromCircle(center: o, radius: r), -math.pi / 2, 2 * math.pi * p, false,
          pb..color = fg..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_RingP o) => o.p != p || o.fg != fg || o.bg != bg;
}

/// Médaille : couleur de la famille, anneau de progression tant qu'elle n'est pas gagnée.
class Medal extends StatelessWidget {
  final String fam, lab;
  final bool on;
  final double pc;
  const Medal(this.fam, this.lab, this.on, this.pc, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    final c = Color(Catalog.I.bfam[fam] ?? 0xFF8E8E93);
    return SizedBox(
      width: 72,
      height: 84,
      child: CustomPaint(
        painter: _MedalP(c, on, pc, rc),
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Text(lab,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? Colors.white : rc.label3)),
        ),
      ),
    );
  }
}

class _MedalP extends CustomPainter {
  final Color c;
  final bool on;
  final double pc;
  final RC rc;
  _MedalP(this.c, this.on, this.pc, this.rc);
  @override
  void paint(Canvas cv, Size s) {
    final ribbon = Paint()..color = on ? c.withValues(alpha: .85) : rc.fill;
    final l = Path()
      ..moveTo(24, 52)
      ..lineTo(16, 80)
      ..lineTo(28, 74)
      ..lineTo(36, 84)
      ..lineTo(42, 58)
      ..close();
    final r = Path()
      ..moveTo(48, 52)
      ..lineTo(56, 80)
      ..lineTo(44, 74)
      ..lineTo(36, 84)
      ..lineTo(30, 58)
      ..close();
    cv.drawPath(l, ribbon);
    cv.drawPath(r, ribbon);
    const o = Offset(36, 36);
    cv.drawCircle(o, 31, Paint()..color = on ? c : rc.card);
    cv.drawCircle(
        o,
        31,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = on ? Colors.white.withValues(alpha: .35) : rc.sep);
    if (on) {
      cv.drawCircle(
          o,
          24,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white.withValues(alpha: .45));
      cv.drawArc(
          Rect.fromCircle(center: o, radius: 26),
          math.pi * 1.1,
          math.pi * .4,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..color = Colors.white.withValues(alpha: .55));
    } else {
      final st = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5;
      cv.drawCircle(o, 27, st..color = rc.fill);
      if (pc > 0) {
        cv.drawArc(Rect.fromCircle(center: o, radius: 27), -math.pi / 2, 2 * math.pi * pc, false,
            st..color = c.withValues(alpha: .85)..strokeCap = StrokeCap.round);
      }
    }
    // pictogramme simple : une étoile pour les médailles gagnées, un point sinon
    final g = Paint()..color = on ? Colors.white.withValues(alpha: .9) : c.withValues(alpha: .35);
    final star = Path();
    for (var k = 0; k < 10; k++) {
      final rr = k.isEven ? 8.0 : 3.6;
      final a = -math.pi / 2 + k * math.pi / 5;
      final p = Offset(36 + rr * math.cos(a), 27 + rr * math.sin(a));
      if (k == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    star.close();
    cv.drawPath(star, g);
  }

  @override
  bool shouldRepaint(_MedalP o) => o.on != on || o.pc != pc || o.c != c || o.rc != rc;
}

/// Petit message en bas de l'écran, avec action facultative (Annuler).
void toast(BuildContext c, String msg, {String? action, VoidCallback? onAction}) =>
    toastM(ScaffoldMessenger.of(c), msg, action: action, onAction: onAction);

void toastM(ScaffoldMessengerState m, String msg, {String? action, VoidCallback? onAction}) {
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    behavior: SnackBarBehavior.floating,
    action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
  ));
}

/// Feuille modale avec barre Annuler / titre / Enregistrer.
Future<T?> openSheet<T>(BuildContext context, Widget Function(BuildContext) builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.rc.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (c) => App(store: App.read(context), child: builder(c)),
  );
}

class SheetBar extends StatelessWidget {
  final String title;
  final String? left, right;
  final VoidCallback? onLeft, onRight;
  const SheetBar(this.title, {super.key, this.left, this.right, this.onLeft, this.onRight});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return SizedBox(
      height: 48,
      child: Stack(alignment: Alignment.center, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 96),
          child: Text(title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: rc.label)),
        ),
        if (left != null)
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: onLeft,
                  style: TextButton.styleFrom(foregroundColor: rc.accent, padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: Text(left!, style: const TextStyle(fontSize: 17)))),
        if (right != null)
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: onRight,
                  style: TextButton.styleFrom(foregroundColor: rc.accent, padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: Text(right!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)))),
      ]),
    );
  }
}

/// Ligne de saisie "libellé … champ" dans un groupe.
class InCell extends StatelessWidget {
  final String label;
  final Widget field;
  const InCell(this.label, this.field, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 17, color: context.rc.label))),
          const SizedBox(width: 12),
          Flexible(child: field),
        ]),
      );
}

/// Champ texte aligné à droite, sans bordure.
class Field extends StatelessWidget {
  final TextEditingController ctl;
  final String? hint;
  final TextInputType? kb;
  final ValueChanged<String>? onChanged;
  final TextAlign align;
  final int? maxLength;
  const Field(this.ctl,
      {super.key, this.hint, this.kb, this.onChanged, this.align = TextAlign.right, this.maxLength});
  @override
  Widget build(BuildContext context) => TextField(
        controller: ctl,
        keyboardType: kb,
        textAlign: align,
        maxLength: maxLength,
        onChanged: onChanged,
        style: TextStyle(fontSize: 17, color: context.rc.label),
        decoration: InputDecoration(
            hintText: hint,
            border: InputBorder.none,
            isDense: true,
            counterText: '',
            hintStyle: TextStyle(color: context.rc.label3)),
      );
}

/// Illustration vide simple avec un texte.
class Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  const Empty(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
        child: Column(children: [
          Icon(icon, size: 44, color: context.rc.accent.withValues(alpha: .7)),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: context.rc.label2)),
        ]),
      );
}

String stripTags(String s) => s.replaceAll(RegExp(r'<[^>]+>'), '');
