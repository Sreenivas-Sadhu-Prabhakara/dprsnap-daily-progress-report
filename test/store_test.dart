import 'package:dprsnap/data/register_repository.dart';
import 'package:dprsnap/data/register_store.dart';
import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/domain/quantity.dart';
import 'package:dprsnap/domain/register.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The save path is the only door into the register, so these tests are about
/// what it refuses as much as what it accepts.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RegisterStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = RegisterStore(
      RegisterRepository(await SharedPreferences.getInstance()),
    );
    await store.setProject(projectName: 'Lakeside Block B');
    await store.saveScopeItem(
      id: 's-1',
      ref: 'BOQ 4.2',
      title: 'RCC slab works',
    );
  });

  tearDown(() => store.dispose());

  DprDraft draftFor(SiteDate date, {String? supersedes, String reason = ''}) =>
      DprDraft(
        reportDate: date,
        preparedBy: 'R. Nair, site engineer',
        manpowerStatus: SectionStatus.recorded,
        manpower: const <ManpowerLine>[
          ManpowerLine(trade: 'mason', count: 6),
          ManpowerLine(trade: 'helper', count: 9),
        ],
        headcountOnSite: 15,
        progressStatus: SectionStatus.recorded,
        progress: const <BlockProgress>[
          BlockProgress(
            block: 'Tower B, 4th floor',
            activity: 'slab reinforcement, bay 3',
            scopeItemId: 's-1',
          ),
        ],
        supersedesId: supersedes,
        supersedeReason: reason,
      );

  SiteDate today() => SiteDate.from(DateTime.now());

  group('the recording time comes from the device, inside the save path', () {
    test('it is stamped close to now, and no caller supplied it', () async {
      final before = DateTime.now();
      final outcome = await store.fileDpr(draftFor(today()));
      final after = DateTime.now();

      expect(outcome.wasFiled, isTrue, reason: outcome.refusedBecause ?? '');
      final filed = outcome.filed!;
      expect(
        filed.recordedAt.isBefore(before.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(
        filed.recordedAt.isAfter(after.add(const Duration(seconds: 1))),
        isFalse,
      );
      expect(
        filed.contemporaneous,
        isTrue,
        reason: 'a report filed today for today is contemporaneous',
      );
    });

    test(
      'a report for a day in the past is accepted and marked filed late',
      () async {
        // Filing late is allowed - sometimes it is the only honest option - but
        // it is never allowed to look contemporaneous.
        final threeDaysAgo = SiteDate.from(
          DateTime.now().subtract(const Duration(days: 3)),
        );
        final outcome = await store.fileDpr(draftFor(threeDaysAgo));
        expect(outcome.wasFiled, isTrue, reason: outcome.refusedBecause ?? '');
        expect(outcome.filed!.filedLate, isTrue);
        expect(outcome.filed!.daysLate, 3);
        expect(outcome.filed!.filingLabel, contains('FILED LATE'));
      },
    );

    test('a report for a day in the future is refused outright', () async {
      final tomorrow = SiteDate.from(
        DateTime.now().add(const Duration(days: 1)),
      );
      final outcome = await store.fileDpr(draftFor(tomorrow));
      expect(outcome.wasFiled, isFalse);
      expect(outcome.refusedBecause, contains('later than today'));
      expect(store.register.dprs, isEmpty);
    });

    test('the recording time is never earlier than the report date', () async {
      for (final back in <int>[0, 1, 7, 90]) {
        final date = SiteDate.from(
          DateTime.now().subtract(Duration(days: back)),
        );
        final outcome = await store.fileDpr(
          draftFor(
            date,
            supersedes: store.register.standingDprFor(date)?.id,
            reason: 'retry',
          ),
        );
        expect(outcome.wasFiled, isTrue, reason: outcome.refusedBecause ?? '');
        expect(outcome.filed!.recordedBeforeReportDate, isFalse);
      }
    });
  });

  group('two reports for the same date', () {
    test(
      'the second is refused unless it names the one it supersedes',
      () async {
        final date = today();
        final first = await store.fileDpr(draftFor(date));
        expect(first.wasFiled, isTrue);

        final second = await store.fileDpr(draftFor(date));
        expect(second.wasFiled, isFalse);
        expect(second.refusedBecause, contains('already been filed'));
        expect(second.refusedBecause, contains('append-only'));
        expect(
          store.register.dprs.length,
          1,
          reason: 'a refused draft leaves the register untouched',
        );
      },
    );

    test('a correction that names it is accepted, and both are kept', () async {
      final date = today();
      final first = (await store.fileDpr(draftFor(date))).filed!;
      final second = await store.fileDpr(
        draftFor(
          date,
          supersedes: first.id,
          reason: 'helper count was 9, the gate register says 12',
        ),
      );

      expect(second.wasFiled, isTrue, reason: second.refusedBecause ?? '');
      expect(
        store.register.dprs.length,
        2,
        reason: 'the original is never deleted or edited',
      );
      expect(store.register.dprById(first.id), isNotNull);
      expect(store.register.supersededIds, <String>{first.id});
      expect(store.register.standingDprFor(date)!.id, second.filed!.id);
      expect(verifyRegisterChain(store.register).status, ChainStatus.intact);
    });

    test('a third report must supersede the one that now stands', () async {
      final date = today();
      final first = (await store.fileDpr(draftFor(date))).filed!;
      final second = (await store.fileDpr(
        draftFor(date, supersedes: first.id, reason: 'count wrong'),
      )).filed!;

      final stale = await store.fileDpr(
        draftFor(date, supersedes: first.id, reason: 'count wrong again'),
      );
      expect(stale.wasFiled, isFalse);
      expect(stale.refusedBecause, contains('already been superseded'));

      final good = await store.fileDpr(
        draftFor(date, supersedes: second.id, reason: 'and again'),
      );
      expect(good.wasFiled, isTrue, reason: good.refusedBecause ?? '');
    });

    test('a correction cannot be for a different date', () async {
      final today_ = today();
      final yesterday = SiteDate.from(
        DateTime.now().subtract(const Duration(days: 1)),
      );
      final first = (await store.fileDpr(draftFor(yesterday))).filed!;

      final outcome = await store.fileDpr(
        draftFor(today_, supersedes: first.id, reason: 'wrong day'),
      );
      expect(outcome.wasFiled, isFalse);
      expect(outcome.refusedBecause, contains('same date'));
    });

    test('a correction naming a report that is not here is refused', () async {
      final outcome = await store.fileDpr(
        draftFor(today(), supersedes: 'd-does-not-exist', reason: 'x'),
      );
      expect(outcome.wasFiled, isFalse);
      expect(outcome.refusedBecause, contains('not in this register'));
    });
  });

  group('what the register will not take', () {
    test('a draft with its own blocking problem', () async {
      final outcome = await store.fileDpr(
        DprDraft(reportDate: today(), preparedBy: ''),
      );
      expect(outcome.wasFiled, isFalse);
      expect(outcome.refusedBecause, contains('who prepared it'));
    });

    test('anything at all while the stored register will not parse', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        RegisterRepository.storageKey: '{ this is not json',
      });
      final broken = RegisterStore(
        RegisterRepository(await SharedPreferences.getInstance()),
      );
      addTearDown(broken.dispose);

      expect(broken.loadProblem, isNotNull);
      expect(broken.loadProblem, contains('would not parse'));

      final outcome = await broken.fileDpr(draftFor(today()));
      expect(
        outcome.wasFiled,
        isFalse,
        reason:
            'filing over a register that would not parse would destroy '
            'the evidence in it',
      );
      expect(outcome.refusedBecause, contains('would not parse'));
    });
  });

  group('appending', () {
    test('each report chains onto the one before it', () async {
      final days = <SiteDate>[
        SiteDate.from(DateTime.now().subtract(const Duration(days: 2))),
        SiteDate.from(DateTime.now().subtract(const Duration(days: 1))),
        today(),
      ];
      for (final day in days) {
        final outcome = await store.fileDpr(draftFor(day));
        expect(outcome.wasFiled, isTrue, reason: outcome.refusedBecause ?? '');
      }

      final dprs = store.register.dprs;
      expect(dprs.length, 3);
      expect(dprs[0].prevHash, chainGenesis);
      expect(dprs[1].prevHash, dprs[0].entryHash);
      expect(dprs[2].prevHash, dprs[1].entryHash);
      expect(store.register.headHash, dprs[2].entryHash);
      expect(store.verify().status, ChainStatus.intact);
    });

    test('a filed report survives being reloaded from storage', () async {
      final filed = (await store.fileDpr(draftFor(today()))).filed!;

      final reopened = RegisterStore(
        RegisterRepository(await SharedPreferences.getInstance()),
      );
      addTearDown(reopened.dispose);

      expect(reopened.register.dprs.length, 1);
      expect(reopened.register.dprs.single.entryHash, filed.entryHash);
      expect(reopened.register.projectName, 'Lakeside Block B');
      expect(reopened.verify().status, ChainStatus.intact);
    });

    test('a device with no storage files in memory and says so', () async {
      final memoryOnly = RegisterStore(RegisterRepository.unavailable());
      addTearDown(memoryOnly.dispose);

      expect(memoryOnly.isPersistent, isFalse);
      final outcome = await memoryOnly.fileDpr(draftFor(today()));
      expect(outcome.wasFiled, isTrue);
      expect(
        outcome.isSafe,
        isFalse,
        reason: 'a report that only exists in memory is not evidence',
      );
      expect(outcome.storageProblem, contains('would not store'));
      expect(memoryOnly.saveProblem, isNotNull);
    });
  });

  group('the project around the reports', () {
    test('scope items are added, renamed and removed', () async {
      await store.saveScopeItem(ref: 'BOQ 5.1', title: 'Blockwork');
      expect(store.register.scope.length, 2);

      await store.saveScopeItem(id: 's-1', ref: 'BOQ 4.2', title: 'RCC works');
      expect(store.register.scope.length, 2, reason: 'renamed, not added');
      expect(store.register.scopeById('s-1')!.title, 'RCC works');

      await store.removeScopeItem('s-1');
      expect(store.register.scopeById('s-1'), isNull);
    });

    test('a scope item with no title is not created', () async {
      await store.saveScopeItem(ref: 'BOQ 9', title: '   ');
      expect(store.register.scope.length, 1);
    });

    test('removing a scope item leaves filed work pointing at it', () async {
      final filed = (await store.fileDpr(draftFor(today()))).filed!;
      await store.removeScopeItem('s-1');

      expect(
        filed.progress.single.scopeItemId,
        's-1',
        reason: 'a filed report is never rewritten',
      );
      expect(store.register.scopeById('s-1'), isNull);
      expect(store.verify().status, ChainStatus.intact);
    });

    test('deleting everything leaves an empty register', () async {
      await store.fileDpr(draftFor(today()));
      await store.deleteEverything();
      expect(store.register.dprs, isEmpty);
      expect(store.register.projectName, '');
      expect(store.verify().status, ChainStatus.empty);
    });
  });

  test(
    'a material with no unit is filed as it was entered, not guessed',
    () async {
      final draft = draftFor(today())
        ..materialsStatus = SectionStatus.recorded
        ..materials = <MaterialReceipt>[
          const MaterialReceipt(
            item: 'river sand',
            quantity: Quantity(thousandths: 12000, unit: ''),
            challanRef: 'DC-91',
          ),
        ];
      final outcome = await store.fileDpr(draft);
      expect(outcome.wasFiled, isTrue, reason: outcome.refusedBecause ?? '');
      expect(outcome.filed!.materials.single.quantity.hasUnit, isFalse);
      expect(outcome.filed!.materials.single.quantity.label, '12 (NO UNIT)');
    },
  );
}
