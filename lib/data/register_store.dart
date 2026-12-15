import 'package:flutter/foundation.dart';

import '../domain/dates.dart';
import '../domain/dpr.dart';
import '../domain/register.dart';
import 'register_repository.dart';

/// What happened when a draft was offered to the register.
class FileOutcome {
  const FileOutcome._({this.filed, this.refusedBecause, this.storageProblem});

  /// The register would not take this draft. [refusedBecause] says why, in
  /// words meant for the person holding the phone.
  const FileOutcome.refused(String reason) : this._(refusedBecause: reason);

  /// It is in the register. [storageProblem] is non-null when the device would
  /// not keep it, which the screens must show: a report that only exists in
  /// memory is not evidence.
  const FileOutcome.filed(Dpr dpr, {String? storageProblem})
    : this._(filed: dpr, storageProblem: storageProblem);

  final Dpr? filed;
  final String? refusedBecause;
  final String? storageProblem;

  bool get wasFiled => filed != null;
  bool get isSafe => wasFiled && storageProblem == null;
}

/// Holds the one register this device has, and is the **only** way anything
/// gets into it.
///
/// Two rules live here and nowhere else, which is what makes them rules:
///
/// * the recording time of a report comes from the device clock, read inside
///   [fileDpr]. [DprDraft] has no field for it, so no screen, no import and no
///   test can supply one;
/// * a report is appended, hashed into the chain, and never changed again.
///   There is no update and no delete for a filed report, anywhere in the app.
class RegisterStore extends ChangeNotifier {
  RegisterStore(this._repository) : _register = _repository.load();

  final RegisterRepository _repository;

  Register _register;
  Register get register => _register;

  /// Whether the device gave the app anywhere to keep the register.
  bool get isPersistent => _repository.isPersistent;

  /// Set when the stored register would not parse. Filing is blocked while it
  /// is set, so a damaged register is never written over.
  String? get loadProblem => _repository.loadProblem;

  String? _saveProblem;

  /// Set when the last write did not reach the device.
  String? get saveProblem => _saveProblem;

  int _sequence = 0;

  /// Ids only have to be unique inside one device's register, so the clock
  /// plus a counter is enough and keeps the app free of another dependency.
  /// They carry no name, site or person.
  String newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// The chain, re-walked now.
  ChainVerification verify() => verifyRegisterChain(_register);

  Future<void> _commit(Register next) async {
    _register = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final problem = ok
        ? null
        : 'This device would not store the last change. Anything filed since '
              'the app opened exists only in memory and will be lost.';
    if (problem != _saveProblem) {
      _saveProblem = problem;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------ the gate

  /// Files one draft, or refuses it and says why.
  ///
  /// The recording time is read from the device clock **here**, once, and
  /// nothing the caller passes can influence it.
  Future<FileOutcome> fileDpr(DprDraft draft) async {
    final blocked = _repository.loadProblem;
    if (blocked != null) return FileOutcome.refused(blocked);

    final problem = draft.blockingProblem;
    if (problem != null) return FileOutcome.refused(problem);

    // The device clock, inside the save path. The one and only source.
    final recordedAt = DateTime.now();
    final today = SiteDate.from(recordedAt);

    if (draft.reportDate.isAfter(today)) {
      return FileOutcome.refused(
        'A report cannot be filed for ${draft.reportDate.label}: that is '
        'later than today (${today.label}) on this device. A daily progress '
        'report is a record of a day that has happened.',
      );
    }

    final standing = _register.standingDprFor(draft.reportDate);
    final supersedesId = draft.supersedesId;

    if (standing != null && supersedesId == null) {
      return FileOutcome.refused(
        'A report for ${draft.reportDate.label} has already been filed '
        '(recorded ${stampLabel(standing.recordedAt)}). The register is '
        'append-only, so the earlier report cannot be edited or replaced. '
        'File this one as a correction that supersedes it, and say what was '
        'wrong - both reports then stay in the register.',
      );
    }

    if (supersedesId != null) {
      final target = _register.dprById(supersedesId);
      if (target == null) {
        return FileOutcome.refused(
          'This report says it supersedes a report that is not in this '
          'register.',
        );
      }
      if (target.reportDate != draft.reportDate) {
        return FileOutcome.refused(
          'A correction has to be for the same date as the report it '
          'supersedes: this draft is for ${draft.reportDate.label} and the '
          'report it names is for ${target.reportDate.label}.',
        );
      }
      if (_register.supersededIds.contains(supersedesId)) {
        return FileOutcome.refused(
          'That report has already been superseded by a later one. Supersede '
          'the report that currently stands for ${draft.reportDate.label}.',
        );
      }
    }

    final prevHash = _register.headHash;
    final id = newId('d');

    // One field list, built twice: once to hash, once sealed with that hash.
    Dpr build(String entryHash) => Dpr(
      id: id,
      reportDate: draft.reportDate,
      recordedAt: recordedAt,
      preparedBy: draft.preparedBy.trim(),
      prevHash: prevHash,
      entryHash: entryHash,
      manpowerStatus: draft.manpowerStatus,
      manpower: List<ManpowerLine>.unmodifiable(draft.manpower),
      manpowerNilReason: draft.manpowerNilReason.trim(),
      headcountOnSite: draft.headcountOnSite,
      equipmentStatus: draft.equipmentStatus,
      equipment: List<EquipmentLine>.unmodifiable(draft.equipment),
      equipmentNilReason: draft.equipmentNilReason.trim(),
      progressStatus: draft.progressStatus,
      progress: List<BlockProgress>.unmodifiable(draft.progress),
      progressNilReason: draft.progressNilReason.trim(),
      materialsStatus: draft.materialsStatus,
      materials: List<MaterialReceipt>.unmodifiable(draft.materials),
      materialsNilReason: draft.materialsNilReason.trim(),
      weather: draft.weather,
      photos: List<SitePhoto>.unmodifiable(draft.photos),
      notes: draft.notes.trim(),
      supersedesId: supersedesId,
      supersedeReason: draft.supersedeReason.trim(),
    );

    final sealed = build(hashForDpr(build(''), prevHash));
    await _commit(_register.appended(sealed));
    return FileOutcome.filed(sealed, storageProblem: _saveProblem);
  }

  // ------------------------------------------------- the project around it

  Future<void> setProject({
    String? projectName,
    String? contractRef,
    String? contractorName,
    String? clientName,
  }) => _commit(
    _register.copyWith(
      projectName: projectName?.trim(),
      contractRef: contractRef?.trim(),
      contractorName: contractorName?.trim(),
      clientName: clientName?.trim(),
    ),
  );

  /// Adds or renames a scope item. Scope is the project's shape, not a filed
  /// report, so it may change; reports already filed keep the id they named.
  Future<void> saveScopeItem({
    String? id,
    required String ref,
    required String title,
  }) {
    if (title.trim().isEmpty) return Future<void>.value();
    return _commit(
      _register.withScopeItem(
        ScopeItem(id: id ?? newId('s'), ref: ref.trim(), title: title.trim()),
      ),
    );
  }

  Future<void> removeScopeItem(String id) =>
      _commit(_register.withoutScopeItem(id));

  /// Empties the register on this device. There is no copy anywhere else, so
  /// the caller confirms first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _register = Register.empty;
    _saveProblem = null;
    notifyListeners();
  }
}
