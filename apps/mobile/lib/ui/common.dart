import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../domain/models.dart';
import '../data/logbook.dart';
import '../media/photos.dart';

export 'package:material_ui/material_ui.dart';

export '../domain/models.dart';
export '../data/logbook.dart';
export '../media/photos.dart';

const petrol = Color(0xff00564e);
const mint = Color(0xffbcf4dc);
const ink = Color(0xff102f2c);
const ochre = Color(0xffffca75);
const cardRadius = BorderRadius.all(Radius.circular(22));
const pad = EdgeInsets.fromLTRB(18, 12, 18, 24);

extension MarkDisplay on Mark {
  // Sighters and repeat marks must never renumber the printed BR50 grid.
  // The internal identity of a point remains independent of its display label.
  String badge(Rule rule, int index) {
    if (!rule.isBr) return '${index + 1}';
    return rule.target?.bullById(bull)?.label ?? '?';
  }

  String caption(Rule rule, int index) {
    final label = badge(rule, index);
    if (!rule.isBr) return '${miss ? 'Misser' : 'Markering'} $label';
    if (label == '?') return 'Vak onbekend';
    if (reason == 'Proefroos') return label;
    return 'Vak $label${miss ? ' · Misser' : ''}';
  }
}

const gap = SizedBox(height: 14);
const smallGap = SizedBox(height: 8);
const scoreStyle = TextStyle(
  fontSize: 35,
  fontWeight: FontWeight.w800,
  letterSpacing: -1.3,
  fontFeatures: [FontFeature.tabularFigures()],
);
const heading = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.45);
const eyebrow = TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.55);

ThemeData logTheme(Brightness brightness) {
  final night = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: petrol, brightness: brightness).copyWith(
    primary: night ? mint : petrol,
    onPrimary: night ? ink : Colors.white,
    primaryContainer: night ? const Color(0xff17473d) : const Color(0xffd5f3e7),
    secondaryContainer: night ? const Color(0xff235548) : const Color(0xffc7efdf),
    onSecondaryContainer: night ? mint : petrol,
    surface: night ? const Color(0xff162725) : Colors.white,
    onSurface: night ? const Color(0xffedf6f1) : ink,
    onSurfaceVariant: night ? const Color(0xffb7cdc7) : const Color(0xff506862),
    outlineVariant: night ? const Color(0xff37524e) : const Color(0xffdce7e2),
  );
  final bg = night ? const Color(0xff0d1b19) : const Color(0xfff4f7f3);
  const corners = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(15)));
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    expansionTileTheme: const ExpansionTileThemeData(shape: Border(), collapsedShape: Border()),
    splashFactory: InkSparkle.splashFactory,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    textTheme: base.textTheme.copyWith(
      bodyMedium: base.textTheme.bodyMedium!.copyWith(fontSize: 16),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: heading.copyWith(color: scheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: corners,
        minimumSize: const Size(0, 54),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: corners,
        minimumSize: const Size(0, 50),
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      elevation: 0,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(color: scheme.onSurface, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    dividerColor: scheme.outlineVariant,
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 10),
      minVerticalPadding: 9,
    ),
  );
}

String fmtDate(DateTime d, {bool year = false}) =>
    DateFormat(year ? 'd MMM yyyy' : 'd MMM', 'nl').format(d);
String monthTitle(DateTime d) {
  final s = DateFormat('MMMM yyyy', 'nl').format(d);
  return s[0].toUpperCase() + s.substring(1);
}

String fullDate(DateTime d) {
  final s = DateFormat('EEEE d MMMM', 'nl').format(d);
  return s[0].toUpperCase() + s.substring(1);
}

String plural(int n, [String one = 'kaart', String many = 'kaarten']) =>
    '$n ${n == 1 ? one : many}';
String pct(double d) => '${d.toStringAsFixed(1).replaceFirst('.', ',')}%';

Future<T?> showPage<T>(BuildContext context, Widget screen) {
  // An undo action belongs to the previous screen, never to the next card.
  ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  return Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));
}
void message(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> protect(BuildContext context, Future<void> Function() task) async {
  try {
    await task();
  } catch (e) {
    if (context.mounted) message(context, readableError(e));
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String content,
  String button, {
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuleren')),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(button),
          ),
        ],
      ),
    ) ??
    false;

Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  bool secret = false,
  bool number = false,
  String? hint,
  bool repeat = false,
}) async {
  var value = initial, again = '', hide = secret;
  String? error;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hint != null) ...[Text(hint), gap],
            TextFormField(
              autofocus: true,
              obscureText: hide,
              initialValue: initial,
              keyboardType: number ? TextInputType.number : null,
              inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
              autocorrect: !secret && !number,
              enableSuggestions: !secret && !number,
              decoration: InputDecoration(
                labelText: secret
                    ? 'Wachtwoord'
                    : number
                    ? 'Aantal'
                    : 'Naam',
                suffixIcon: secret
                    ? IconButton(
                        tooltip: hide ? 'Tonen' : 'Verbergen',
                        icon: Icon(
                          hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => refresh(() => hide = !hide),
                      )
                    : null,
              ),
              onChanged: (v) => value = v,
            ),
            if (repeat) ...[
              gap,
              TextFormField(
                obscureText: hide,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'Herhaal wachtwoord'),
                onChanged: (v) => again = v,
              ),
            ],
            if (error != null)
              Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuleren')),
          FilledButton(
            onPressed: () {
              if (value.trim().isEmpty || repeat && (value.length < 10 || value != again)) {
                refresh(
                  () => error = repeat
                      ? 'Gebruik minstens 10 tekens en vul tweemaal hetzelfde wachtwoord in.'
                      : 'Vul een waarde in.',
                );
                return;
              }
              Navigator.pop(ctx, secret ? value : value.trim());
            },
            child: const Text('Verder'),
          ),
        ],
      ),
    ),
  );
}

