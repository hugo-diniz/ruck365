/// Illustrations (SVG de la v2), animations des mouvements, mascotte Ruck Me, décor de saison.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/content.dart';
import 'kit.dart';

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

Color _mix(Color a, Color b, double t) => Color.lerp(b, a, t)!;

/// Couleurs des illustrations, calées sur la couleur d'accent.
Map<String, Color> ilColors(BuildContext c) {
  final dark = Theme.of(c).brightness == Brightness.dark;
  final acc = c.rc.accent;
  return {
    'v': acc,
    'vl': _mix(acc, dark ? const Color(0xFF111111) : Colors.white, dark ? .45 : .38),
    'la': _mix(acc, dark ? const Color(0xFF111111) : Colors.white, dark ? .14 : .10),
    'i': dark ? const Color(0xFFEDEDED) : const Color(0xFF1C1414),
    's': dark ? const Color(0xFFC9A27E) : const Color(0xFFF4D3B0),
    'o': const Color(0xFFFF9F0A),
    'w': dark ? const Color(0xFF2A2A2D) : Colors.white,
    'y': const Color(0xFFFFD60A),
    'g': dark ? const Color(0xFF30D158) : const Color(0xFF34C759),
  };
}

String _vars(String svg, Map<String, Color> col) =>
    svg.replaceAllMapped(RegExp(r'var\(--il-([a-z]+)\)'), (m) => _hex(col[m[1]] ?? Colors.grey));

class Illu extends StatelessWidget {
  final String name;
  final double height;
  const Illu(this.name, {super.key, this.height = 130});
  @override
  Widget build(BuildContext context) {
    final body = Content.I.illu[name] as String?;
    if (body == null) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: SvgPicture.string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 160">${_vars(body, ilColors(context))}</svg>'),
    );
  }
}

/// État vide illustré, avec titre et texte.
class EmptyIl extends StatelessWidget {
  final String name, title, text;
  const EmptyIl(this.name, this.title, this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final rc = context.rc;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      child: Column(children: [
        Illu(name),
        if (title.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: rc.label)),
        ],
        if (text.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: rc.label2, height: 1.4)),
        ],
      ]),
    );
  }
}

/* ---------------- animations des mouvements ---------------- */

const _ease = Cubic(.45, 0, .55, 1);

class MoveAnim extends StatefulWidget {
  final String k;
  final double height;
  const MoveAnim(this.k, {super.key, this.height = 160});
  @override
  State<MoveAnim> createState() => _MoveAnimState();
}

class _MoveAnimState extends State<MoveAnim> with SingleTickerProviderStateMixin {
  late final AnimationController ctl;

  Map<String, dynamic>? get m => Content.I.moves[widget.k] as Map<String, dynamic>?;

  @override
  void initState() {
    super.initState();
    final dur = ((m?['dur'] as num?) ?? 2).toDouble();
    ctl = AnimationController(vsync: this, duration: Duration(milliseconds: (dur * 1000).round()))..repeat();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mm = m;
    if (mm == null) return SizedBox(height: widget.height);
    final col = ilColors(context);
    final reduce = MediaQuery.of(context).disableAnimations;
    return SizedBox(
      height: widget.height,
      child: AspectRatio(
        aspectRatio: 1.5,
        child: AnimatedBuilder(
          animation: ctl,
          builder: (c, _) => CustomPaint(
            painter: _MoveP(mm, reduce ? 0 : ctl.value, col,
                DateTime.now().millisecondsSinceEpoch / 1000.0),
          ),
        ),
      ),
    );
  }
}

class _MoveP extends CustomPainter {
  final Map<String, dynamic> m;
  final double t, clock;
  final Map<String, Color> col;
  _MoveP(this.m, this.t, this.col, this.clock);

  Offset _pt(List p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());

  Map<String, Offset> _pose() {
    final poses = m['poses'] as List;
    final n = poses.length;
    final times = (m['times'] as List?)?.map((x) => (x as num).toDouble()).toList() ??
        [for (var i = 0; i < n; i++) i / (n - 1)];
    var seg = 0;
    while (seg < n - 2 && t > times[seg + 1]) {
      seg++;
    }
    final a = poses[seg] as Map, b = poses[seg + 1] as Map;
    final span = times[seg + 1] - times[seg];
    final f = span <= 0 ? 0.0 : _ease.transform(((t - times[seg]) / span).clamp(0.0, 1.0));
    return {for (final k in a.keys) '$k': Offset.lerp(_pt(a[k] as List), _pt(b[k] as List), f)!};
  }

