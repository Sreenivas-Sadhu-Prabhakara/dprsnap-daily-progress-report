/// The daily progress report itself.
///
/// A DPR is evidence. Contractors and owners argue about delay and extension
/// of time years after the fact, and the DPR is often the only contemporaneous
/// record of what happened on a given day. Three things follow from that, and
/// they shape every type below:
///
/// 1. **Nothing is edited.** A report that was wrong is superseded by a new
///    report that says so and names the one it replaces. Both stay.
/// 2. **The recording time is the device's, not the user's.** [Dpr.recordedAt]
///    is stamped by the save path from the device clock. [DprDraft], which is
///    what the screens build, has no field for it at all, so there is nowhere
///    for a back-dated recording time to come from.
/// 3. **Silence is not a nil return.** "This report does not state the
///    manpower" and "this report states no workers were on site" are opposite
///    claims in a delay dispute, so they are different values of
///    [SectionStatus], never both "the list is empty".
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'quantity.dart';

/// What a section of a report is saying.
///
/// The distinction this enum exists for: an empty list could mean either of
/// the first two, and in a delay claim they mean opposite things.
enum SectionStatus {
  /// **Nothing was entered.** The report makes no claim about this section.
  /// It is not evidence that nothing happened.
  notRecorded,

  /// **An explicit nil return.** The preparer states that there was none of
  /// this on site on the report date: no workers, no equipment, no delivery,
  /// no progress. This *is* evidence, and it is usually the evidence a delay
  /// claim turns on, so it carries a reason.
  nilOnSite,

  /// Lines were entered.
  recorded;

  String get code => switch (this) {
    SectionStatus.notRecorded => 'not_recorded',
    SectionStatus.nilOnSite => 'nil',
    SectionStatus.recorded => 'recorded',
  };

  /// Reads [code] back. An unknown code becomes [notRecorded] - the value that
  /// claims nothing - never [nilOnSite], which would invent a nil return.
  static SectionStatus fromCode(Object? code) => switch (code) {
    'nil' => SectionStatus.nilOnSite,
    'recorded' => SectionStatus.recorded,
    _ => SectionStatus.notRecorded,
  };

  /// How this section reads on the printed report, with the subject named.
  String headline(String subject) => switch (this) {
    SectionStatus.notRecorded =>
      'NOT RECORDED - this report makes no '
          'statement about $subject. It is not a record that there was none.',
    SectionStatus.nilOnSite =>
      'NIL - the preparer states there was no $subject on site on this date.',
    SectionStatus.recorded => 'Recorded below.',
  };
}

/// One trade and how many of them were on site.
class ManpowerLine {
  const ManpowerLine({
    required this.trade,
    required this.count,
    this.note = '',
  });

  /// As the site calls it: `mason`, `bar bender`, `helper`, `operator`.
  final String trade;

  /// Head count for this trade. Zero is allowed: a trade that was expected and
  /// did not turn up is worth recording as a line reading zero.
  final int count;

  final String note;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'trade': trade,
    'count': count,
    if (note.isNotEmpty) 'note': note,
  };

  static ManpowerLine? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final trade = raw['trade'];
    final count = raw['count'];
    if (trade is! String || trade.trim().isEmpty) return null;
    if (count is! int || count < 0) return null;
    final note = raw['note'];
    return ManpowerLine(
      trade: trade,
      count: count,
      note: note is String ? note : '',
    );
  }
}

/// One machine (or group of identical machines) and what it did.
class EquipmentLine {
  const EquipmentLine({
    required this.name,
    required this.count,
    required this.hoursTenths,
    this.idleReason = '',
  });

  /// `excavator`, `transit mixer`, `tower crane`.
  final String name;

  /// How many of them.
  final int count;

  /// Hours worked, in tenths of an hour, integer. Zero with an [idleReason] is
  /// the line that matters in a claim: the machine was there and could not
  /// work.
  final int hoursTenths;

  /// Why it stood idle. Free text, and the whole point of the line when
  /// [hoursTenths] is zero.
  final String idleReason;

  String get hoursText {
    final whole = hoursTenths ~/ 10;
    final frac = hoursTenths % 10;
    return frac == 0 ? '$whole' : '$whole.$frac';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'count': count,
    'hoursTenths': hoursTenths,
    if (idleReason.isNotEmpty) 'idleReason': idleReason,
  };

