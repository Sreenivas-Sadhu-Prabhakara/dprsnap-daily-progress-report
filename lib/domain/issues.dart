/// What is wrong, missing or worth flagging about a filed report.
///
/// Every one of these is printed on the face of the report as well as shown in
/// the app. A defect a client cannot see on the paper they were sent is a
/// defect that will be argued about later, and the whole point of this tool is
/// to make the paper carry its own caveats.
///
/// Nothing here edits or hides anything: a report is filed as it was written,
/// and the defects travel with it.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dpr.dart';
import 'register.dart';

/// How loudly an issue needs to be said.
enum IssueLevel {
  /// Worth knowing, not a defect: no photographs, no weather entry.
  notice,

  /// The report will be weaker evidence because of this: work with no scope,
  /// a quantity with no unit, a head count that does not reconcile.
  warning,

  /// The report should not be relied on as it stands: it records nothing at
  /// all, or its recording time is impossible.
  severe,
}

/// One finding about one report.
class DprIssue {
  const DprIssue({
    required this.level,
    required this.code,
    required this.message,
  });

  final IssueLevel level;

  /// Stable, for tests and for the printed report's own reference.
  final String code;

  /// Written for the person who will read the printed report, not for a
  /// developer.
  final String message;

  @override
  String toString() => '$code: $message';
}