  @override
  void paint(Canvas cv, Size size) {
    final k = size.width / 240;
    cv.save();
    cv.scale(k, k);
    final props = (m['props'] as List?) ?? [];
    Paint fill(String c) => Paint()..color = col[c] ?? Colors.grey;
    if (m['floor'] == true) {
      cv.drawOval(Rect.fromCenter(center: const Offset(120, 142), width: 208, height: 14), fill('la'));
    }
    for (final p in props) {
      final l = p as List;
      switch (l[0]) {
        case 'rect':
          cv.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromLTWH((l[1] as num).toDouble(), (l[2] as num).toDouble(), (l[3] as num).toDouble(), (l[4] as num).toDouble()),
                  const Radius.circular(3)),
              fill(l[5] as String));
        case 'cones':
          for (final x in [34.0, 190.0]) {
            cv.drawPath(Path()..moveTo(x, 140)..lineTo(x + 8, 122)..lineTo(x + 16, 140)..close(), fill('o'));
          }
        case 'water':
          cv.drawRect(const Rect.fromLTWH(0, 120, 240, 40), fill('la'));
          final wp = Path();
          final dx = -30 * math.sin(clock * math.pi).abs();
          for (var x = -30.0; x < 270; x += 30) {
            wp.moveTo(x + dx, 118);
            wp.quadraticBezierTo(x + dx + 7.5, 110, x + dx + 15, 118);
            wp.quadraticBezierTo(x + dx + 22.5, 126, x + dx + 30, 118);
          }
          cv.drawPath(
              wp,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 4
                ..color = col['vl']!);
        case 'speed':
          final o = .2 + .8 * (0.5 + 0.5 * math.cos(clock * 2 * math.pi / .45));
          final sp = Paint()
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = col['vl']!.withValues(alpha: o);
          cv.drawLine(const Offset(40, 70), const Offset(70, 70), sp);
          cv.drawLine(const Offset(30, 90), const Offset(64, 90), sp);
          cv.drawLine(const Offset(44, 110), const Offset(68, 110), sp);
      }
    }
    final q = _pose();
    var shift = 0.0;
    if (m['move'] == true) {
      final ph = (clock % 3) / 3;
      shift = ph < .5 ? -60 + 110 * _ease.transform(ph * 2) : 50 - 110 * _ease.transform((ph - .5) * 2);
    }
    cv.save();
    cv.translate(shift, 0);
    void limb(List<String> ks, String c, double w) {
      final path = Path()..moveTo(q[ks[0]]!.dx, q[ks[0]]!.dy);
      for (final x in ks.skip(1)) {
        path.lineTo(q[x]!.dx, q[x]!.dy);
      }
      cv.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = col[c]!);
    }

    limb(['p', 'k2', 'f2'], 'vl', 9);
    limb(['n', 'e2', 'w2'], 'vl', 7);
    limb(['n', 'p'], 'v', 15);
    limb(['p', 'k1', 'f1'], 'i', 9);
    limb(['n', 'e1', 'w1'], 'v', 7);
    cv.drawCircle(q['h']!, 10, fill('s'));
    cv.restore();
    for (final p in props) {
      final l = p as List;
      if (l[0] == 'pack') {
        cv.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(99, 54, 17, 30), const Radius.circular(6)), fill('o'));
        cv.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(102, 60, 11, 8), const Radius.circular(3)),
            Paint()..color = col['w']!.withValues(alpha: .5));
      }
      if (l[0] == 'timer') {
        final o = Offset((l[1] as num).toDouble(), (l[2] as num).toDouble());
        cv.drawCircle(o, 15, fill('w'));
        cv.drawCircle(
            o,
            15,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..color = col['o']!);
        cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx - 4, o.dy - 22, 8, 5), const Radius.circular(2)), fill('o'));
        final a = (clock % 4) / 4 * 2 * math.pi - math.pi / 2;
        cv.drawLine(
            o,
            o + Offset(math.cos(a) * 9, math.sin(a) * 9),
            Paint()
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..color = col['i']!);
      }
    }
    cv.restore();
  }

  @override
  bool shouldRepaint(_MoveP o) => true;
}

/* ---------------- Ruck Me : logo et mascotte (SVG de la v2) ---------------- */

