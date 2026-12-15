import '../domain/models.dart';

const warningLabels = {
  'blur': 'Onscherpte',
  'edges': 'Mogelijk afgesneden kaart',
  'color': 'Controleer gekleurde vlakken',
  'small': 'Te weinig detail',
  'bright': 'Overbelichting',
  'glare': 'Mogelijke reflectie',
  'unknown': 'Kaarttype onzeker',
  'turn': 'Controleer de draaiing',
  'failed': 'Fotocontrole mislukt',
};

Rule? printRule(Json? check) => Rule.builtIn.where((t) => t.key == check?['profile']).firstOrNull;
Rule? suggestion(Sheet card) => printRule(card.paperInfo);
List<String> printFlags(Json? check) => [
  for (final flag in check?['flags'] as List? ?? const [])
    if (warningLabels[flag] != null) warningLabels[flag]!,
];
List<String> photoWarnings(Sheet card) => [
  ...printFlags(card.paperInfo),
  if (card.work.spec.rule.known &&
      suggestion(card) != null &&
      suggestion(card)?.key != card.work.spec.rule.key)
    'Controleer het gekozen kaarttype',
];

/// Same capture times can be two visits to the same album or different cards.
/// Only prompt for adjacent times. Never merge by time or by print layout.
DateTime? captureTime(Photo? photo) {
  final raw = photo?.captured;
  if (raw == null || raw.length < 19) return null;
  final s = raw.substring(0, 10).replaceAll(':', '-') + raw.substring(10, 19);
  final parsed = DateTime.tryParse(s);
  if (parsed == null || parsed.toIso8601String().substring(0, 19) != s.replaceAll(' ', 'T')) {
    return null;
  }
  return parsed;
}

Sheet? possiblePair(Sheet source, List<Sheet> list, Map<String, Photo> photos) {
  if (!source.untouchedPhoto || source.photos.length != 1) return null;
  final time = captureTime(photos[source.work.photo]);
  if (time == null) return null;
  final idx = list.indexOf(source);
  for (int i = idx - 1; i >= 0; i--) {
    final prior = list[i];
    if (prior.visit != source.visit || prior.work.photo == null) continue;
    final other = captureTime(photos[prior.work.photo]);
    if (other == null || time.difference(other).inSeconds.abs() > 30) continue;
    if (suggestion(source) != null &&
        suggestion(prior) != null &&
        suggestion(source) != suggestion(prior)) {
      continue;
    }
    return prior;
  }
  return null;
}
