import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/catalog.dart';
import 'core/i18n.dart';
import 'core/store.dart';
import 'ui/journal.dart';
import 'ui/kit.dart';
import 'ui/progress.dart';
import 'ui/ready.dart';
import 'ui/today.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Catalog.load();
  final store = Store();
  await store.load();
  runApp(App(store: store, child: const RuckApp()));
}

class RuckApp extends StatelessWidget {
  const RuckApp({super.key});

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
    final acc = Catalog.I.accents.firstWhere((a) => a.id == s.st['accent'], orElse: () => Catalog.I.accents.first);
    final th = s.st['theme'] as String? ?? 'auto';
    return MaterialApp(
      title: 'Ruck 365',
      debugShowCheckedModeBanner: false,
      theme: _theme(false, Color(acc.light)),
      darkTheme: _theme(true, Color(acc.dark)),
      themeMode: th == 'light' ? ThemeMode.light : (th == 'dark' ? ThemeMode.dark : ThemeMode.system),
      locale: Locale(s.lang),
      home: const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  int tab = 0;

  static ShellState? of(BuildContext c) => c.findAncestorStateOfType<ShellState>();
  void go(int i) => setState(() => tab = i);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = App.read(context);
      if (s.fromV2 && (s.st['sessions'] as List).isNotEmpty && mounted) {
        final i = I18n(s.lang);
        toast(context,
            i.fe('Bienvenue dans la v3 : tes ${s.sessions.length} séances sont reprises.',
                'Welcome to v3: your ${s.sessions.length} sessions are carried over.'));
        s.save();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = context.i;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        body: IndexedStack(index: tab, children: const [TodayView(), JournalView(), ProgressView(), ReadyView()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) {
            haptic(context);
            go(v);
          },
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            NavigationDestination(icon: const Icon(Icons.schedule_rounded), label: i.t('today')),
            NavigationDestination(icon: const Icon(Icons.format_list_bulleted_rounded), label: i.t('journal')),
            NavigationDestination(icon: const Icon(Icons.trending_up_rounded), label: i.t('progress')),
            NavigationDestination(icon: const Icon(Icons.verified_user_outlined), label: i.t('ready')),
          ],
        ),
      ),
    );
  }
}
