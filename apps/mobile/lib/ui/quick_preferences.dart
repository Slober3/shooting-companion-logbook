import 'package:flutter/services.dart';

import 'common.dart';

class DistanceInput extends StatefulWidget {
  const DistanceInput(this.initial, this.write, {super.key});
  final String initial;
  final ValueChanged<String> write;
  @override
  State<DistanceInput> createState() => _DistanceInputState();
}

class _DistanceInputState extends State<DistanceInput> {
  late final text = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DistanceInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial != oldWidget.initial && text.text != widget.initial) {
      text.text = widget.initial;
    }
  }

  void setDistance(String value) {
    text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    widget.write(value);
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: text,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
      LengthLimitingTextInputFormatter(9),
    ],
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: widget.write,
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: 'Afstand',
      hintText: 'Optioneel',
      suffixText: 'm',
      suffixIcon: PopupMenuButton<String>(
        tooltip: 'Kies afstand',
        icon: const Icon(Icons.expand_more),
        position: PopupMenuPosition.under,
        onSelected: setDistance,
        itemBuilder: (_) => [
          for (final m in ['15', '25', '50', '10', '100', '300'])
            PopupMenuItem(value: m, child: Text('$m m')),
          const PopupMenuItem(value: '', child: Text('Leeg laten')),
        ],
      ),
    ),
  );
}

class InlinePreferences extends StatelessWidget {
  const InlinePreferences(this.book, {super.key});
  final Logbook book;
  @override
  Widget build(BuildContext context) {
    if (book.prefs['quick'] != null) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => editPreferences(context, book),
              icon: const Icon(Icons.tune, size: 19),
              label: const Text('Standaardkaart en afstand'),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Overslaan',
          onPressed: () => protect(context, () => book.setPref('quick', <String, dynamic>{})),
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    );
  }
}

Future<void> editPreferences(BuildContext context, Logbook book) async {
  var distance = book.preferredDistance, rule = book.preferredRule;
  String? error;
  bool busy = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Mijn standaardkeuzes', style: heading),
              smallGap,
              const Text('Voor nieuwe beurten. Je kunt beide keuzes per kaart wijzigen.'),
              gap,
              DropdownButtonFormField<String>(
                initialValue: rule?.key ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Kaart voor Aanduiden'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Automatisch', overflow: TextOverflow.ellipsis),
                  ),
                  for (final r in Rule.builtIn)
                    DropdownMenuItem(
                      value: r.key,
                      child: Text(r.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (key) =>
                    refresh(() => rule = Rule.builtIn.where((r) => r.key == key).firstOrNull),
              ),
              smallGap,
              if (rule == null)
                Text(
                  book.prefs['recent'] == false
                      ? 'Begin met ISSF Precision.'
                      : 'Laatst aangeduide kaart. De eerste keer ISSF Precision.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              gap,
              DistanceInput(
                distance,
                (v) => refresh(() {
                  distance = v;
                  error = null;
                }),
              ),
              if (error != null)
                Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              smallGap,
              Wrap(
                spacing: 8,
                children: [
                  for (final value in ['15', '25', '50'])
                    ChoiceChip(
                      label: Text('$value m'),
                      selected: distance == value,
                      showCheckmark: false,
                      onSelected: (on) => refresh(() {
                        distance = on ? value : '';
                        error = null;
                      }),
                    ),
                ],
              ),
              gap,
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (distance.isNotEmpty && Spec(distance: distance).meters == null) {
                          refresh(
                            () => error = 'Vul een positieve afstand in of laat het veld leeg.',
                          );
                          return;
                        }
                        refresh(() => busy = true);
                        try {
                          await book.setPref('quick', {'rule': rule?.key, 'distance': distance});
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (ctx.mounted) {
                            refresh(() {
                              busy = false;
                              error = readableError(e);
                            });
                          }
                        }
                      },
                child: const Text('Bewaren'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuleren')),
            ],
          ),
        ),
      ),
    ),
  );
}