  static EquipmentLine? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final count = raw['count'];
    final hours = raw['hoursTenths'];
    if (name is! String || name.trim().isEmpty) return null;
    if (count is! int || count < 0) return null;
    if (hours is! int || hours < 0) return null;
    final idle = raw['idleReason'];
    return EquipmentLine(
      name: name,
      count: count,
      hoursTenths: hours,
      idleReason: idle is String ? idle : '',
    );
  }
}

/// Work done in one block, tower, floor or chainage, against one scope item.
class BlockProgress {
  const BlockProgress({
    required this.block,
    required this.activity,
    this.scopeItemId = '',
    this.note = '',
  });

  /// Where: `Tower B`, `Ch. 2+400`, `Pump house`.
  final String block;

  /// What was done there, in the preparer's words.
  final String activity;

  /// The id of the scope item in the project's scope list that this work
  /// belongs to. **May be empty**, and an empty one is reported as a defect
  /// rather than hidden: work recorded against no scope cannot be priced, and
  /// is the commonest way an extra claim loses its own evidence.
  final String scopeItemId;

  final String note;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'block': block,
    'activity': activity,
    if (scopeItemId.isNotEmpty) 'scopeItemId': scopeItemId,
    if (note.isNotEmpty) 'note': note,
  };

  static BlockProgress? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final block = raw['block'];
    final activity = raw['activity'];
    if (block is! String || block.trim().isEmpty) return null;
    if (activity is! String || activity.trim().isEmpty) return null;
    final scope = raw['scopeItemId'];
    final note = raw['note'];
    return BlockProgress(
      block: block,
      activity: activity,
      scopeItemId: scope is String ? scope : '',
      note: note is String ? note : '',
    );
  }
}

/// Material that arrived on site.
class MaterialReceipt {
  const MaterialReceipt({
    required this.item,
    required this.quantity,
    this.challanRef = '',
    this.supplier = '',
  });

  final String item;

  /// Integer thousandths with the unit attached. A missing unit is kept as a
  /// missing unit, printed as `(NO UNIT)`, and reported as a defect.
  final Quantity quantity;

  /// Delivery challan / DR number, as written on the paper.
  final String challanRef;

  final String supplier;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'item': item,
    'quantity': quantity.toJson(),
    if (challanRef.isNotEmpty) 'challanRef': challanRef,
    if (supplier.isNotEmpty) 'supplier': supplier,
  };

  static MaterialReceipt? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final item = raw['item'];
    final q = Quantity.fromJson(raw['quantity']);
    if (item is! String || item.trim().isEmpty) return null;
    if (q == null) return null;
    final challan = raw['challanRef'];
    final supplier = raw['supplier'];
    return MaterialReceipt(
      item: item,
      quantity: q,
      challanRef: challan is String ? challan : '',
      supplier: supplier is String ? supplier : '',
    );
  }
}

/// Where the device said it was. Not where the work happened.
class Geotag {
  const Geotag({
    required this.latMicro,
    required this.lonMicro,
    required this.accuracyMetres,
    required this.at,
  });

  /// Latitude in millionths of a degree, integer. 12.971599 is `12971599`.
  final int latMicro;

  /// Longitude in millionths of a degree, integer.
  final int lonMicro;

  /// The accuracy the device itself reported, in metres, rounded up. A large
  /// number here is the honest signal that the fix was poor.
  final int accuracyMetres;

  /// When the device produced this fix.
  final DateTime at;

  static String _degrees(int micro) {
    final sign = micro < 0 ? '-' : '';
    final abs = micro.abs();
    final whole = abs ~/ 1000000;
    final frac = (abs % 1000000).toString().padLeft(6, '0');
    return '$sign$whole.$frac';
  }

  String get latText => _degrees(latMicro);
  String get lonText => _degrees(lonMicro);

  /// `12.971599, 77.594566 (+/- 8 m)`
  String get label => '$latText, $lonText (+/- $accuracyMetres m)';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'latMicro': latMicro,
    'lonMicro': lonMicro,
    'accuracyMetres': accuracyMetres,
    'at': at.toUtc().toIso8601String(),
  };

  static Geotag? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final lat = raw['latMicro'];
    final lon = raw['lonMicro'];
    final acc = raw['accuracyMetres'];
    final at = DateTime.tryParse(
      raw['at'] is String ? raw['at'] as String : '',
    );
    if (lat is! int || lon is! int || acc is! int || at == null) return null;
    if (lat < -90000000 || lat > 90000000) return null;
    if (lon < -180000000 || lon > 180000000) return null;
    return Geotag(
      latMicro: lat,
      lonMicro: lon,
      accuracyMetres: acc < 0 ? 0 : acc,
      at: at,
    );
  }
}

