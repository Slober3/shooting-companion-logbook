import 'common.dart';
import 'home.dart';
import 'history.dart';
import 'analysis.dart';
import 'spec_fields.dart';
import 'settings.dart';
import 'album.dart';
import '../detection/analysis.dart';
import '../reporting/reports.dart';

class LogApp extends StatelessWidget {
  const LogApp(this.book, {super.key});
  final Logbook book;
  static final _light = logTheme(Brightness.light);
  static final _dark = logTheme(Brightness.dark);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: book,
    builder: (_, _) => MaterialApp(
      title: 'Shooting Companion',
      debugShowCheckedModeBanner: false,
      locale: const Locale('nl'),
      supportedLocales: const [Locale('nl')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _light,
      darkTheme: _dark,
      themeMode: ThemeMode.values.byName(book.prefs['theme'] ?? 'system'),
      home: Shell(book),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell(this.book, {super.key});
  final Logbook book;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int page = 0;
  final history = Filter(), analysis = Filter();
  Logbook get book => widget.book;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ProcessingQueue.of(book).resume();
      if (!mounted || book.prefs['input'] == null) return;
      await protect(context, () async {
        final notes = await Intake(book).resume(
          onImported: ProcessingQueue.of(book).intake,
          duplicate: (_) async =>
              mounted &&
              await confirm(
                context,
                'Dubbele foto',
                'De afbeelding is eerder bewaard. Nog een kaart toevoegen?',
                'Toevoegen',
              ),
        );
        if (mounted && notes.isNotEmpty) message(context, notes.join('\n'));
      });
    });
  }

  void open(int i) {
    if (i == page) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => page = i);
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          ['Logboek', 'Historiek', 'Analyse'][page],
          style: const TextStyle(fontSize: 31, letterSpacing: -1.1, fontWeight: FontWeight.w800),
        ),
      ),
      actions: [
        if (page == 1)
          IconButton(
            tooltip: 'Foto’s uit ZIP toevoegen',
            onPressed: () => showPage(context, AlbumScreen(book)),
            icon: const Icon(Icons.folder_zip_outlined),
          ),
        IconButton(
          tooltip: 'Instellingen',
          onPressed: () => showPage(context, Settings(book)),
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (book.error != null) SaveStatus(book),
          Expanded(
            child: switch (page) {
              0 => Journal(
                book,
                () {
                  history.clear();
                  open(1);
                },
                () {
                  history.clear();
                  history.open = true;
                  open(1);
                },
              ),
              1 => HistoryScreen(book, filter: history),
              _ => AnalysisScreen(book, filter: analysis),
            },
          ),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      onDestinationSelected: open,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.menu_book_outlined),
          selectedIcon: Icon(Icons.menu_book),
          label: 'Logboek',
        ),
        NavigationDestination(icon: Icon(Icons.history), label: 'Historiek'),
        NavigationDestination(icon: Icon(Icons.show_chart), label: 'Analyse'),
      ],
    ),
  );
}
