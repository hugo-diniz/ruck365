import 'dart:async';

import 'core/plan.dart';
import 'ui/plan_ui.dart';
import 'ui/record.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/catalog.dart';
import 'core/content.dart';
import 'core/coros.dart';
import 'core/hooks.dart';
import 'core/i18n.dart';
import 'core/native.dart';
import 'core/store.dart';
import 'core/gps.dart';
import 'core/offline.dart';
import 'ui/hike.dart';
import 'ui/journal.dart';
import 'ui/kit.dart';
import 'ui/more_sheets.dart';
import 'ui/pages.dart';
import 'ui/progress.dart';
import 'ui/ready.dart';
import 'ui/today.dart';
import 'ui/wallet.dart';

final navKey = GlobalKey<NavigatorState>();
final shellKey = GlobalKey<ShellState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Catalog.load();
  await Content.load();
  final store = Store();
  await store.load();
  runApp(App(store: store, child: const RuckApp()));
}

/// Démarrage commun (app Android et aperçu web).
void startServices(Store store) {
  Coros.I.store = store;
  Offline.I.store = store;
  Gps.I.store = store;
  Coros.I.onToast = (m) => messengerKey.currentState == null ? null : toastM(messengerKey.currentState!, m);
  Hooks.I.attach(store);
  Hooks.I.onToast = Coros.I.onToast;
  Coros.I.repair();
  Coros.I.migrate();
  Plan.migrate(store);
  Native.I.events.listen((e) async {
    if (e.$1 == 'resume') {
      await Hooks.I.onResume();
    } else if (e.$1 == 'go') {
      goView('${e.$2}');
    }
  });
}

/// Ouvre un écran par son nom (notifications, widget, liens internes).
void goView(String v) {
  final sh = shellKey.currentState;
  final nav = navKey.currentState;
  if (sh == null || nav == null) return;
  nav.popUntil((r) => r.isFirst);
  // boutons des notifications du plan : plan:open|short|move:<séance>
  if (v.startsWith('plan:')) {
    final ctx = shellKey.currentContext;
    final p = v.split(':');
    if (ctx != null && p.length == 3) planGo(ctx, p[1], p[2]);
    return;
  }
  switch (v) {
    case 'home':
      sh.goName('home');
    case 'log':
      sh.goName('log');
    case 'progress':
      sh.goName('progress');
    case 'rank':
      sh.goName('progress');
    case 'hike':
      sh.goName('hike');
    case 'rec':
      nav.push(MaterialPageRoute(builder: (_) => const Scaffold(body: RecordPage())));
    case 'ready':
      sh.goName('ready');
    case 'advent':
      nav.push(MaterialPageRoute(builder: (_) => const Scaffold(body: AdventView())));
    case 'wallet':
      nav.push(MaterialPageRoute(builder: (_) => const WalletPage()));
    case 'prog':
      nav.push(MaterialPageRoute(builder: (_) => Scaffold(body: Plan(App.read(nav.context)).on ? const PlanView() : const ProgView())));
    case 'report':
      nav.push(MaterialPageRoute(builder: (_) => const Scaffold(body: ReportView())));
    case 'help':
      nav.push(MaterialPageRoute(builder: (_) => const Scaffold(body: HelpView())));
  }
}

class RuckApp extends StatefulWidget {
  const RuckApp({super.key});
  @override
  State<RuckApp> createState() => _RuckAppState();
}

class _RuckAppState extends State<RuckApp> {
  bool started = false;