/// One photograph, held inside the report.
///
/// The bytes live in the register document, not in a file of their own, so the
/// hash chain covers the picture as well as the words, and so there is no
/// second place on the device for a photograph of workers to be left behind.
class SitePhoto {
  const SitePhoto({
    required this.id,
    required this.bytesBase64,
    required this.takenAt,
    this.caption = '',
    this.geotag,
  });

  /// Opaque. It is also the only name this photograph ever has: no site name,
  /// no worker name and no date goes into an identifier the tool writes.
  final String id;

  /// JPEG bytes, base64. Downscaled by the camera wrapper before it gets here.
  final String bytesBase64;

  /// When the device said the photograph was taken.
  final DateTime takenAt;

  final String caption;

  /// Null when the device would not or could not give a position. Absence is
  /// shown as absence on the report; it is never filled in from somewhere else.
  final Geotag? geotag;

  bool get hasGeotag => geotag != null;

  /// For an `<img src>` in the printed report. A data URI, so the report is one
  /// self-contained file that fetches nothing.
  String get dataUri => 'data:image/jpeg;base64,$bytesBase64';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'bytesBase64': bytesBase64,
    'takenAt': takenAt.toUtc().toIso8601String(),
    if (caption.isNotEmpty) 'caption': caption,
    if (geotag != null) 'geotag': geotag!.toJson(),
  };

  static SitePhoto? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final bytes = raw['bytesBase64'];
    final takenAt = DateTime.tryParse(
      raw['takenAt'] is String ? raw['takenAt'] as String : '',
    );
    if (id is! String || id.isEmpty) return null;
    if (bytes is! String || bytes.isEmpty) return null;
    if (takenAt == null) return null;
    final caption = raw['caption'];
    return SitePhoto(
      id: id,
      bytesBase64: bytes,
      takenAt: takenAt,
      caption: caption is String ? caption : '',
      geotag: Geotag.fromJson(raw['geotag']),
    );
  }
}

/// Weather as the person on site observed it.
///
/// **Nothing here is fetched.** This tool makes no network calls, so there is
/// no weather service behind it and no "observed at the nearest airport". Every
/// figure is one a person on the site typed, which is also what a contract
/// wants: the weather at the work face, attested by the preparer.
class Weather {
  const Weather({
    required this.condition,
    this.rainfallTenthsMm = 0,
    this.workStoppedTenthsHour = 0,
    this.note = '',
  });

  /// One of [weatherConditions], or free text the preparer typed.
  final String condition;

  /// Rain gauge reading in tenths of a millimetre, integer. Zero when not
  /// measured *and* not raining; the note says which.
  final int rainfallTenthsMm;

  /// Hours of work lost to weather, in tenths of an hour. The figure a delay
  /// claim is built from, so it is entered deliberately and never derived.
  final int workStoppedTenthsHour;

  final String note;

  static String _tenths(int v) {
    final whole = v ~/ 10;
    final frac = v % 10;
    return frac == 0 ? '$whole' : '$whole.$frac';
  }

  String get rainfallText => '${_tenths(rainfallTenthsMm)} mm';
  String get stoppageText => '${_tenths(workStoppedTenthsHour)} h';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'condition': condition,
    'rainfallTenthsMm': rainfallTenthsMm,
    'workStoppedTenthsHour': workStoppedTenthsHour,
    if (note.isNotEmpty) 'note': note,
  };

  static Weather? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final condition = raw['condition'];
    if (condition is! String || condition.trim().isEmpty) return null;
    final rain = raw['rainfallTenthsMm'];
    final stop = raw['workStoppedTenthsHour'];
    return Weather(
      condition: condition,
      rainfallTenthsMm: rain is int && rain >= 0 ? rain : 0,
      workStoppedTenthsHour: stop is int && stop >= 0 ? stop : 0,
      note: raw['note'] is String ? raw['note'] as String : '',
    );
  }
}

/// The conditions the picker offers. Free text is accepted too.
const List<String> weatherConditions = <String>[
  'Clear',
  'Cloudy',
  'Light rain',
  'Heavy rain',
  'Continuous rain',
  'Thunderstorm',
  'Typhoon / cyclone warning',
  'Extreme heat',
  'High wind',
  'Fog',
];

