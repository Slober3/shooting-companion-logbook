import 'dart:convert';

import 'package:shooting_companion_domain/domain.dart';
import 'package:shooting_companion_target_profiles/target_profiles.dart';

typedef Json = Map<String, dynamic>;
Json object(Object? value) => (value as Map).cast<String, dynamic>();
Json cloneJson(Json value) => object(jsonDecode(jsonEncode(value)));
List<T> rows<T>(Object? raw, T Function(Json) read) => [
  for (final item in raw as List? ?? const []) read(object(item)),
];

/// Static editions. Saved cards keep a full snapshot on disk even when the
/// running app ships new rules. Only explicit allow-listed profiles use vision.
class Rule {
  final String key, name, edition, source;
  final TargetProfile? target;
  final double? gauge;
  const Rule(this.key, this.name, this.edition, this.source, this.target, this.gauge);
  static const unknown = Rule('', 'Onbekend', '', '', null, null);
  static const _paper = 'https://www.issf-sports.org/rules/amendments-and-interpretation';
  static Rule _issf(String key, String name, TargetProfile t, String section) {
    final edition = 'ISSF 2025 · 10/2026 §$section · papier §1.4.3';
    return Rule(
      key,
      name,
      edition,
      _paper,
      TargetProfile.fromJson({...t.toJson(), 'profileVersion': 3, 'rulesEdition': edition}),
      5.60,
    );
  }

  static final precision = _issf(
    'precision',
    'ISSF Precision',
    IssfTargetProfiles.precision25m50m,
    '6.3.4.5',
  );
  static final rapid = _issf(
    'rapid',
    'ISSF Rapid Fire',
    IssfTargetProfiles.rapidFire25m,
    '6.3.4.4',
  );
  static final br50 = Rule(
    'br50',
    'WRABF BR50',
    'WRABF v4.4 · lokaal zonder strafpunten',
    'https://www.wrabf.com/WRABF%20Rules.htm',
    TargetProfile.fromJson({
      ...WrabfTargetProfiles.rimfire50mBr50.toJson(),
      'profileVersion': 3,
      'rulesEdition': 'WRABF v4.4 · 50 m · laagste per vak · geen strafpunten',
    }),
    .224 * 25.4,
  );
  static final builtIn = [precision, rapid, br50];
  static Rule custom(String name) => Rule(
    'eigen/${name.trim().toLowerCase()}',
    name.trim(),
    'Eigen scorekaart v1',
    'Handmatig',
    null,
    null,
  );
  bool get isBr => key == 'br50';
  bool get known => key.isNotEmpty;
  bool get supported =>
      target != null &&
      gauge != null &&
      builtIn.any(
        (rule) =>
            rule.key == key &&
            rule.version == version &&
            rule.source == source &&
            rule.target!.toJsonString() == target!.toJsonString(),
      );
  String get version => '${target?.versionedId ?? key}|$edition|$gauge';
  Json json() => {
    'key': key,
    'name': name,
    'edition': edition,
    'source': source,
    'target': target?.toJson(),
    'gauge': gauge,
  };
  factory Rule.read(Json j) {
    final r = Rule(
      j['key'],
      j['name'],
      j['edition'],
      j['source'],
      j['target'] == null ? null : TargetProfile.fromJson(object(j['target'])),
      (j['gauge'] as num?)?.toDouble(),
    );
    r.target?.validateRuntime().requireValid();
    for (final item in [...builtIn, unknown]) {
      if (r.version == item.version &&
          r.name == item.name &&
          r.source == item.source &&
          r.key == item.key &&
          r.target?.toJsonString() == item.target?.toJsonString()) {
        return item;
      }
    }
    return r;
  }
}

/// Optional fields keep their input string while a user is typing.
class Spec {
  static const mixed = 'Gemengd / onbekend';
  Rule rule;
  String discipline, distance, measure, expected;
  Spec({
    this.rule = Rule.unknown,
    this.discipline = '',
    this.distance = '',
    this.measure = '',
    this.expected = '',
  });
  Spec copy() => Spec(
    rule: rule,
    discipline: discipline,
    distance: distance,
    measure: measure,
    expected: expected,
  );
  double? get meters {
    final n = double.tryParse(distance.trim().replaceAll(',', '.'));
    return n != null && n.isFinite && n > 0 ? n : null;
  }

  int? get count {
    final n = int.tryParse(expected.trim());
    return n != null && n > 0 ? n : null;
  }

  bool get measurable => rule.supported;
  bool get centreOnly => measure != '.22 LR';
  String get scoringLabel => centreOnly ? 'Middelpunt' : 'Lijncontact · .22 LR';
  // This is a separate local paper rule. No diameter is inferred from a photo.
  static final _centreRules = Expando<TargetProfile>();
  TargetProfile? get scoringTarget {
    final target = rule.target;
    if (target == null || !centreOnly) return target;
    return _centreRules[target] ??= TargetProfile.fromJson({
      ...target.toJson(),
      'lineBreakingRule': LineBreakingRule.centerOnly.name,
      'rulesEdition': 'Lokaal · middelpunt v1 · ${rule.edition}',
    });
  }

  String get title => [rule.name, if (meters != null) '${formatNumber(meters!)} m'].join(' · ');
  String? get cohort => !rule.known || meters == null || measure.trim().isEmpty || measure == mixed
      ? null
      : jsonEncode([
          rule.version,
          meters,
          discipline.trim().toLowerCase(),
          measure.trim().toLowerCase(),
        ]);
  Json json() => {
    'rule': rule.json(),
    'discipline': discipline,
    'distance': distance,
    'measure': measure,
    'expected': expected,
  };
  factory Spec.read(Json j) => Spec(
    rule: Rule.read(object(j['rule'])),
    discipline: j['discipline'],
    distance: j['distance'],
    measure: j['measure'],
    expected: j['expected'],
  );
}

String formatNumber(double d) =>
    d.toString().replaceFirst(RegExp(r'\.0$'), '').replaceAll('.', ',');
