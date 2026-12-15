/// Quantities of material, held as exact integers with the unit attached.
///
/// A delivery of "12.5" is meaningless and a delivery of "12.5 MT" settles an
/// argument, so the unit is part of the value, not a label beside it. The
/// number is an integer count of thousandths of the unit: 12.5 MT is
/// `12500` thousandths with unit `MT`. No binary floating point touches a
/// quantity a client may one day reconcile against a challan.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// How many thousandths make one whole unit.
const int quantityScale = 1000;

/// The units this tool offers in its picker. Site units, deliberately short.
///
/// A unit outside this list is still accepted when typed - a site measures
/// things this list has not thought of - but the picker covers the common
/// ones so most entries agree with each other.
const List<String> suggestedUnits = <String>[
  'MT',
  'kg',
  'bag',
  'cu.m',
  'sq.m',
  'm',
  'nos',
  'litre',
  'truck',
  'drum',
  'coil',
  'bundle',
];

/// An amount of something, with its unit.
class Quantity {
  /// Throws [ArgumentError] on a negative amount. A received quantity of zero
  /// is allowed and meaningful ("a truck came, nothing usable on it"); a
  /// negative one is a return, which this tool does not model.
  const Quantity({required this.thousandths, required this.unit})
    : assert(thousandths >= 0, 'a received quantity cannot be negative');

  /// The amount, in thousandths of [unit]. Integer, always.
  final int thousandths;

  /// The unit as written, e.g. `MT`. **May be empty**, and an empty unit is
  /// not silently treated as "nos": it is reported as a defect in the report,
  /// because a bare number cannot be reconciled against anything.
  final String unit;

  /// Whether this quantity can be reconciled at all.
  bool get hasUnit => unit.trim().isNotEmpty;

  /// Parses `12.5` / `12` / `.5` into thousandths. Null when it is not a
  /// number, when it has more than three decimals (which this tool cannot
  /// hold exactly and will not round silently), or when it is negative.
  static int? parseThousandths(String? text) {
    final raw = text?.trim().replaceAll(',', '');
    if (raw == null || raw.isEmpty) return null;
    final m = RegExp(r'^(\d*)(?:\.(\d{1,3}))?$').firstMatch(raw);
    if (m == null) return null;
    final whole = m.group(1) ?? '';
    final frac = m.group(2) ?? '';
    if (whole.isEmpty && frac.isEmpty) return null;
    final wholePart = whole.isEmpty ? 0 : int.tryParse(whole);
    if (wholePart == null) return null;
    final fracPart = frac.padRight(3, '0');
    return wholePart * quantityScale + int.parse(fracPart);
  }

  /// Reads `12.5 MT` or `12.5MT` or just `12.5` (unit empty) from one field.
  static Quantity? parse(String? text) {
    final raw = text?.trim();
    if (raw == null || raw.isEmpty) return null;
    final m = RegExp(r'^([\d.,]+)\s*(.*)$').firstMatch(raw);
    if (m == null) return null;
    final thousandths = parseThousandths(m.group(1));
    if (thousandths == null) return null;
    return Quantity(thousandths: thousandths, unit: m.group(2)!.trim());
  }

  /// `12.5` - the number alone, trailing zeros trimmed, never rounded.
  String get amountText {
    final whole = thousandths ~/ quantityScale;
    final frac = thousandths % quantityScale;
    if (frac == 0) return '$whole';
    var tail = frac.toString().padLeft(3, '0');
    while (tail.endsWith('0')) {
      tail = tail.substring(0, tail.length - 1);
    }
    return '$whole.$tail';
  }

  /// `12.5 MT`, or `12.5 (NO UNIT)` when the unit is missing - the missing
  /// unit is shown, never hidden, wherever the quantity is shown.
  String get label => hasUnit ? '$amountText $unit' : '$amountText (NO UNIT)';

  /// Adds two quantities of the **same** unit. Returns null for different
  /// units, because 3 bags plus 2 MT is not a number.
  Quantity? operator +(Quantity other) {
    if (unit.trim().toLowerCase() != other.unit.trim().toLowerCase()) {
      return null;
    }
    return Quantity(thousandths: thousandths + other.thousandths, unit: unit);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'thousandths': thousandths,
    'unit': unit,
  };

  /// Reads a quantity back from storage, or null if the record is unusable.
  static Quantity? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final t = raw['thousandths'];
    if (t is! int || t < 0) return null;
    final u = raw['unit'];
    return Quantity(thousandths: t, unit: u is String ? u : '');
  }

  @override
  bool operator ==(Object other) =>
      other is Quantity &&
      other.thousandths == thousandths &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(thousandths, unit);

  @override
  String toString() => label;
}

/// Totals [quantities] per unit, keeping units apart.
///
/// Returns a map from the unit **as written** to the total in thousandths.
/// Quantities with no unit are collected under the empty key so they can be
/// reported rather than quietly folded into a neighbouring unit.
Map<String, int> totalsByUnit(Iterable<Quantity> quantities) {
  final out = <String, int>{};
  for (final q in quantities) {
    final key = q.unit.trim();
    out[key] = (out[key] ?? 0) + q.thousandths;
  }
  return out;
}