String walletLogo(Color c, Color ink) => '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 100"><g fill="${_hex(c)}">'
    '<rect x="4" y="30" width="30" height="8" rx="4"/><rect x="12" y="46" width="24" height="8" rx="4"/><rect x="0" y="62" width="34" height="8" rx="4"/></g>'
    '<circle cx="74" cy="50" r="40" fill="${_hex(c)}"/><path d="M60 30h18c9.5 0 15.5 5.2 15.5 13 0 5.6-3.1 9.6-8 11.6L95 70H84l-8.4-14H70v14H60zM70 38.5V48h8c3.6 0 5.6-1.8 5.6-4.8s-2-4.7-5.6-4.7z" fill="${_hex(ink)}"/></svg>';

String mascotSvg(int m) {
  final eyes = m >= 5
      ? '<path d="M82 92l3 7 7 1-5 5 1 7-6-4-6 4 1-7-5-5 7-1z" fill="#FFD60A"/><path d="M118 92l3 7 7 1-5 5 1 7-6-4-6 4 1-7-5-5 7-1z" fill="#FFD60A"/>'
      : '<ellipse cx="86" cy="101" rx="9" ry="${m == 0 ? 7 : 10}" fill="#fff"/><ellipse cx="114" cy="101" rx="9" ry="${m == 0 ? 7 : 10}" fill="#fff"/>'
          '<circle cx="${m == 0 ? 86 : 88}" cy="${m == 0 ? 104 : 102}" r="4.6" fill="#1B1640"/><circle cx="${m == 0 ? 114 : 116}" cy="${m == 0 ? 104 : 102}" r="4.6" fill="#1B1640"/>'
          '<circle cx="89.5" cy="99.5" r="1.6" fill="#fff"/><circle cx="117.5" cy="99.5" r="1.6" fill="#fff"/>';
  const mouths = [
    '<path d="M90 124q10-8 20 0" stroke="#1B1640" stroke-width="3.5" fill="none" stroke-linecap="round"/>',
    '<path d="M91 121h18" stroke="#1B1640" stroke-width="3.5" stroke-linecap="round"/>',
    '<path d="M89 118q11 10 22 0" stroke="#1B1640" stroke-width="3.5" fill="none" stroke-linecap="round"/>',
    '<path d="M87 116q13 14 26 0" stroke="#1B1640" stroke-width="3.5" fill="none" stroke-linecap="round"/>',
    '<path d="M86 114q14 20 28 0z" fill="#1B1640"/><path d="M93 121q7 5 14 0" fill="#F27BB0"/>',
    '<path d="M85 113q15 22 30 0z" fill="#1B1640"/><path d="M92 121q8 6 16 0" fill="#F27BB0"/>',
  ];
  var coins = '';
  if (m >= 3) {
    final y0 = m >= 4 ? 140 : 152;
    coins = '<ellipse cx="160" cy="166" rx="16" ry="5" fill="#C98A12"/><rect x="144" y="$y0" width="32" height="${m >= 4 ? 26 : 14}" fill="#E8A91A"/>';
    for (var i = 0; i < (m >= 4 ? 5 : 3); i++) {
      coins += '<ellipse cx="160" cy="${y0 + i * 6}" rx="16" ry="5" fill="#F7C744" stroke="#C98A12" stroke-width="1.2"/>';
    }
    coins += '<ellipse cx="138" cy="170" rx="12" ry="4" fill="#F7C744" stroke="#C98A12" stroke-width="1.2"/>';
  }
  final spark = m >= 4
      ? '<g fill="#7A3FD6"><path d="M150 40l3 9 9 3-9 3-3 9-3-9-9-3 9-3z"/><path d="M168 66l2 5 5 2-5 2-2 5-2-5-5-2 5-2z"/></g>'
      : '';
  final sweat = m == 0 ? '<path d="M134 82q5 8 0 12q-5-4 0-12z" fill="#8FD3FF"/>' : '';
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">'
      '<defs><linearGradient id="rmsh" x1="0" y1="0" x2="1" y2="0"><stop offset=".6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".18"/></linearGradient></defs>'
      '<ellipse cx="100" cy="182" rx="56" ry="8" fill="#1B1640" fill-opacity=".12"/>'
      '<path d="M78 48q0-24 22-24t22 24" stroke="#3A22B8" stroke-width="9" fill="none" stroke-linecap="round"/>'
      '<rect x="48" y="44" width="104" height="132" rx="40" fill="#6A4BE6"/><rect x="48" y="44" width="104" height="132" rx="40" fill="url(#rmsh)"/>'
      '<path d="M52 86q0-38 48-38t48 38v8q-48 14-96 0z" fill="#8C70F5"/><rect x="92" y="84" width="16" height="12" rx="4" fill="#F7C744"/>'
      '<rect x="68" y="132" width="64" height="34" rx="14" fill="#5536D6"/><path d="M80 140h40" stroke="#7D62EE" stroke-width="4" stroke-linecap="round"/>'
      '<ellipse cx="72" cy="114" rx="7" ry="4.5" fill="#F7A8D8" fill-opacity=".85"/><ellipse cx="128" cy="114" rx="7" ry="4.5" fill="#F7A8D8" fill-opacity=".85"/>'
      '$eyes${mouths[m.clamp(0, 5)]}$sweat$coins$spark</svg>';
}