Future<T?> menu<T>(BuildContext context, String title, List<(T, String, IconData)> entries) =>
    showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(title, style: heading),
            smallGap,
            for (final entry in entries)
              ListTile(
                leading: Icon(entry.$3),
                title: Text(entry.$2),
                onTap: () => Navigator.pop(ctx, entry.$1),
              ),
          ],
        ),
      ),
    );

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.color, this.inset = 16, this.tap});
  final Widget child;
  final Color? color;
  final double inset;
  final VoidCallback? tap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: color ?? colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: cardRadius),
      child: InkWell(
        onTap: tap,
        child: Padding(padding: EdgeInsets.all(inset), child: child),
      ),
    );
  }
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.warn = false, this.action, this.label, this.icon});
  final String text;
  final bool warn;
  final VoidCallback? action;
  final String? label;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: warn
            ? c.brightness == Brightness.light
                  ? const Color(0xffffefd3)
                  : const Color(0xff543e16)
            : c.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? (warn ? Icons.error_outline : Icons.info_outline), size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: const TextStyle(fontSize: 15, height: 1.35)),
                if (action != null)
                  TextButton(onPressed: action, child: Text(label ?? 'Opnieuw proberen')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ActionBar extends StatelessWidget {
  const ActionBar({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class Pair extends StatelessWidget {
  const Pair(this.first, this.second, {super.key, this.breakAt = 300});
  final Widget first, second;
  final double breakAt;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, b) => b.maxWidth < breakAt * MediaQuery.textScalerOf(c).scale(1)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, smallGap, second],
          )
        : Row(
            children: [
              Expanded(child: first),
              const SizedBox(width: 10),
              Expanded(child: second),
            ],
          ),
  );
}

class Field extends StatelessWidget {
  const Field(
    this.label,
    this.value,
    this.change, {
    super.key,
    this.number = false,
    this.decimal = false,
    this.lines = 1,
    this.hint,
    this.enabled = true,
    this.icon,
  });
  final String label, value;
  final String? hint;
  final IconData? icon;
  final int lines;
  final bool number, decimal, enabled;
  final ValueChanged<String> change;
  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: value,
    onChanged: change,
    maxLines: lines,
    enabled: enabled,
    keyboardType: number || decimal
        ? TextInputType.numberWithOptions(decimal: decimal)
        : lines > 1
        ? TextInputType.multiline
        : TextInputType.text,
    textInputAction: lines > 1 ? TextInputAction.newline : TextInputAction.next,
    inputFormatters: number
        ? [FilteringTextInputFormatter.digitsOnly]
        : decimal
        ? [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))]
        : null,
    style: number ? const TextStyle(fontSize: 23, fontWeight: FontWeight.w700) : null,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon != null ? Icon(icon) : null,
    ),
  );
}

class Thumbnail extends StatefulWidget {
  const Thumbnail(this.book, this.hash, {super.key, this.size = 62, this.turns = 0});
  final int turns;
  final Logbook book;
  final String? hash;
  final double size;
  @override
  State<Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<Thumbnail> {
  late Future<File>? image;
  Inventory? inventory;
  void refresh() {
    inventory = widget.book.data;
    final id = widget.hash;
    image = id == null ? null : PhotoStore(widget.book).prepare(id, normalized: false);
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void didUpdateWidget(Thumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hash != oldWidget.hash || inventory != widget.book.data) refresh();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.hash, size = widget.size, turns = widget.turns;
    Widget fallback(IconData icon) => ColoredBox(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Center(child: Icon(icon, color: Theme.of(context).colorScheme.primary)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: SizedBox.square(
        dimension: size,
        child: id == null
            ? fallback(Icons.receipt_long_outlined)
            : FutureBuilder<File>(
                key: ValueKey(id),
                future: image,
                builder: (c, s) {
                  if (s.hasError) return fallback(Icons.broken_image_outlined);
                  if (!s.hasData) return fallback(Icons.image_outlined);
                  return ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: RotatedBox(
                      quarterTurns: turns,
                      child: Image.file(
                        s.data!,
                        fit: size > 72 ? BoxFit.contain : BoxFit.cover,
                        cacheWidth: 320,
                        errorBuilder: (_, _, _) => fallback(Icons.broken_image_outlined),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class StatusLine extends StatelessWidget {
  const StatusLine(this.card, {super.key});
  final Sheet card;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final warn = card.work.unresolved || card.work.status == PhotoState.blocked;
    final color = warn
        ? c.brightness == Brightness.dark
              ? ochre
              : const Color(0xff8a4c00)
        : card.open
        ? c.brightness == Brightness.dark
              ? const Color(0xffa4d5ff)
              : const Color(0xff185783)
        : c.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          card.filed
              ? Icons.photo_outlined
              : warn
              ? Icons.help_outline
              : card.open
              ? Icons.schedule
              : Icons.check_circle_outline,
          size: 17,
          color: color,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            card.label,
            style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
