/// Taking the register out of the app: a summary sheet, a full backup, and
/// the one short text that defends against the chain's known blind spot.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dart:convert';

import 'dates.dart';
import 'register.dart';

/// RFC 4180 quoting: wrap in quotes when the value holds a comma, a quote or a
/// line break, and double any quote inside.
String csvCell(String value) {
  if (value.contains(RegExp('[",\r\n]'))) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

String _row(List<String> cells) => '${cells.map(csvCell).join(',')}\r\n';

/// One row per filed report. The figures, not the photographs: this is the
/// sheet a PM opens in a spreadsheet to see the shape of a month.
String registerCsv(Register register) {
  final b = StringBuffer();
  b.write(
    _row(const <String>[
      'report_date',
      'recorded_at_local',
      'filed_late',
      'days_late',
      'prepared_by',
      'manpower_status',
      'manpower_nil_reason',
      'head_count_stated',
      'head_count_from_trades',
      'head_count_variance',
      'equipment_status',
      'work_status',
      'materials_status',
      'weather',
      'rainfall_mm',
      'work_stopped_hours',
      'photos',
      'photos_with_position',
      'supersedes_report_date',
      'entry_sha256',
    ]),
  );
  final superseded = register.supersededIds;
  for (final dpr in register.dprs) {
    final target = dpr.supersedesId == null
        ? null
        : register.dprById(dpr.supersedesId!);
    b.write(
      _row(<String>[
        dpr.reportDate.iso,
        stampLabel(dpr.recordedAt),
        dpr.filedLate ? 'yes' : 'no',
        '${dpr.daysLate}',
        dpr.preparedBy,
        dpr.manpowerStatus.code,
        dpr.manpowerNilReason,
        dpr.headcountOnSite?.toString() ?? '',
        '${dpr.manpowerFromTrades}',
        dpr.headcountOnSite == null ? '' : '${dpr.headcountVariance}',
        dpr.equipmentStatus.code,
        dpr.progressStatus.code,
        dpr.materialsStatus.code,
        dpr.weather?.condition ?? '',
        dpr.weather == null ? '' : dpr.weather!.rainfallText,
        dpr.weather == null ? '' : dpr.weather!.stoppageText,
        '${dpr.photos.length}',
        '${dpr.photosWithGeotag}',
        target?.reportDate.iso ?? '',
        dpr.entryHash,
      ]),
    );
    if (superseded.contains(dpr.id)) {
      // Visible in the sheet too, so a reader of the CSV does not add up a
      // report that a later one replaced.
      b.write(
        _row(<String>[
          '',
          'superseded by a later report',
          ...List<String>.filled(18, ''),
        ]),
      );
    }
  }
  return b.toString();
}

/// The whole register, photographs and all, as the app stores it. The only
/// backup there is: the register lives on this device and nowhere else.
String backupJson(Register register) =>
    const JsonEncoder.withIndent('  ').convert(register.toJson());

/// The short text to send the client - by mail, by message, on paper - every
/// week or at every milestone.
///
/// This is the defence against the one thing the chain cannot see. Deleting
/// reports from the end of the register leaves a chain that still verifies, so
/// the count and the head hash have to live somewhere outside the register.
/// Once a client holds this receipt, a later register that is shorter, or that
/// has a different hash against a date in it, is visibly not the same register.
String chainReceiptText(Register register, DateTime at) {
  final chain = verifyRegisterChain(register);
  final b = StringBuffer();
  b.writeln('DPRsnap register receipt');
  if (register.projectName.isNotEmpty) {
    b.writeln('Project: ${register.projectName}');
  }
  if (register.contractRef.isNotEmpty) {
    b.writeln('Contract: ${register.contractRef}');
  }
  b.writeln('Issued: ${stampLabel(at)}');
  b.writeln('Reports filed: ${chain.entryCount}');
  b.writeln('Register head sha256: ${chain.headHash}');
  b.writeln('Chain check: ${chain.headline}');
  b.writeln('');
  b.writeln('Report date   filed            sha256 (first 12)');
  for (final dpr in register.dprs) {
    final late = dpr.filedLate ? 'late +${dpr.daysLate}d' : 'same day';
    b.writeln(
      '${dpr.reportDate.iso}    ${late.padRight(16)} '
      '${shortHead(dpr.entryHash)}',
    );
  }
  b.writeln('');
  b.writeln(
    'Keep this receipt. Each report carries the sha256 of the one '
    'before it, so altering or reordering any report already filed breaks '
    'the chain and the app names the report it breaks at. The chain cannot '
    'detect reports deleted from the end, which is what this receipt is '
    'for: compare the count and the head above with what the register shows '
    'later. The chain says nothing about who wrote the register, or whether '
    'what it records is true.',
  );
  return b.toString();
}

/// The filename to offer for an export.
///
/// Deliberately carries no project name, no site name, no person and no
/// client: a filename travels through file pickers, chat previews and backup
/// indexes, and this register is about named workers on a named site.
String exportFileName(String kind, String extension) =>
    'dprsnap-$kind.$extension';

/// The filename for one printed report: its position in the register, which
/// identifies it to anyone holding the register and to nobody else.
String reportFileName(int serial) => 'dprsnap-report-$serial.html';
