import 'dart:convert';

import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/domain/export.dart';
import 'package:dprsnap/domain/register.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('csvCell', () {
    test('quotes only what needs quoting, and doubles inner quotes', () {
      expect(csvCell('mason'), 'mason');
      expect(csvCell('mason, helper'), '"mason, helper"');
      expect(csvCell('bay "3"'), '"bay ""3"""');
      expect(csvCell('line one\nline two'), '"line one\nline two"');
    });
  });

  group('registerCsv', () {
    test('one row per report, with both dates and the lateness', () {
      final register = chainedRegister(2).appended(
        sealedDpr(
          id: 'd-late',
          reportDate: const SiteDate(2026, 3, 12),
          recordedAt: DateTime(2026, 3, 16, 9),
          prevHash: chainedRegister(2).headHash,
        ),
      );
      final lines = const LineSplitter().convert(registerCsv(register));

      expect(
        lines.first,
        startsWith(
          'report_date,recorded_at_local,'
          'filed_late,days_late,',
        ),
      );
      expect(lines.length, 4, reason: 'a header and three reports');
      expect(lines[1], contains('2026-03-10'));
      expect(lines[1], contains(',no,0,'));
      expect(lines[3], contains('2026-03-12'));
      expect(lines[3], contains(',yes,4,'));
    });

    test('the status columns carry the nil-versus-blank distinction', () {
      final register = Register.empty.appended(
        sealedDpr(
          reportDate: const SiteDate(2026, 3, 10),
          recordedAt: DateTime(2026, 3, 10, 18),
          prevHash: chainGenesis,
          manpowerStatus: SectionStatus.nilOnSite,
          manpower: const <ManpowerLine>[],
          manpowerNilReason: 'site flooded',
          progressStatus: SectionStatus.notRecorded,
          progress: const <BlockProgress>[],
        ),
      );
      final row = const LineSplitter().convert(registerCsv(register))[1];
      expect(row, contains('nil'));
      expect(row, contains('not_recorded'));
      expect(row, contains('site flooded'));
    });

    test('a superseded report is marked in the sheet too', () {
      final first = sealedDpr(
        id: 'd-1',
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime(2026, 3, 10, 18),
        prevHash: chainGenesis,
      );
      final register = Register.empty
          .appended(first)
          .appended(
            sealedDpr(
              id: 'd-2',
              reportDate: const SiteDate(2026, 3, 10),
              recordedAt: DateTime(2026, 3, 10, 20),
              prevHash: first.entryHash,
              supersedesId: 'd-1',
              supersedeReason: 'count wrong',
            ),
          );
      final csv = registerCsv(register);
      expect(csv, contains('superseded by a later report'));
      expect(csv, contains('2026-03-10'));
    });

    test('a quantity with no unit is not quietly given one', () {
      // The CSV is what a PM pastes into a claim annexure, so the gap has to
      // travel with it.
      final register = chainedRegister(1);
      expect(registerCsv(register), isNot(contains('nos')));
    });
  });

  test('the backup is the whole register, readable and re-openable', () {
    final register = chainedRegister(3);
    final json = backupJson(register);
    expect(json, contains('"projectName": "Lakeside Block B"'));

    final reopened = Register.fromJson(jsonDecode(json) as Object?);
    expect(reopened.dprs.length, 3);
    expect(
      verifyRegisterChain(reopened).status,
      ChainStatus.intact,
      reason: 'a backup that does not verify is not a backup',
    );
  });

  group('the chain receipt', () {
    test('carries the count and the head, which truncation cannot fake', () {
      final register = chainedRegister(4);
      final receipt = chainReceiptText(register, DateTime(2026, 3, 14, 9));
      expect(receipt, contains('Reports filed: 4'));
      expect(receipt, contains('Register head sha256: ${register.headHash}'));
      expect(receipt, contains('Chain intact across 4 report(s)'));
      expect(receipt, contains('2026-03-10'));
      expect(receipt, contains('same day'));
      expect(receipt, contains('cannot detect reports deleted from the end'));
    });

    test('marks the late ones', () {
      final register = Register.empty.appended(
        sealedDpr(
          reportDate: const SiteDate(2026, 3, 10),
          recordedAt: DateTime(2026, 3, 13, 9),
          prevHash: chainGenesis,
        ),
      );
      expect(
        chainReceiptText(register, DateTime(2026, 3, 14)),
        contains('late +3d'),
      );
    });

    test('a broken chain is reported in the receipt, not hidden', () {
      final register = chainedRegister(2);
      final raw = register.toJson();
      (raw['dprs'] as List)[0]['notes'] = 'changed';
      final tampered = Register.fromJson(raw);
      expect(
        chainReceiptText(tampered, DateTime(2026, 3, 14)),
        contains('CHAIN BROKEN'),
      );
    });
  });

  group('filenames carry no identifiers', () {
    test('an export is named after the tool and the kind, nothing else', () {
      expect(exportFileName('register', 'csv'), 'dprsnap-register.csv');
      expect(exportFileName('backup', 'json'), 'dprsnap-backup.json');
    });

    test('a report is named by its position in the register', () {
      // Not by site, person, client or date: a filename travels through file
      // pickers, chat previews and backup indexes, and this register is about
      // named workers on a named site.
      expect(reportFileName(7), 'dprsnap-report-7.html');
      for (final name in <String>[
        exportFileName('register', 'csv'),
        exportFileName('backup', 'json'),
        reportFileName(7),
      ]) {
        expect(name, matches(RegExp(r'^dprsnap-[a-z]+-?\d*\.[a-z]+$')));
      }
    });
  });
}