/// Everything wrong with [dpr], in the order a reader should meet it.
///
/// [register] is needed because some findings are about the report's place in
/// the register: whether something supersedes it, and whether the scope it
/// points at still exists.
List<DprIssue> issuesFor(Dpr dpr, Register register) {
  final out = <DprIssue>[];

  void add(IssueLevel level, String code, String message) =>
      out.add(DprIssue(level: level, code: code, message: message));

  // ---- when it was written ------------------------------------------------

  if (dpr.recordedBeforeReportDate) {
    add(
      IssueLevel.severe,
      'recorded-before-report-date',
      'The recording time (${_stamp(dpr)}) is on an earlier calendar day than '
          'the report date (${dpr.reportDate.label}). The app sets the '
          'recording time from the device clock and refuses to file a report '
          'for a future date, so this register has been altered outside the '
          'app, or the device clock was wrong when it was filed.',
    );
  } else if (dpr.filedLate) {
    final days = dpr.daysLate == 1 ? '1 day' : '${dpr.daysLate} days';
    add(
      IssueLevel.warning,
      'filed-late',
      'Filed $days after the report date: recorded ${_stamp(dpr)} for '
          '${dpr.reportDate.label}. It is not a contemporaneous record of that '
          'day.',
    );
  }

  // ---- does it say anything at all ---------------------------------------

  if (dpr.recordsNothing) {
    add(
      IssueLevel.severe,
      'records-nothing',
      'This report records nothing: manpower, equipment, work done and '
          'materials were all left blank. It is NOT a record that there was no '
          'work on ${dpr.reportDate.label} - it is a record that nobody filled '
          'the report in.',
    );
  }

  // ---- manpower -----------------------------------------------------------

  switch (dpr.manpowerStatus) {
    case SectionStatus.notRecorded:
      if (!dpr.recordsNothing) {
        add(
          IssueLevel.warning,
          'manpower-not-recorded',
          'No manpower was recorded. This report does not say how many people '
              'were on site, and it does not say that none were.',
        );
      }
    case SectionStatus.nilOnSite:
      if (dpr.manpowerNilReason.trim().isEmpty) {
        add(
          IssueLevel.warning,
          'manpower-nil-without-reason',
          'The report states no workers were on site but gives no reason. A '
              'nil day without a reason is the hardest kind of day to justify '
              'later.',
        );
      }
    case SectionStatus.recorded:
      if (dpr.headcountVariance != 0) {
        final v = dpr.headcountVariance;
        final direction = v > 0 ? 'more than' : 'fewer than';
        add(
          IssueLevel.warning,
          'headcount-does-not-reconcile',
          'The head count on site is given as ${dpr.headcountOnSite} but the '
              'trades add up to ${dpr.manpowerFromTrades} - '
              '${v.abs()} $direction the trades account for. Both figures are '
              'printed as entered; neither has been adjusted.',
        );
      }
      if (dpr.manpower.every((line) => line.count == 0)) {
        add(
          IssueLevel.warning,
          'manpower-all-zero',
          'Every trade is recorded as zero. If nobody was on site, mark the '
              'section as a nil day with a reason instead - a list of zeroes '
              'and an explicit nil return are read differently.',
        );
      }
  }

  // ---- work done ----------------------------------------------------------

  if (dpr.progressStatus == SectionStatus.notRecorded && !dpr.recordsNothing) {
    add(
      IssueLevel.warning,
      'progress-not-recorded',
      'No work was recorded. This report does not say what was done, and it '
          'does not say that nothing was done.',
    );
  }

  final noScope = <String>[];
  final lostScope = <String>[];
  for (final line in dpr.progress) {
    if (line.scopeItemId.trim().isEmpty) {
      noScope.add('${line.block}: ${line.activity}');
    } else if (register.scopeById(line.scopeItemId) == null) {
      lostScope.add('${line.block}: ${line.activity}');
    }
  }
  if (noScope.isNotEmpty) {
    add(
      IssueLevel.warning,
      'work-without-scope',
      'Work recorded against no scope item: ${noScope.join('; ')}. Work with '
          'no scope cannot be priced or measured against the contract, and is '
          'the usual reason an extra claim has no evidence behind it.',
    );
  }
  if (lostScope.isNotEmpty) {
    add(
      IssueLevel.warning,
      'work-scope-missing-from-project',
      'Work recorded against a scope item that is no longer in the project '
          'list: ${lostScope.join('; ')}. The reference is kept as it was '
          'filed.',
    );
  }

  // ---- materials ----------------------------------------------------------

  final noUnit = <String>[];
  for (final line in dpr.materials) {
    if (!line.quantity.hasUnit) {
      noUnit.add('${line.item} (${line.quantity.amountText})');
    }
  }
  if (noUnit.isNotEmpty) {
    add(
      IssueLevel.warning,
      'material-without-unit',
      'Material received with a quantity but no unit: ${noUnit.join('; ')}. '
          'A bare number cannot be reconciled against a challan. The tool has '
          'not guessed a unit.',
    );
  }

  // ---- weather ------------------------------------------------------------

  if (dpr.weather == null) {
    add(
      IssueLevel.notice,
      'weather-not-recorded',
      'No weather was recorded. Weather in this tool is entered by the person '
          'on site; it is never fetched, so a blank means nobody wrote it down.',
    );
  }

  // ---- photographs --------------------------------------------------------

  if (dpr.photos.isEmpty) {
    add(
      IssueLevel.notice,
      'no-photos',
      'No photographs were attached to this report.',
    );
  } else {
    final without = dpr.photos.length - dpr.photosWithGeotag;
    if (without > 0) {
      add(
        IssueLevel.notice,
        'photos-without-geotag',
        '$without of ${dpr.photos.length} photograph(s) have no position: the '
            'device did not give one, or location was refused. The photographs '
            'are kept; no position has been filled in for them.',
      );
    }
  }

  // ---- its place in the register -----------------------------------------

  final supersededBy = register.dprs
      .where((d) => d.supersedesId == dpr.id)
      .map((d) => d.reportDate.label)
      .toList();
  if (supersededBy.isNotEmpty) {
    add(
      IssueLevel.notice,
      'superseded',
      'A later report supersedes this one. It is kept because the register is '
          'append-only; read the superseding report for the figures that stand.',
    );
  }

  final sameDay = register
      .dprsForDate(dpr.reportDate)
      .where((d) => d.id != dpr.id)
      .length;
  if (sameDay > 0 && dpr.supersedesId == null && supersededBy.isEmpty) {
    add(
      IssueLevel.severe,
      'duplicate-day-unlinked',
      'There is more than one report for ${dpr.reportDate.label} and none of '
          'them says which it replaces. The app refuses to file a second '
          'report for a day unless it names the one it supersedes, so this '
          'register has been altered outside the app.',
    );
  }

  return out;
}

String _stamp(Dpr dpr) {
  final local = dpr.recordedAt.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')} '
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}

/// The worst level among [issues], or null when there are none.
IssueLevel? worstLevel(List<DprIssue> issues) {
  IssueLevel? worst;
  for (final issue in issues) {
    if (worst == null || issue.level.index > worst.index) worst = issue.level;
  }
  return worst;
}
