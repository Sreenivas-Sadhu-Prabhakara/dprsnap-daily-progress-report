/// The register of daily progress reports, and the hash chain over it.
///
/// ## What the chain is
///
/// Every filed report stores the sha256 of the report before it (`prevHash`)
/// and the sha256 of its own canonical form, which includes that `prevHash`
/// (`entryHash`). Changing one character of one report changes its own hash,
/// which no longer matches the recomputed one, and also breaks the link every
/// later report depends on. [verifyRegisterChain] re-walks the whole chain and
/// **names the entry where it breaks**.
///
/// ## What the chain is not
///
/// It proves that the register has not been *altered or reordered* since it was
/// written. It does not prove:
///
/// * **Tail truncation.** Deleting the last k reports leaves a chain that
///   verifies perfectly, because nothing inside the register records how long
///   it ought to be. The defence is outside the register: every printed report
///   carries the head hash and the entry count of the register at the moment it
///   was printed, so a client holding last week's report can see that this
///   week's register is shorter or has a different head. Send the head hash out
///   regularly and truncation stops being deniable.
/// * **Authorship.** There is no key and no signature. Anyone with the app and
///   the device could rebuild a register from scratch with a consistent chain.
///   What they cannot do is quietly change one line of the register that the
///   client already has a hash of.
/// * **Truth.** A perfectly intact chain over a report that lies is an intact
///   chain over a lie. The chain protects the record, not the facts.
///
/// ## Canonical form and its version tag
///
/// The string that gets hashed is tagged with [dprCanonicalVersionV1]. Each
/// report stores the version it was hashed under and is always re-hashed under
/// that version, so adding a field in a future `-v2` form leaves every chain
/// filed under `-v1` verifying exactly as before. A report stored under a
/// version this build does not know is reported as **unverifiable**, never as
/// intact.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'dpr.dart';
import 'dates.dart';

/// What the first report's `prevHash` is. A fixed, tagged string rather than
/// an empty one, so an entry can never be re-pointed at the genesis by having
/// its `prevHash` blanked.
const String chainGenesis = 'dprsnap-chain-genesis-v1';

/// One line of the project's scope: a BOQ item, an activity, a work order.
///
/// Work in a report is recorded against one of these. Keeping the list on the
/// project rather than retyping it into each report is what makes "which scope
/// was this work under?" answerable a year later.
class ScopeItem {
  const ScopeItem({required this.id, required this.ref, required this.title});

  final String id;

  /// The reference the contract uses: `BOQ 4.2`, `WO-17`, `Item 3(b)`.
  final String ref;

  final String title;

  String get label => ref.isEmpty ? title : '$ref  $title';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'ref': ref,
    'title': title,
  };

  static ScopeItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.trim().isEmpty) return null;
    return ScopeItem(
      id: id,
      ref: raw['ref'] is String ? raw['ref'] as String : '',
      title: title,
    );
  }
}

/// The whole register: one project, its scope, and its reports in filing
/// order. Immutable; every change returns a new [Register].
class Register {
  const Register({
    this.projectName = '',
    this.contractRef = '',
    this.contractorName = '',
    this.clientName = '',
    this.scope = const <ScopeItem>[],
    this.dprs = const <Dpr>[],
  });

  static const Register empty = Register();

  final String projectName;

  /// The contract or agreement number, as the contract writes it.
  final String contractRef;

  final String contractorName;
  final String clientName;

  final List<ScopeItem> scope;

  /// **Filing order**, oldest first. This is the chain's order and it is never
  /// re-sorted: a chain that is re-sorted is a chain that is broken.
  final List<Dpr> dprs;

  // ------------------------------------------------------------- queries

  ScopeItem? scopeById(String id) {
    for (final item in scope) {
      if (item.id == id) return item;
    }
    return null;
  }

  Dpr? dprById(String id) {
    for (final dpr in dprs) {
      if (dpr.id == id) return dpr;
    }
    return null;
  }

  /// 1-based position in the register, or 0 when not present. Printed on the
  /// report as "entry 7 of 12".
  int serialOf(String id) {
    for (var i = 0; i < dprs.length; i++) {
      if (dprs[i].id == id) return i + 1;
    }
    return 0;
  }

  /// Every report filed for one calendar day, in filing order. More than one
  /// is normal: the later ones supersede the earlier ones.
  List<Dpr> dprsForDate(SiteDate date) =>
      dprs.where((d) => d.reportDate == date).toList();

  /// The ids of reports that a later report says it replaces.
  Set<String> get supersededIds {
    final out = <String>{};
    for (final dpr in dprs) {
      final target = dpr.supersedesId;
      if (target != null && target.isNotEmpty) out.add(target);
    }
    return out;
  }

