import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/domain/issues.dart';
import 'package:dprsnap/domain/quantity.dart';
import 'package:dprsnap/domain/register.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  final project = Register.empty.copyWith(
    projectName: 'Lakeside Block B',
    scope: const <ScopeItem>[
      ScopeItem(id: 's-1', ref: 'BOQ 4.2', title: 'RCC slab works'),
    ],
  );

  List<String> codesFor(Dpr dpr, {Register? register}) => issuesFor(
    dpr,
    register ?? project.appended(dpr),
  ).map((i) => i.code).toList();

  DprIssue issue(Dpr dpr, String code, {Register? register}) => issuesFor(
    dpr,
    register ?? project.appended(dpr),
  ).firstWhere((i) => i.code == code);

  Dpr straight({
    SiteDate on = const SiteDate(2026, 3, 10),
    DateTime? recordedAt,
    SectionStatus manpowerStatus = SectionStatus.recorded,
    List<ManpowerLine> manpower = const <ManpowerLine>[
      ManpowerLine(trade: 'mason', count: 6),
      ManpowerLine(trade: 'helper', count: 9),
    ],
    String manpowerNilReason = '',
    int? headcountOnSite = 15,
    SectionStatus progressStatus = SectionStatus.recorded,
    List<BlockProgress> progress = const <BlockProgress>[
      BlockProgress(
        block: 'Tower B',
        activity: 'slab reinforcement',
        scopeItemId: 's-1',
      ),
    ],
    SectionStatus materialsStatus = SectionStatus.recorded,
    List<MaterialReceipt> materials = const <MaterialReceipt>[
      MaterialReceipt(
        item: 'cement',
        quantity: Quantity(thousandths: 200000, unit: 'bag'),
      ),
    ],
    Weather? weather = const Weather(condition: 'Clear'),
    List<SitePhoto> photos = const <SitePhoto>[],
    String id = 'd-1',
  }) => sealedDpr(
    id: id,
    reportDate: on,
    recordedAt: recordedAt ?? DateTime(on.year, on.month, on.day, 18),
    prevHash: chainGenesis,
    manpowerStatus: manpowerStatus,
    manpower: manpower,
    manpowerNilReason: manpowerNilReason,
    headcountOnSite: headcountOnSite,
    progressStatus: progressStatus,
    progress: progress,
    materialsStatus: materialsStatus,
    materials: materials,
    weather: weather,
    photos: photos,
  );

  test('a complete, contemporaneous report raises only the photo notice', () {
    expect(codesFor(straight()), <String>['no-photos']);
  });

  group('contemporaneity', () {
    test('a late report is flagged with the number of days', () {
      final dpr = straight(recordedAt: DateTime(2026, 3, 13, 11));
      final found = issue(dpr, 'filed-late');
      expect(found.level, IssueLevel.warning);
      expect(found.message, contains('Filed 3 days after the report date'));
      expect(found.message, contains('not a contemporaneous record'));
    });

    test('one day late says "1 day", not "1 days"', () {
      final dpr = straight(recordedAt: DateTime(2026, 3, 11));
      expect(issue(dpr, 'filed-late').message, contains('Filed 1 day after'));
    });

    test('an impossible recording time is severe and explains itself', () {
      final dpr = straight(recordedAt: DateTime(2026, 3, 8, 9));
      final found = issue(dpr, 'recorded-before-report-date');
      expect(found.level, IssueLevel.severe);
      expect(found.message, contains('altered outside the app'));
      expect(
        codesFor(dpr),
        isNot(contains('filed-late')),
        reason: 'the stronger finding replaces the weaker one',
      );
    });
  });

  group('an empty report never reads as a day of no work', () {
    final empty = sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 18),
      prevHash: chainGenesis,
      manpowerStatus: SectionStatus.notRecorded,
      manpower: const <ManpowerLine>[],
      equipmentStatus: SectionStatus.notRecorded,
      equipment: const <EquipmentLine>[],
      progressStatus: SectionStatus.notRecorded,
      progress: const <BlockProgress>[],
      materialsStatus: SectionStatus.notRecorded,
      materials: const <MaterialReceipt>[],
      weather: null,
    );

    test('it is called out as severe, in those words', () {
      final found = issue(empty, 'records-nothing');
      expect(found.level, IssueLevel.severe);
      expect(found.message, contains('NOT a record that there was no work'));
      expect(found.message, contains('nobody filled the report in'));
    });

    test('and it does not then repeat itself section by section', () {
      final codes = codesFor(empty);
      expect(codes, contains('records-nothing'));
      expect(codes, isNot(contains('manpower-not-recorded')));
      expect(codes, isNot(contains('progress-not-recorded')));
    });

    test('a report with some sections filled flags the blank ones', () {
      final dpr = straight(
        manpowerStatus: SectionStatus.notRecorded,
        manpower: const <ManpowerLine>[],
        headcountOnSite: null,
      );
      final found = issue(dpr, 'manpower-not-recorded');
      expect(found.message, contains('does not say that none were'));
    });

    test('an explicit nil day is not flagged as unrecorded', () {
      final dpr = straight(
        manpowerStatus: SectionStatus.nilOnSite,
        manpower: const <ManpowerLine>[],
        manpowerNilReason: 'continuous rain, site flooded',
        headcountOnSite: null,
      );
      final codes = codesFor(dpr);
      expect(codes, isNot(contains('manpower-not-recorded')));
      expect(codes, isNot(contains('manpower-nil-without-reason')));
    });

    test('a nil day with no reason is flagged', () {
      final dpr = straight(
        manpowerStatus: SectionStatus.nilOnSite,
        manpower: const <ManpowerLine>[],
        headcountOnSite: null,
      );
      expect(
        issue(dpr, 'manpower-nil-without-reason').message,
        contains('hardest kind of day to justify'),
      );
    });

    test('a list of zeroes is pushed towards being an explicit nil return', () {
      final dpr = straight(
        manpower: const <ManpowerLine>[
          ManpowerLine(trade: 'mason', count: 0),
          ManpowerLine(trade: 'helper', count: 0),
        ],
        headcountOnSite: null,
      );
      expect(
        issue(dpr, 'manpower-all-zero').message,
        contains('read differently'),
      );
    });
  });

  group('manpower that does not reconcile', () {
    test('names both figures and the difference', () {
      final dpr = straight(headcountOnSite: 22);
      final found = issue(dpr, 'headcount-does-not-reconcile');
      expect(found.level, IssueLevel.warning);
      expect(found.message, contains('given as 22'));
      expect(found.message, contains('add up to 15'));
      expect(found.message, contains('7 more than'));
      expect(found.message, contains('neither has been adjusted'));
    });

    test('fewer at the gate reads as fewer', () {
      expect(
        issue(
          straight(headcountOnSite: 11),
          'headcount-does-not-reconcile',
        ).message,
        contains('4 fewer than'),
      );
    });

    test('agreeing figures raise nothing', () {
      expect(
        codesFor(straight(headcountOnSite: 15)),
        isNot(contains('headcount-does-not-reconcile')),
      );
    });
  });

  group('work recorded against no scope', () {
    test('is flagged and the work is named', () {
      final dpr = straight(
        progress: const <BlockProgress>[
          BlockProgress(block: 'Tower B', activity: 'slab reinforcement'),
          BlockProgress(
            block: 'Pump house',
            activity: 'excavation',
            scopeItemId: 's-1',
          ),
        ],
      );
      final found = issue(dpr, 'work-without-scope');
      expect(found.level, IssueLevel.warning);
      expect(found.message, contains('Tower B: slab reinforcement'));
      expect(found.message, isNot(contains('Pump house')));
      expect(found.message, contains('cannot be priced'));
    });

    test('work against a scope item since removed is flagged separately', () {
      final dpr = straight(
        progress: const <BlockProgress>[
          BlockProgress(
            block: 'Tower B',
            activity: 'slab reinforcement',
            scopeItemId: 's-gone',
          ),
        ],
      );
      final found = issue(dpr, 'work-scope-missing-from-project');
      expect(found.message, contains('no longer in the project list'));
      expect(found.message, contains('kept as it was filed'));
      expect(codesFor(dpr), isNot(contains('work-without-scope')));
    });
  });

  group('materials', () {
    test('a quantity with no unit is flagged and not guessed', () {
      final dpr = straight(
        materials: const <MaterialReceipt>[
          MaterialReceipt(
            item: 'river sand',
            quantity: Quantity(thousandths: 12000, unit: ''),
          ),
          MaterialReceipt(
            item: 'cement',
            quantity: Quantity(thousandths: 200000, unit: 'bag'),
          ),
        ],
      );
      final found = issue(dpr, 'material-without-unit');
      expect(found.level, IssueLevel.warning);
      expect(found.message, contains('river sand (12)'));
      expect(found.message, isNot(contains('cement')));
      expect(found.message, contains('has not guessed'));
    });

    test('units present raise nothing', () {
      expect(codesFor(straight()), isNot(contains('material-without-unit')));
    });
  });

  group('weather and photographs', () {
    test('no weather is a notice that says why a blank is a blank', () {
      final found = issue(straight(weather: null), 'weather-not-recorded');
      expect(found.level, IssueLevel.notice);
      expect(found.message, contains('never fetched'));
    });

    test('photographs with no position are counted, not hidden', () {
      final dpr = straight(
        photos: <SitePhoto>[
          SitePhoto(
            id: 'p-1',
            bytesBase64: tinyJpegBase64,
            takenAt: DateTime(2026, 3, 10, 9),
            geotag: Geotag(
              latMicro: 12971599,
              lonMicro: 77594566,
              accuracyMetres: 8,
              at: DateTime(2026, 3, 10, 9),
            ),
          ),
          SitePhoto(
            id: 'p-2',
            bytesBase64: tinyJpegBase64,
            takenAt: DateTime(2026, 3, 10, 10),
          ),
        ],
      );
      final found = issue(dpr, 'photos-without-geotag');
      expect(found.message, contains('1 of 2 photograph(s) have no position'));
      expect(found.message, contains('no position has been filled in'));
    });
  });

  group('a report\'s place in the register', () {
    test('a superseded report says a later one replaces it', () {
      final first = straight(id: 'd-1');
      final second = sealedDpr(
        id: 'd-2',
        reportDate: const SiteDate(2026, 3, 10),
        recordedAt: DateTime(2026, 3, 10, 20),
        prevHash: first.entryHash,
        supersedesId: 'd-1',
        supersedeReason: 'helper count wrong',
      );
      final register = project.appended(first).appended(second);

      expect(codesFor(first, register: register), contains('superseded'));
      expect(
        issue(first, 'superseded', register: register).message,
        contains('append-only'),
      );
      expect(
        codesFor(second, register: register),
        isNot(contains('superseded')),
      );
      expect(
        codesFor(second, register: register),
        isNot(contains('duplicate-day-unlinked')),
      );
    });

    test('two unlinked reports for one day is severe', () {
      // The save path refuses this, so it only appears in a register that was
      // altered outside the app - and then it must be shouted about.
      final first = straight(id: 'd-1');
      final second = straight(id: 'd-2');
      final register = project.appended(first).appended(second);

      final found = issue(first, 'duplicate-day-unlinked', register: register);
      expect(found.level, IssueLevel.severe);
      expect(found.message, contains('altered outside the app'));
    });
  });

  test('worstLevel picks the loudest', () {
    expect(worstLevel(const <DprIssue>[]), isNull);
    expect(
      worstLevel(const <DprIssue>[
        DprIssue(level: IssueLevel.notice, code: 'a', message: 'a'),
        DprIssue(level: IssueLevel.severe, code: 'b', message: 'b'),
        DprIssue(level: IssueLevel.warning, code: 'c', message: 'c'),
      ]),
      IssueLevel.severe,
    );
  });
}