  ThemeData _theme(bool dark, Color accent) {
    final rc = RC.build(dark, accent);
    final base = ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      fontFamily: 'SpaceGrotesk',
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: dark ? Brightness.dark : Brightness.light,
        primary: accent,
        surface: rc.card,
      ),
      scaffoldBackgroundColor: rc.bg,
      extensions: [rc],
    );
    return base.copyWith(
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: rc.card,
        indicatorColor: rc.fill,
        elevation: 0,
        height: 66,
        iconTheme: WidgetStateProperty.resolveWith(
            (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : rc.label3, size: 26)),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: s.contains(WidgetState.selected) ? accent : rc.label3)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF2C2C2E) : const Color(0xFF1C1C1E),
        contentTextStyle: const TextStyle(fontFamily: 'SpaceGrotesk', color: Colors.white, fontSize: 15),
        actionTextColor: rc.accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    if (!started) {
      started = true;
      startServices(App.read(context));
    }
    final acc = Catalog.I.accents.firstWhere((a) => a.id == s.st['accent'], orElse: () => Catalog.I.accents.first);
    final th = s.st['theme'] as String? ?? 'auto';
    return MaterialApp(
      title: 'Ruck 365',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      scaffoldMessengerKey: messengerKey,
      theme: _theme(false, Color(acc.light)),
      darkTheme: _theme(true, Color(acc.dark)),
      themeMode: th == 'light' ? ThemeMode.light : (th == 'dark' ? ThemeMode.dark : ThemeMode.system),
      locale: Locale(s.lang),
      home: Shell(key: shellKey),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  String view = 'home';

  static ShellState? of(BuildContext c) => c.findAncestorStateOfType<ShellState>();

  /// Le classement (peu utilisé, désactivé par défaut) vit dans Progrès ; la Rando a son onglet.
  List<String> tabs(Store s) => ['home', 'log', if (s.f('hike')) 'hike', 'progress', if (s.mil) 'ready'];

  /// Compatibilité : index d'onglet de la v3.0 (0 accueil, 1 journal, 2 progrès, 3 prêt).
  void go(int i) => goName(const ['home', 'log', 'progress', 'ready'][i]);
  void goName(String v) => setState(() => view = v);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    shellGo = goName;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final s = App.read(context);
    final i = I18n(s.lang);
    if (s.fromV2 && s.sessions.isNotEmpty && mounted) {
      toast(context, i.fe('Bienvenue dans la v3 : tes ${s.sessions.length} séances sont reprises.',
          'Welcome to v3: your ${s.sessions.length} sessions are carried over.'));
      s.save();
    }
    await Hooks.I.widgetActions();
    final go = await native.invokeMethod<String>('initialGo').catchError((_) => null);
    if (go != null && go.isNotEmpty) goView(go);
    // rapport de plantage de la dernière session
    final crash = await Native.I.str('lastCrash');
    if (crash.isNotEmpty && mounted) {
      await crashSheet(context, 'Ruck 365 · ${DateTime.now().toIso8601String()}\n$crash');
    }
    if (!mounted) return;
    if (s.fresh && s.st['onboarded'] != true) {
      await onboarding(context);
    } else if (s.st['onboarded'] != true) {
      s.st['onboarded'] = true;
      s.save();
    }
    Hooks.I.run();
    await Coros.I.pending();
    await Coros.I.check();
    Timer(const Duration(milliseconds: 1500), () => Hooks.I.backup());
    // autorisation des notifications, demandée une fois si des rappels sont actifs
    if (Native.I.available && s.st['notifAsked'] != true && !(await Native.I.flag('notifAllowed'))) {
      s.st['notifAsked'] = true;
      s.save();
      Native.I.call('notifRequest');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final i = context.i;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tb = tabs(s);
    if (!tb.contains(view)) view = 'home';
    final idx = tb.indexOf(view);
    const icons = {
      'home': Icons.schedule_rounded,
      'log': Icons.format_list_bulleted_rounded,
      'progress': Icons.trending_up_rounded,
      'hike': Icons.hiking_rounded,
      'ready': Icons.verified_user_outlined,
    };
    final labels = {'home': i.t('today'), 'log': i.t('journal'), 'progress': i.t('progress'), 'hike': i.fe('Rando', 'Hiking'), 'ready': i.t('ready')};
    Widget page(String v) => switch (v) {
          'home' => const TodayView(),
          'log' => const JournalView(),
          'progress' => const ProgressView(),
          'hike' => const HikeView(),
          _ => const ReadyView(),
        };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: PopScope(
        canPop: view == 'home',
        onPopInvokedWithResult: (did, _) {
          if (!did) goName('home');
        },
        child: Scaffold(
          body: IndexedStack(index: idx, children: [for (final v in tb) page(v)]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: idx,
            onDestinationSelected: (k) {
              haptic(context);
              goName(tb[k]);
            },
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [for (final v in tb) NavigationDestination(icon: Icon(icons[v]), label: labels[v]!)],
          ),
        ),
      ),
    );
  }
}