/// The current canonical form of a report for hashing. See `register.dart`.
const String dprCanonicalVersionV1 = 'dprsnap-dpr-v1';

/// How many photographs one report may carry.
///
/// Not a product decision so much as an honest consequence of where the
/// pictures live: the whole register, photographs included, is one document in
/// the device's own key-value store, and a month of reports has to stay quick
/// to open. Eight downscaled photographs is roughly a megabyte a report.
const int maxPhotosPerReport = 8;

/// What the screens build. Deliberately **cannot** carry a recording time, an
/// id, or a hash: those are the save path's to set, which is what makes
/// back-dating impossible rather than merely discouraged.
class DprDraft {
  DprDraft({
    required this.reportDate,
    this.preparedBy = '',
    this.manpowerStatus = SectionStatus.notRecorded,
    this.manpower = const <ManpowerLine>[],
    this.manpowerNilReason = '',
    this.headcountOnSite,
    this.equipmentStatus = SectionStatus.notRecorded,
    this.equipment = const <EquipmentLine>[],
    this.equipmentNilReason = '',
    this.progressStatus = SectionStatus.notRecorded,
    this.progress = const <BlockProgress>[],
    this.progressNilReason = '',
    this.materialsStatus = SectionStatus.notRecorded,
    this.materials = const <MaterialReceipt>[],
    this.materialsNilReason = '',
    this.weather,
    this.photos = const <SitePhoto>[],
    this.notes = '',
    this.supersedesId,
    this.supersedeReason = '',
  });

  SiteDate reportDate;
  String preparedBy;

  SectionStatus manpowerStatus;
  List<ManpowerLine> manpower;
  String manpowerNilReason;

  /// The total head count the preparer asserts was on site, e.g. off the gate
  /// register. Null when not asserted, in which case the trades are the total.
  int? headcountOnSite;

  SectionStatus equipmentStatus;
  List<EquipmentLine> equipment;
  String equipmentNilReason;

  SectionStatus progressStatus;
  List<BlockProgress> progress;
  String progressNilReason;

  SectionStatus materialsStatus;
  List<MaterialReceipt> materials;
  String materialsNilReason;

  Weather? weather;
  List<SitePhoto> photos;
  String notes;

  /// Set when this report corrects one already in the register.
  String? supersedesId;
  String supersedeReason;

  /// Why this draft may not be filed, or null when it may be.
  ///
  /// Checked again inside the save path, which is the only door into the
  /// register.
  String? get blockingProblem {
    if (manpowerStatus == SectionStatus.recorded && manpower.isEmpty) {
      return 'Manpower is marked as recorded but has no lines. Either add a '
          'trade or mark the day as nil.';
    }
    if (equipmentStatus == SectionStatus.recorded && equipment.isEmpty) {
      return 'Equipment is marked as recorded but has no lines.';
    }
    if (progressStatus == SectionStatus.recorded && progress.isEmpty) {
      return 'Work done is marked as recorded but has no lines.';
    }
    if (materialsStatus == SectionStatus.recorded && materials.isEmpty) {
      return 'Materials received is marked as recorded but has no lines.';
    }
    if (photos.length > maxPhotosPerReport) {
      return 'A report can carry at most $maxPhotosPerReport photographs; '
          'this one has ${photos.length}.';
    }
    if (supersedesId != null && supersedeReason.trim().isEmpty) {
      return 'A report that supersedes another must say why.';
    }
    if (preparedBy.trim().isEmpty) {
      return 'A report has to say who prepared it.';
    }
    return null;
  }
}

/// A filed report. Immutable, and never edited after filing.
class Dpr {
  const Dpr({
    required this.id,
    required this.reportDate,
    required this.recordedAt,
    required this.preparedBy,
    required this.prevHash,
    required this.entryHash,
    this.canonicalVersion = dprCanonicalVersionV1,
    this.manpowerStatus = SectionStatus.notRecorded,
    this.manpower = const <ManpowerLine>[],
    this.manpowerNilReason = '',
    this.headcountOnSite,
    this.equipmentStatus = SectionStatus.notRecorded,
    this.equipment = const <EquipmentLine>[],
    this.equipmentNilReason = '',
    this.progressStatus = SectionStatus.notRecorded,
    this.progress = const <BlockProgress>[],
    this.progressNilReason = '',
    this.materialsStatus = SectionStatus.notRecorded,
    this.materials = const <MaterialReceipt>[],
    this.materialsNilReason = '',
    this.weather,
    this.photos = const <SitePhoto>[],
    this.notes = '',
    this.supersedesId,
    this.supersedeReason = '',
  });