/// Mascotte qui flotte doucement.
class Mascot extends StatefulWidget {
  final int mood;
  final double size;
  const Mascot(this.mood, {super.key, this.size = 150});
  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat(reverse: true);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (_, child) => Transform.translate(offset: Offset(0, -6 * Curves.easeInOut.transform(c.value)), child: child),
        child: SvgPicture.string(mascotSvg(widget.mood), width: widget.size, height: widget.size),
      );
}

/* ---------------- décor de saison sur l'accueil ---------------- */

String season([DateTime? d]) {
  final m = (d ?? DateTime.now()).month;
  return m == 12 || m <= 2
      ? 'winter'
      : m <= 5
          ? 'spring'
          : m <= 8
              ? 'summer'
              : 'autumn';
}

class SeasonLayer extends StatefulWidget {
  const SeasonLayer({super.key});
  @override
  State<SeasonLayer> createState() => _SeasonLayerState();
}

class _SeasonLayerState extends State<SeasonLayer> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
  final flakes = <List<double>>[];

  @override
  void initState() {
    super.initState();
    var r = 7;
    double rnd() => (r = r * 16807 % 2147483647) / 2147483647;
    for (var i = 0; i < 14; i++) {
      flakes.add([rnd(), 7 + rnd() * 7, rnd() * 12, 9 + rnd() * 9, .35 + rnd() * .5]);
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final se = season();
    if (se == 'summer' || MediaQuery.of(context).disableAnimations) return const SizedBox.shrink();
    final ch = {'winter': Icons.ac_unit_rounded, 'spring': Icons.local_florist_rounded, 'autumn': Icons.eco_rounded}[se]!;
    final col = context.rc.accent.withValues(alpha: .55);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (ctx, bc) => AnimatedBuilder(
          animation: c,
          builder: (_, __) {
            final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
            return Stack(children: [
              for (final f in flakes)
                Positioned(
                  left: f[0] * bc.maxWidth,
                  top: (((t + f[2]) % f[1]) / f[1]) * 260 - 20,
                  child: Opacity(opacity: f[4], child: Icon(ch, size: f[3], color: col)),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

/// Confettis (palier Ruck Me, porte de l'Avent).
class Burst extends StatefulWidget {
  final int n;
  const Burst({super.key, this.n = 36});
  @override
  State<Burst> createState() => _BurstState();
}

class _BurstState extends State<Burst> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();
  final parts = <List<double>>[];
  @override
  void initState() {
    super.initState();
    final r = math.Random();
    for (var i = 0; i < widget.n; i++) {
      final a = r.nextDouble() * math.pi * 2, d = 60 + r.nextDouble() * 80;
      parts.add([math.cos(a) * d, math.sin(a) * d - 30, i.toDouble()]);
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const cols = [Color(0xFFF7C744), Color(0xFFF7C744), Color(0xFF7A3FD6), Colors.white, Color(0xFFF27BB0), Color(0xFFE53935), Color(0xFF43A047)];
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) {
          final k = Curves.easeOut.transform(c.value);
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            for (final p in parts)
              Transform.translate(
                offset: Offset(p[0] * k, p[1] * k + 60 * c.value * c.value),
                child: Opacity(
                  opacity: (1 - c.value).clamp(0, 1),
                  child: Container(width: 7, height: 7, decoration: BoxDecoration(color: cols[p[2].toInt() % cols.length], borderRadius: BorderRadius.circular(2))),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