  /// The report that currently stands for a day: the last one filed for that
  /// day that nothing later supersedes. Null when the day has none.
  Dpr? standingDprFor(SiteDate date) {
    final superseded = supersededIds;
    Dpr? standing;
    for (final dpr in dprs) {
      if (dpr.reportDate != date) continue;
      if (superseded.contains(dpr.id)) continue;
      standing = dpr;
    }
    return standing;
  }

  /// Newest report date first, for the list on the home screen.
  List<Dpr> get newestFirst {
    final out = List<Dpr>.of(dprs);
    out.sort((a, b) {
      final byDate = b.reportDate.compareTo(a.reportDate);
      if (byDate != 0) return byDate;
      return b.recordedAt.compareTo(a.recordedAt);
    });
    return out;
  }

  /// The hash of the last entry, or [chainGenesis] when the register is empty.
  /// This is the value worth sending to the client: it changes whenever
  /// anything in the register changes, including a report being added.
  String get headHash => dprs.isEmpty ? chainGenesis : dprs.last.entryHash;

  // ------------------------------------------------------------ mutation

  /// Appends one report. The only shape of change the register has: there is
  /// no update and no delete, by design.
  Register appended(Dpr dpr) => copyWith(dprs: <Dpr>[...dprs, dpr]);

  Register withScopeItem(ScopeItem item) {
    final next = List<ScopeItem>.of(scope);
    final at = next.indexWhere((s) => s.id == item.id);
    if (at >= 0) {
      next[at] = item;
    } else {
      next.add(item);
    }
    return copyWith(scope: next);
  }

  /// Removes a scope item from the list offered for new work. Reports already
  /// filed against it keep their reference: [scopeById] then returns null and
  /// the report says the scope item is no longer in the list, rather than
  /// pretending the work had no scope.
  Register withoutScopeItem(String id) =>
      copyWith(scope: scope.where((s) => s.id != id).toList());

  Register copyWith({
    String? projectName,
    String? contractRef,
    String? contractorName,
    String? clientName,
    List<ScopeItem>? scope,
    List<Dpr>? dprs,
  }) => Register(
    projectName: projectName ?? this.projectName,
    contractRef: contractRef ?? this.contractRef,
    contractorName: contractorName ?? this.contractorName,
    clientName: clientName ?? this.clientName,
    scope: scope ?? this.scope,
    dprs: dprs ?? this.dprs,
  );

  // ------------------------------------------------------------- storage

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': 1,
    'projectName': projectName,
    'contractRef': contractRef,
    'contractorName': contractorName,
    'clientName': clientName,
    'scope': scope.map((s) => s.toJson()).toList(),
    'dprs': dprs.map((d) => d.toJson()).toList(),
  };

  /// Reads a register back. A report that cannot be placed in time is dropped
  /// - and dropping it will make the chain verify as broken at that point,
  /// which is the correct outcome: a register that lost an entry should not
  /// look intact.
  static Register fromJson(Object? raw) {
    if (raw is! Map) return Register.empty;
    String str(Object? v) => v is String ? v : '';
    final scope = <ScopeItem>[];
    final rawScope = raw['scope'];
    if (rawScope is List) {
      for (final item in rawScope) {
        final parsed = ScopeItem.fromJson(item);
        if (parsed != null && scope.every((s) => s.id != parsed.id)) {
          scope.add(parsed);
        }
      }
    }
    final dprs = <Dpr>[];
    final rawDprs = raw['dprs'];
    if (rawDprs is List) {
      for (final item in rawDprs) {
        final parsed = Dpr.fromJson(item);
        if (parsed != null && dprs.every((d) => d.id != parsed.id)) {
          dprs.add(parsed);
        }
      }
    }
    return Register(
      projectName: str(raw['projectName']),
      contractRef: str(raw['contractRef']),
      contractorName: str(raw['contractorName']),
      clientName: str(raw['clientName']),
      scope: scope,
      dprs: dprs,
    );
  }
}

// ---------------------------------------------------------------- the chain