  final String id;

  /// The calendar day the preparer says this report is about. **Asserted by
  /// the user.**
  final SiteDate reportDate;

  /// When the device clock said this was filed. **Set by the save path from
  /// the device clock, never by a caller.** Printed next to the report date
  /// wherever either appears.
  final DateTime recordedAt;

  final String preparedBy;

  /// The previous entry's [entryHash], or the genesis string for the first.
  final String prevHash;

  /// sha256 over the canonical form of this entry. See `register.dart`.
  final String entryHash;

  /// Which canonical form [entryHash] was computed under. Old entries keep
  /// their own version, so adding a field in a later version does not make
  /// every chain filed before it verify as broken.
  final String canonicalVersion;

  final SectionStatus manpowerStatus;
  final List<ManpowerLine> manpower;
  final String manpowerNilReason;
  final int? headcountOnSite;

  final SectionStatus equipmentStatus;
  final List<EquipmentLine> equipment;
  final String equipmentNilReason;

  final SectionStatus progressStatus;
  final List<BlockProgress> progress;
  final String progressNilReason;

  final SectionStatus materialsStatus;
  final List<MaterialReceipt> materials;
  final String materialsNilReason;

  final Weather? weather;
  final List<SitePhoto> photos;
  final String notes;

  final String? supersedesId;
  final String supersedeReason;

  // ------------------------------------------------------------- derived

  /// Head count added up from the trades.
  int get manpowerFromTrades =>
      manpower.fold<int>(0, (sum, line) => sum + line.count);

  /// The head count this report stands behind: the asserted gate figure when
  /// there is one, otherwise the sum of the trades.
  int get effectiveHeadcount => headcountOnSite ?? manpowerFromTrades;

  /// Gate figure minus trades. Zero when they agree or when no gate figure was
  /// asserted. A non-zero value is a defect, reported, not silently preferred.
  int get headcountVariance =>
      headcountOnSite == null ? 0 : headcountOnSite! - manpowerFromTrades;

  /// Whole days between the report date and the day it was recorded on, in the
  /// device's own zone. Zero means it was filed on the day it is about.
  int get daysLate {
    final recordedOn = SiteDate.from(recordedAt.toLocal());
    final gap = reportDate.daysUntil(recordedOn);
    return gap > 0 ? gap : 0;
  }

  /// Filed on a later calendar day than the one it reports on.
  ///
  /// This is stated on the face of the report, because a reader deciding an
  /// extension-of-time claim needs to know which reports were written on the
  /// day and which were assembled afterwards.
  bool get filedLate => daysLate > 0;

  /// Filed on the day it is about.
  bool get contemporaneous => daysLate == 0 && !recordedBeforeReportDate;

  /// Recorded on a calendar day **earlier** than the report date. The save
  /// path refuses this, so a stored report that shows it has been edited
  /// outside the app, and it is surfaced loudly rather than ignored.
  bool get recordedBeforeReportDate =>
      reportDate.daysUntil(SiteDate.from(recordedAt.toLocal())) < 0;

  /// How the filing reads at the top of the printed report.
  String get filingLabel {
    if (recordedBeforeReportDate) {
      return 'RECORDING TIME EARLIER THAN THE REPORT DATE - this report was '
          'not produced by this tool in the normal way.';
    }
    if (!filedLate) {
      return 'Contemporaneous: recorded on the report date.';
    }
    final days = daysLate == 1 ? '1 day' : '$daysLate days';
    return 'FILED LATE: recorded $days after the report date.';
  }

  /// Every section said nothing at all. Worth saying out loud, because an
  /// empty report is sometimes mistaken for a record of a day with no work.
  bool get recordsNothing =>
      manpowerStatus == SectionStatus.notRecorded &&
      equipmentStatus == SectionStatus.notRecorded &&
      progressStatus == SectionStatus.notRecorded &&
      materialsStatus == SectionStatus.notRecorded;

