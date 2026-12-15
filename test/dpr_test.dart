import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('the late-filing flag at the day boundary', () {
    // The whole value of a DPR is that it was written on the day. A report
    // assembled later to support a delay claim is exactly what must not be
    // able to pass itself off as contemporaneous, so this boundary gets
    // tested to the second.
    Dpr at(DateTime recordedAt, {SiteDate on = const SiteDate(2026, 3, 10)}) =>
        sealedDpr(reportDate: on, recordedAt: recordedAt, prevHash: 'x');

    test('the first instant of the report date is contemporaneous', () {
      final dpr = at(DateTime(2026, 3, 10));
      expect(dpr.daysLate, 0);
      expect(dpr.filedLate, isFalse);
      expect(dpr.contemporaneous, isTrue);
      expect(dpr.filingLabel, contains('Contemporaneous'));
    });

    test('one second before midnight is still the same day', () {
      final dpr = at(DateTime(2026, 3, 10, 23, 59, 59, 999));
      expect(dpr.daysLate, 0);
      expect(dpr.filedLate, isFalse);
    });

    test('midnight the next morning is one day late', () {
      final dpr = at(DateTime(2026, 3, 11));
      expect(dpr.daysLate, 1);
      expect(dpr.filedLate, isTrue);
      expect(dpr.contemporaneous, isFalse);
      expect(
        dpr.filingLabel,
        'FILED LATE: recorded 1 day after the report '
        'date.',
      );
    });

    test('five days later is five days late, said in days not hours', () {
      final dpr = at(DateTime(2026, 3, 15, 2));
      expect(dpr.daysLate, 5);
      expect(dpr.filingLabel, contains('5 days after the report date'));
    });

    test('a month boundary is counted on the calendar', () {
      final dpr = at(DateTime(2026, 3, 1, 7), on: const SiteDate(2026, 2, 28));
      expect(dpr.daysLate, 1);
    });

    test('a recording time before the report date is surfaced, not hidden', () {
      // The save path refuses this, so a stored report showing it has been
      // edited outside the app. It must never read as "contemporaneous".
      final dpr = at(DateTime(2026, 3, 9, 18));
      expect(dpr.recordedBeforeReportDate, isTrue);
      expect(dpr.contemporaneous, isFalse);
      expect(dpr.daysLate, 0, reason: 'negative lateness is not lateness');
      expect(dpr.filingLabel, contains('RECORDING TIME EARLIER'));
    });
  });

  group('an empty report is not a day of no work', () {
    test('nothing recorded reads as nothing recorded', () {
      final dpr = sealedDpr(
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime(2026, 3, 10, 18),
        prevHash: 'x',
        manpowerStatus: SectionStatus.notRecorded,
        manpower: const <ManpowerLine>[],
        equipmentStatus: SectionStatus.notRecorded,
        equipment: const <EquipmentLine>[],
        progressStatus: SectionStatus.notRecorded,
        progress: const <BlockProgress>[],
        materialsStatus: SectionStatus.notRecorded,
        materials: const <MaterialReceipt>[],
      );
      expect(dpr.recordsNothing, isTrue);
      expect(
        dpr.declaresNilDay,
        isFalse,
        reason: 'silence is not a nil return',
      );
    });

    test('an explicit nil day is the opposite claim, not the same one', () {
      final dpr = sealedDpr(
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime(2026, 3, 10, 18),
        prevHash: 'x',
        manpowerStatus: SectionStatus.nilOnSite,
        manpower: const <ManpowerLine>[],
        manpowerNilReason: 'continuous rain from 06:00, site flooded',
        progressStatus: SectionStatus.nilOnSite,
        progress: const <BlockProgress>[],
        progressNilReason: 'no access to the work face',
        equipmentStatus: SectionStatus.notRecorded,
        equipment: const <EquipmentLine>[],
        materialsStatus: SectionStatus.notRecorded,
        materials: const <MaterialReceipt>[],
      );
      expect(dpr.declaresNilDay, isTrue);
      expect(dpr.recordsNothing, isFalse);
    });

    test('the two statuses say different things in words', () {
      expect(
        SectionStatus.notRecorded.headline('manpower'),
        contains('NOT RECORDED'),
      );
      expect(
        SectionStatus.notRecorded.headline('manpower'),
        contains('not a record that there was none'),
      );
      expect(SectionStatus.nilOnSite.headline('manpower'), contains('NIL'));
      expect(
        SectionStatus.nilOnSite.headline('manpower'),
        contains('states there was no manpower on site'),
      );
    });

    test('an unknown stored status becomes "not recorded", never "nil"', () {
      // Reading a damaged or future document must not invent the claim that
      // nobody was on site.
      expect(
        SectionStatus.fromCode('something-else'),
        SectionStatus.notRecorded,
      );
      expect(SectionStatus.fromCode(null), SectionStatus.notRecorded);
      expect(SectionStatus.fromCode(7), SectionStatus.notRecorded);
      expect(SectionStatus.fromCode('nil'), SectionStatus.nilOnSite);
    });
  });

  group('manpower reconciliation', () {
    Dpr withTrades(List<ManpowerLine> lines, {int? headcount}) => sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 18),
      prevHash: 'x',
      manpower: lines,
      headcountOnSite: headcount,
    );

    test('the trades add up to the head count', () {
      final dpr = withTrades(const <ManpowerLine>[
        ManpowerLine(trade: 'mason', count: 6),
        ManpowerLine(trade: 'bar bender', count: 4),
        ManpowerLine(trade: 'helper', count: 12),
      ], headcount: 22);
      expect(dpr.manpowerFromTrades, 22);
      expect(dpr.headcountVariance, 0);
      expect(dpr.effectiveHeadcount, 22);
    });

    test('a stated head count that does not reconcile keeps both figures', () {
      final dpr = withTrades(const <ManpowerLine>[
        ManpowerLine(trade: 'mason', count: 6),
        ManpowerLine(trade: 'helper', count: 12),
      ], headcount: 22);
      expect(dpr.manpowerFromTrades, 18);
      expect(dpr.headcountVariance, 4);
      expect(
        dpr.effectiveHeadcount,
        22,
        reason: 'the stated gate figure is what the report stands behind',
      );
    });

    test('fewer at the gate than in the trades is a negative variance', () {
      final dpr = withTrades(const <ManpowerLine>[
        ManpowerLine(trade: 'mason', count: 6),
        ManpowerLine(trade: 'helper', count: 12),
      ], headcount: 15);
      expect(dpr.headcountVariance, -3);
    });

    test('with no stated head count the trades are the head count', () {
      final dpr = withTrades(const <ManpowerLine>[
        ManpowerLine(trade: 'mason', count: 6),
        ManpowerLine(trade: 'helper', count: 12),
      ]);
      expect(dpr.headcountVariance, 0, reason: 'nothing to reconcile against');
      expect(dpr.effectiveHeadcount, 18);
    });

    test('a trade recorded as zero is kept as a line', () {
      // "The bar benders did not turn up" is worth recording as a zero, and
      // is not the same as leaving the trade out.
      final dpr = withTrades(const <ManpowerLine>[
        ManpowerLine(trade: 'mason', count: 6),
        ManpowerLine(trade: 'bar bender', count: 0, note: 'did not report'),
      ]);
      expect(dpr.manpower.length, 2);
      expect(dpr.manpowerFromTrades, 6);
    });
  });

  group('a draft cannot carry a recording time', () {
    // Structural, not a convention: DprDraft has no recordedAt field, so a
    // screen, an import or a test cannot offer the register one, and this
    // would not compile if one were added. The only clock read is inside
    // RegisterStore.fileDpr, which store_test.dart holds to it.

    test('a section marked recorded with no lines is refused', () {
      final draft = DprDraft(
        reportDate: const SiteDate(2026, 3, 10),
        preparedBy: 'R. Nair',
        manpowerStatus: SectionStatus.recorded,
      );
      expect(draft.blockingProblem, contains('no lines'));
    });

    test('a report has to say who prepared it', () {
      final draft = DprDraft(reportDate: const SiteDate(2026, 3, 10));
      expect(draft.blockingProblem, contains('who prepared it'));
    });

    test('a correction has to say what was wrong', () {
      final draft = DprDraft(
        reportDate: const SiteDate(2026, 3, 10),
        preparedBy: 'R. Nair',
        supersedesId: 'd-1',
      );
      expect(draft.blockingProblem, contains('must say why'));
    });

    test('more photographs than the register will hold is refused', () {
      final draft = DprDraft(
        reportDate: const SiteDate(2026, 3, 10),
        preparedBy: 'R. Nair',
        photos: List<SitePhoto>.generate(
          maxPhotosPerReport + 1,
          (i) => SitePhoto(
            id: 'p-$i',
            bytesBase64: tinyJpegBase64,
            takenAt: DateTime(2026, 3, 10, 9),
          ),
        ),
      );
      expect(draft.blockingProblem, contains('at most $maxPhotosPerReport'));
    });

    test('a complete draft has nothing blocking it', () {
      final draft = DprDraft(
        reportDate: const SiteDate(2026, 3, 10),
        preparedBy: 'R. Nair',
        manpowerStatus: SectionStatus.nilOnSite,
        manpowerNilReason: 'rain',
      );
      expect(draft.blockingProblem, isNull);
    });
  });

  group('storage', () {
    test('a filed report round-trips with every field', () {
      final dpr = sealedDpr(
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime.utc(2026, 3, 10, 13),
        prevHash: 'abc',
        headcountOnSite: 15,
        notes: 'client representative visited at 11:00',
        photos: <SitePhoto>[
          SitePhoto(
            id: 'p-1',
            bytesBase64: tinyJpegBase64,
            takenAt: DateTime.utc(2026, 3, 10, 9),
            caption: 'bay 3 reinforcement before pour',
            geotag: Geotag(
              latMicro: 12971599,
              lonMicro: 77594566,
              accuracyMetres: 8,
              at: DateTime.utc(2026, 3, 10, 9),
            ),
          ),
        ],
      );
      final back = Dpr.fromJson(dpr.toJson())!;
      expect(back.id, dpr.id);
      expect(back.reportDate, dpr.reportDate);
      expect(back.recordedAt.toUtc(), dpr.recordedAt.toUtc());
      expect(back.entryHash, dpr.entryHash);
      expect(back.prevHash, 'abc');
      expect(back.canonicalVersion, dprCanonicalVersionV1);
      expect(back.headcountOnSite, 15);
      expect(back.manpower.first.trade, 'mason');
      expect(back.equipment.first.hoursTenths, 65);
      expect(back.progress.first.scopeItemId, 's-1');
      expect(back.materials.first.quantity.unit, 'bag');
      expect(back.weather!.rainfallTenthsMm, 42);
      expect(back.photos.single.caption, 'bay 3 reinforcement before pour');
      expect(back.photos.single.geotag!.latMicro, 12971599);
      expect(back.notes, 'client representative visited at 11:00');
    });

    test('a record with no usable date or recording time is dropped', () {
      expect(Dpr.fromJson(null), isNull);
      expect(Dpr.fromJson(<String, dynamic>{'id': 'd-1'}), isNull);
      expect(
        Dpr.fromJson(<String, dynamic>{
          'id': 'd-1',
          'reportDate': 'not a date',
          'recordedAt': '2026-03-10T13:00:00Z',
        }),
        isNull,
      );
    });

    test('a bad hash is kept, not hidden', () {
      // Dropping an entry whose hash does not verify would hide exactly the
      // failure the chain exists to expose.
      final raw = sealedDpr(
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime.utc(2026, 3, 10, 13),
        prevHash: 'abc',
      ).toJson();
      raw['entryHash'] = 'deadbeef';
      expect(Dpr.fromJson(raw)!.entryHash, 'deadbeef');
    });
  });

  test('a geotag prints as degrees without floating point drift', () {
    final tag = Geotag(
      latMicro: 12971599,
      lonMicro: -77594566,
      accuracyMetres: 8,
      at: DateTime.utc(2026, 3, 10, 9),
    );
    expect(tag.latText, '12.971599');
    expect(tag.lonText, '-77.594566');
    expect(tag.label, '12.971599, -77.594566 (+/- 8 m)');
  });

  test('equipment hours print in tenths', () {
    expect(
      const EquipmentLine(
        name: 'excavator',
        count: 1,
        hoursTenths: 65,
      ).hoursText,
      '6.5',
    );
    expect(
      const EquipmentLine(name: 'crane', count: 1, hoursTenths: 80).hoursText,
      '8',
    );
    expect(
      const EquipmentLine(name: 'crane', count: 1, hoursTenths: 0).hoursText,
      '0',
    );
  });

  test('weather figures print in the units they were entered in', () {
    const w = Weather(
      condition: 'Heavy rain',
      rainfallTenthsMm: 425,
      workStoppedTenthsHour: 35,
    );
    expect(w.rainfallText, '42.5 mm');
    expect(w.stoppageText, '3.5 h');
  });
}