/// One field of the canonical form.
///
/// Length-prefixed and escaped, so no two different reports can produce the
/// same canonical string by having a value that contains a separator.
String _f(String key, Object? value) {
  final text = value == null ? '' : '$value';
  final escaped = text.replaceAll(r'\', r'\\').replaceAll('\n', r'\n');
  return '$key:${escaped.length}:$escaped\n';
}

String _sha256Hex(String input) =>
    sha256.convert(utf8.encode(input)).toString();

/// The exact bytes that get hashed for a report under `dprsnap-dpr-v1`.
///
/// **Do not change this function.** A future field goes into a new
/// `_canonicalV2` with its own version tag; reports filed under v1 keep
/// hashing through this one, so old chains keep verifying. That is the whole
/// reason the version tag exists.
String _canonicalV1(Dpr dpr, String prevHash) {
  final b = StringBuffer();
  b.write(_f('form', dprCanonicalVersionV1));
  b.write(_f('prev', prevHash));
  b.write(_f('id', dpr.id));
  b.write(_f('reportDate', dpr.reportDate.iso));
  b.write(_f('recordedAt', dpr.recordedAt.toUtc().toIso8601String()));
  b.write(_f('preparedBy', dpr.preparedBy));
  b.write(_f('supersedes', dpr.supersedesId ?? ''));
  b.write(_f('supersedeReason', dpr.supersedeReason));

  b.write(_f('manpowerStatus', dpr.manpowerStatus.code));
  b.write(_f('manpowerNilReason', dpr.manpowerNilReason));
  b.write(
    _f(
      'headcountOnSite',
      dpr.headcountOnSite == null ? 'none' : '${dpr.headcountOnSite}',
    ),
  );
  b.write(_f('manpowerLines', dpr.manpower.length));
  for (final line in dpr.manpower) {
    b.write(_f('trade', line.trade));
    b.write(_f('count', line.count));
    b.write(_f('tradeNote', line.note));
  }

  b.write(_f('equipmentStatus', dpr.equipmentStatus.code));
  b.write(_f('equipmentNilReason', dpr.equipmentNilReason));
  b.write(_f('equipmentLines', dpr.equipment.length));
  for (final line in dpr.equipment) {
    b.write(_f('machine', line.name));
    b.write(_f('machineCount', line.count));
    b.write(_f('hoursTenths', line.hoursTenths));
    b.write(_f('idleReason', line.idleReason));
  }

  b.write(_f('progressStatus', dpr.progressStatus.code));
  b.write(_f('progressNilReason', dpr.progressNilReason));
  b.write(_f('progressLines', dpr.progress.length));
  for (final line in dpr.progress) {
    b.write(_f('block', line.block));
    b.write(_f('activity', line.activity));
    b.write(_f('scopeItemId', line.scopeItemId));
    b.write(_f('progressNote', line.note));
  }

  b.write(_f('materialsStatus', dpr.materialsStatus.code));
  b.write(_f('materialsNilReason', dpr.materialsNilReason));
  b.write(_f('materialLines', dpr.materials.length));
  for (final line in dpr.materials) {
    b.write(_f('item', line.item));
    b.write(_f('qtyThousandths', line.quantity.thousandths));
    b.write(_f('qtyUnit', line.quantity.unit));
    b.write(_f('challanRef', line.challanRef));
    b.write(_f('supplier', line.supplier));
  }

  final w = dpr.weather;
  b.write(_f('weather', w == null ? 'none' : w.condition));
  b.write(_f('rainfallTenthsMm', w?.rainfallTenthsMm ?? 0));
  b.write(_f('workStoppedTenthsHour', w?.workStoppedTenthsHour ?? 0));
  b.write(_f('weatherNote', w?.note ?? ''));

  b.write(_f('photoCount', dpr.photos.length));
  for (final photo in dpr.photos) {
    b.write(_f('photoId', photo.id));
    b.write(_f('photoTakenAt', photo.takenAt.toUtc().toIso8601String()));
    b.write(_f('photoCaption', photo.caption));
    // The picture itself, through its digest: the chain covers the image, not
    // just the words beside it, without carrying a megabyte into the hash.
    b.write(_f('photoBytesSha256', _sha256Hex(photo.bytesBase64)));
    final g = photo.geotag;
    b.write(
      _f(
        'photoGeotag',
        g == null ? 'none' : '${g.latMicro}/${g.lonMicro}/${g.accuracyMetres}',
      ),
    );
    b.write(
      _f('photoGeotagAt', g == null ? '' : g.at.toUtc().toIso8601String()),
    );
  }

  b.write(_f('notes', dpr.notes));
  return b.toString();
}

/// The canonical forms this build knows how to hash, by version tag.
const Set<String> knownCanonicalVersions = <String>{dprCanonicalVersionV1};

/// The hash a report should carry, given the hash before it.
///
/// Throws [ArgumentError] for a canonical version this build does not know, so
/// a caller cannot get a plausible-looking hash out of an unknown form.
String hashForDpr(Dpr dpr, String prevHash) {
  if (dpr.canonicalVersion != dprCanonicalVersionV1) {
    throw ArgumentError.value(
      dpr.canonicalVersion,
      'canonicalVersion',
      'this build only knows $dprCanonicalVersionV1',
    );
  }
  return _sha256Hex(_canonicalV1(dpr, prevHash));
}

/// How a chain came out.
enum ChainStatus {
  /// Nothing filed yet. Not a pass and not a failure.
  empty,

  /// Every entry re-hashes to the hash it carries, and every link matches.
  intact,

  /// An entry does not match. [ChainVerification.brokenIndex] says which.
  broken,

  /// At least one entry was written under a canonical form this build does not
  /// know, so this build cannot say whether it is intact. **Never reported as
  /// intact**, because "I cannot check" is not "it is fine".
  unverifiable,
}

/// The result of re-walking the chain.
class ChainVerification {
  const ChainVerification({
    required this.status,
    required this.entryCount,
    required this.headHash,
    this.brokenIndex,
    this.brokenId,
    this.brokenReportDate,
    this.reason = '',
  });

  final ChainStatus status;
  final int entryCount;

  /// The hash of the last entry as stored. Worth sending to the client.
  final String headHash;

  /// 0-based position of the first entry that does not check out.
  final int? brokenIndex;

  /// Id of that entry, so it can be opened and looked at.
  final String? brokenId;

  /// Its report date, which is how a person refers to it.
  final SiteDate? brokenReportDate;

  final String reason;

  bool get isIntact => status == ChainStatus.intact;

  /// Anything a person must be told about, loudly.
  bool get needsAttention =>
      status == ChainStatus.broken || status == ChainStatus.unverifiable;

  /// One line for the top of a screen or a printed report.
  String get headline => switch (status) {
    ChainStatus.empty => 'No reports filed yet.',
    ChainStatus.intact =>
      'Chain intact across $entryCount report(s). Head ${shortHead(headHash)}.',
    ChainStatus.broken =>
      'CHAIN BROKEN at entry ${(brokenIndex ?? 0) + 1} '
          'of $entryCount (${brokenReportDate?.label ?? 'unknown date'}): $reason',
    ChainStatus.unverifiable =>
      'CHAIN CANNOT BE VERIFIED by this version '
          'of the app at entry ${(brokenIndex ?? 0) + 1} of $entryCount: $reason',
  };
}

/// The first 12 characters of a hash, for printing. Enough to compare by eye;
/// the full hash is always available in the backup and on the report.
String shortHead(String hash) =>
    hash.length <= 12 ? hash : hash.substring(0, 12);

/// Re-walks the whole chain and names the first entry that does not check out.
///
/// Three different failures, all reported as failures:
/// * the stored `prevHash` does not match the previous entry's hash (an entry
///   was removed from the middle, inserted, or the order changed);
/// * the recomputed hash does not match the stored `entryHash` (the content of
///   that entry changed after it was filed);
/// * the entry was written under a canonical form this build does not know.
ChainVerification verifyRegisterChain(Register register) {
  final dprs = register.dprs;
  if (dprs.isEmpty) {
    return ChainVerification(
      status: ChainStatus.empty,
      entryCount: 0,
      headHash: chainGenesis,
    );
  }

  var prev = chainGenesis;
  for (var i = 0; i < dprs.length; i++) {
    final dpr = dprs[i];

    if (!knownCanonicalVersions.contains(dpr.canonicalVersion)) {
      return ChainVerification(
        status: ChainStatus.unverifiable,
        entryCount: dprs.length,
        headHash: register.headHash,
        brokenIndex: i,
        brokenId: dpr.id,
        brokenReportDate: dpr.reportDate,
        reason:
            'it was written in canonical form "${dpr.canonicalVersion}", '
            'which this build does not know how to hash',
      );
    }

    if (dpr.prevHash != prev) {
      return ChainVerification(
        status: ChainStatus.broken,
        entryCount: dprs.length,
        headHash: register.headHash,
        brokenIndex: i,
        brokenId: dpr.id,
        brokenReportDate: dpr.reportDate,
        reason:
            'it points back at ${shortHead(dpr.prevHash)} but the report '
            'before it hashes to ${shortHead(prev)}, so a report was removed, '
            'inserted or moved',
      );
    }

    final expected = hashForDpr(dpr, prev);
    if (dpr.entryHash != expected) {
      return ChainVerification(
        status: ChainStatus.broken,
        entryCount: dprs.length,
        headHash: register.headHash,
        brokenIndex: i,
        brokenId: dpr.id,
        brokenReportDate: dpr.reportDate,
        reason:
            'its contents hash to ${shortHead(expected)} but it carries '
            '${shortHead(dpr.entryHash)}, so this report was changed after it '
            'was filed',
      );
    }

    prev = dpr.entryHash;
  }

  return ChainVerification(
    status: ChainStatus.intact,
    entryCount: dprs.length,
    headHash: register.headHash,
  );
}