  /// Every section is an explicit nil return: the preparer states it was a day
  /// with nothing on site. The opposite claim to [recordsNothing].
  bool get declaresNilDay =>
      manpowerStatus == SectionStatus.nilOnSite &&
      progressStatus == SectionStatus.nilOnSite;

  int get photosWithGeotag => photos.where((p) => p.hasGeotag).length;

  // ------------------------------------------------------------- storage

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'reportDate': reportDate.iso,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'preparedBy': preparedBy,
    'prevHash': prevHash,
    'entryHash': entryHash,
    'canonicalVersion': canonicalVersion,
    'manpowerStatus': manpowerStatus.code,
    'manpower': manpower.map((e) => e.toJson()).toList(),
    if (manpowerNilReason.isNotEmpty) 'manpowerNilReason': manpowerNilReason,
    if (headcountOnSite != null) 'headcountOnSite': headcountOnSite,
    'equipmentStatus': equipmentStatus.code,
    'equipment': equipment.map((e) => e.toJson()).toList(),
    if (equipmentNilReason.isNotEmpty) 'equipmentNilReason': equipmentNilReason,
    'progressStatus': progressStatus.code,
    'progress': progress.map((e) => e.toJson()).toList(),
    if (progressNilReason.isNotEmpty) 'progressNilReason': progressNilReason,
    'materialsStatus': materialsStatus.code,
    'materials': materials.map((e) => e.toJson()).toList(),
    if (materialsNilReason.isNotEmpty) 'materialsNilReason': materialsNilReason,
    if (weather != null) 'weather': weather!.toJson(),
    'photos': photos.map((e) => e.toJson()).toList(),
    if (notes.isNotEmpty) 'notes': notes,
    if (supersedesId != null) 'supersedesId': supersedesId,
    if (supersedeReason.isNotEmpty) 'supersedeReason': supersedeReason,
  };

  /// Reads a report back. Returns null only when the record has no usable
  /// identity, date or recording time at all - a report that cannot be placed
  /// in time is not a report. Everything softer than that is kept as it was
  /// stored, including a hash that will not verify, because hiding a bad hash
  /// is exactly the failure the chain exists to expose.
  static Dpr? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final reportDate = SiteDate.parse(raw['reportDate'] as String?);
    final recordedAt = DateTime.tryParse(
      raw['recordedAt'] is String ? raw['recordedAt'] as String : '',
    );
    if (id is! String || id.isEmpty) return null;
    if (reportDate == null || recordedAt == null) return null;

    List<T> list<T>(Object? src, T? Function(Object?) read) {
      if (src is! List) return <T>[];
      final out = <T>[];
      for (final item in src) {
        final parsed = read(item);
        if (parsed != null) out.add(parsed);
      }
      return out;
    }

    String str(Object? v) => v is String ? v : '';
    final headcount = raw['headcountOnSite'];

    return Dpr(
      id: id,
      reportDate: reportDate,
      recordedAt: recordedAt,
      preparedBy: str(raw['preparedBy']),
      prevHash: str(raw['prevHash']),
      entryHash: str(raw['entryHash']),
      canonicalVersion: raw['canonicalVersion'] is String
          ? raw['canonicalVersion'] as String
          : dprCanonicalVersionV1,
      manpowerStatus: SectionStatus.fromCode(raw['manpowerStatus']),
      manpower: list(raw['manpower'], ManpowerLine.fromJson),
      manpowerNilReason: str(raw['manpowerNilReason']),
      headcountOnSite: headcount is int && headcount >= 0 ? headcount : null,
      equipmentStatus: SectionStatus.fromCode(raw['equipmentStatus']),
      equipment: list(raw['equipment'], EquipmentLine.fromJson),
      equipmentNilReason: str(raw['equipmentNilReason']),
      progressStatus: SectionStatus.fromCode(raw['progressStatus']),
      progress: list(raw['progress'], BlockProgress.fromJson),
      progressNilReason: str(raw['progressNilReason']),
      materialsStatus: SectionStatus.fromCode(raw['materialsStatus']),
      materials: list(raw['materials'], MaterialReceipt.fromJson),
      materialsNilReason: str(raw['materialsNilReason']),
      weather: Weather.fromJson(raw['weather']),
      photos: list(raw['photos'], SitePhoto.fromJson),
      notes: str(raw['notes']),
      supersedesId: raw['supersedesId'] is String
          ? raw['supersedesId'] as String
          : null,
      supersedeReason: str(raw['supersedeReason']),
    );
  }
}
