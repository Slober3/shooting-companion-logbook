import '../common.dart';

String timeSpan(Duration value) {
  if (value.inMinutes == 0) return '< 1 min';
  final minutes = value.inMinutes % 60;
  if (value.inHours == 0) return '$minutes min';
  return minutes == 0 ? '${value.inHours} u' : '${value.inHours} u $minutes min';
}

String _time(DateTime stamp) =>
    '${stamp.hour.toString().padLeft(2, '0')}:${stamp.minute.toString().padLeft(2, '0')}';

String _period(DateTime start, DateTime? end) {
  if (end == null) return 'Sinds ${_time(start)}';
  final suffix = DateUtils.isSameDay(start, end) ? '' : ' (${fmtDate(end)})';
  return '${_time(start)} – ${_time(end)}$suffix';
}

class VisitTime extends StatelessWidget {
  const VisitTime(this.book, this.visit, {super.key, this.onPetrol = false});

  final Logbook book;
  final Visit visit;
  final bool onPetrol;

  Future<void> edit(BuildContext context) async {
    final result = await showDialog<(DateTime?, DateTime?)>(
      context: context,
      builder: (_) => _TimeDialog(visit),
    );
    if (!context.mounted || result == null) return;
    await protect(context, () async {
      if (!identical(visit, book.data.visits[visit.id])) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      visit.setTimes(result.$1, result.$2);
      await book.saveVisit(visit);
    });
  }

  @override
  Widget build(BuildContext context) {
    final start = visit.startedAt;
    return StreamBuilder(
      stream: !visit.closed && start != null
          ? Stream.periodic(const Duration(seconds: 30), (i) => i)
          : null,
      builder: (context, _) {
        final duration = visit.durationAt(DateTime.now());
        final text = start == null
            ? 'Tijden invullen'
            : [_period(start, visit.endedAt), if (duration != null) timeSpan(duration)].join(' · ');
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => edit(context),
            icon: const Icon(Icons.schedule, size: 19),
            label: Text(text),
            style: TextButton.styleFrom(
              foregroundColor: onPetrol ? mint : null,
              minimumSize: const Size(0, 48),
              padding: EdgeInsets.zero,
            ),
          ),
        );
      },
    );
  }
}

class _TimeDialog extends StatefulWidget {
  const _TimeDialog(this.visit);
  final Visit visit;
  @override
  State<_TimeDialog> createState() => _TimeDialogState();
}

class _TimeDialogState extends State<_TimeDialog> {
  Visit get visit => widget.visit;
  late DateTime? start = visit.startedAt;
  late DateTime? end = visit.endedAt;
  late bool overnight = start != null && end != null && !DateUtils.isSameDay(start, end);
  int fieldKey = 0;
  bool invalidMinutes = false;
  bool get changed => start != visit.startedAt || end != visit.endedAt;

  // Use calendar days, including on nights where local clocks change.
  DateTime onDate(TimeOfDay t, {bool nextDay = false}) {
    final d = visit.date;
    return DateTime(d.year, d.month, d.day + (nextDay ? 1 : 0), t.hour, t.minute);
  }

  Future<void> pick(bool finish) async {
    final value = finish ? end : start;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value ?? start ?? DateTime.now()),
      helpText: finish ? 'Eindtijd' : 'Begintijd',
    );
    if (!mounted || t == null) return;
    setState(() {
      if (!finish) start = onDate(t);
      if (finish || end != null) {
        final to = finish ? t : TimeOfDay.fromDateTime(end!);
        // A time picker has minute precision. Hidden seconds in automatic
        // timestamps must never turn an equal minute into a 24-hour visit.
        start = onDate(TimeOfDay.fromDateTime(start!));
        overnight = onDate(to).isBefore(start!);
        end = onDate(to, nextDay: overnight);
      }
      fieldKey++;
      invalidMinutes = false;
    });
  }

  void minutes(String input) {
    final n = int.tryParse(input);
    setState(() {
      invalidMinutes = input.isNotEmpty && (n == null || n < 1 || n > 100000000);
      if (invalidMinutes) return;
      end = n == null ? null : start!.add(Duration(minutes: n));
      overnight = end != null && !DateUtils.isSameDay(start, end);
    });
  }

  @override
  Widget build(BuildContext context) {
    final duration = !changed && end != null
        ? visit.durationAt(DateTime.now())!
        : end?.difference(start!) ?? Duration.zero;
    final missingEnd = start != null && end == null && visit.closed;
    final invalid = invalidMinutes || missingEnd || duration.isNegative;
    final style = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      scrollable: true,
      title: const Text('Tijden aanpassen'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(fmtDate(visit.date, year: true)),
          smallGap,
          OutlinedButton(
            onPressed: () => pick(false),
            child: Text(start == null ? 'Begin kiezen' : 'Begin · ${_time(start!)}'),
          ),
          smallGap,
          OutlinedButton(
            onPressed: start == null ? null : () => pick(true),
            child: Text(end == null ? 'Einde kiezen' : 'Einde · ${_time(end!)}'),
          ),
          if (start != null) ...[
            if (overnight && end != null)
              Text('Eindigt op ${fmtDate(end!, year: true)}', style: style),
            gap,
            Field(
              'Duur in minuten',
              end == null ? '' : duration.inMinutes.toString(),
              minutes,
              key: ValueKey(fieldKey),
              number: true,
              hint: visit.closed ? null : 'Loopt nog',
            ),
            smallGap,
            if (invalid)
              Text(
                missingEnd ? 'Kies een einde of vul de duur in.' : 'Controleer de duur.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else if (!visit.closed && end != null)
              const Text('Met een eindtijd sluit je de beurt af.')
            else if (!visit.closed)
              const Text('Laat het einde leeg om de tijd te laten doorlopen.'),
            if (visit.pauseDuration > Duration.zero)
              Text(
                'Onderbrekingen (${timeSpan(visit.pauseDuration)}) vervallen bij een wijziging. Vul de nettoduur in.',
                style: style,
              ),
            TextButton(
              onPressed: () => setState(() {
                start = end = null;
                overnight = invalidMinutes = false;
                fieldKey++;
              }),
              child: const Text('Tijden wissen'),
            ),
          ] else
            const Text('Zonder tijden blijft de duur onbekend.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuleren')),
        FilledButton(
          onPressed: !changed || invalid ? null : () => Navigator.pop(context, (start, end)),
          child: const Text('Bewaren'),
        ),
      ],
    );
  }
}
