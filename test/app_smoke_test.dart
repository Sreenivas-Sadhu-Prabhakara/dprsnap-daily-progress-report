import 'package:dprsnap/data/register_repository.dart';
import 'package:dprsnap/data/register_store.dart';
import 'package:dprsnap/data/site_capture.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Drives the real widget tree over a register held in memory.
///
/// The rules these cover are the ones a unit test cannot: that the difference
/// between "nothing was recorded" and "there was none on site" reaches the
/// screen, that a late report is marked late before and after filing, and that
/// a second report for a day is refused out loud.
class FakeCapture extends SiteCapture {
  FakeCapture({this.withPosition = true, this.problem});

  final bool withPosition;
  final String? problem;
  int calls = 0;

  @override
  Future<CaptureResult> capture({bool fromGallery = false}) async {
    calls++;
    if (problem != null) return CaptureResult(problem: problem);
    return CaptureResult(
      photo: SitePhoto(
        id: 'p-$calls',
        bytesBase64: tinyJpegBase64,
        takenAt: DateTime.now(),
        geotag: withPosition
            ? Geotag(
                latMicro: 12971599,
                lonMicro: 77594566,
                accuracyMetres: 8,
                at: DateTime.now(),
              )
            : null,
      ),
      locationProblem: withPosition
          ? null
          : 'Location is switched off on this device, so this photograph has '
                'no position.',
    );
  }
}

Future<RegisterStore> pumpApp(
  WidgetTester tester, {
  SiteCapture? capture,
}) async {
  // Tall, so a long form does not need scrolling in every test.
  tester.view.physicalSize = const Size(900, 2800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final store = RegisterStore(RegisterRepository.unavailable());
  await tester.pumpWidget(DprsnapApp(store: store, capture: capture));
  await tester.pumpAndSettle();
  return store;
}

Future<void> clearSnackBar(WidgetTester tester) async {
  final messenger = find.byType(ScaffoldMessenger);
  if (messenger.evaluate().isEmpty) return;
  tester.state<ScaffoldMessengerState>(messenger).removeCurrentSnackBar();
  await tester.pumpAndSettle();
}

/// Opens the form for today, fills in the preparer, and leaves it on screen.
Future<void> openTodayForm(WidgetTester tester) async {
  await tester.tap(find.text('File the report for today'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextField, 'Prepared by (name and role)'),
    'R. Nair, site engineer',
  );
  await tester.pumpAndSettle();
}

Future<void> fileIt(WidgetTester tester) async {
  await tester.tap(find.text('File this report'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an empty register explains why the day matters', (tester) async {
    await pumpApp(tester);

    expect(find.text('DPRsnap'), findsOneWidget);
    expect(find.text('No reports filed yet'), findsOneWidget);
    expect(
      find.textContaining(
        'marks any report filed after its own day as filed '
        'late',
      ),
      findsOneWidget,
    );
    expect(find.text('File the report for today'), findsOneWidget);
    expect(find.text('File for an earlier day'), findsOneWidget);
  });

  testWidgets('a device with no storage says nothing is being saved', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('This device gave the app no storage'), findsOneWidget);
  });

  testWidgets(
    'an empty report is filed as recording nothing, not as a nil day',
    (tester) async {
      final store = await pumpApp(tester);
      await openTodayForm(tester);

      // Every section left at its default, which is "not recorded".
      await fileIt(tester);

      final dpr = store.register.dprs.single;
      expect(dpr.recordsNothing, isTrue);
      expect(dpr.declaresNilDay, isFalse);

      expect(
        find.textContaining('This report records nothing'),
        findsOneWidget,
      );
      expect(
        find.textContaining('NOT a record that there was no work'),
        findsOneWidget,
      );
      expect(find.text('NOT RECORDED'), findsWidgets);
      expect(find.text('NIL'), findsNothing);
    },
  );

  testWidgets('an explicit nil day reads as a nil day, with its reason', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openTodayForm(tester);

    // The manpower section is the first of the three-way pickers.
    await tester.tap(find.text('None on site').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('states there was no manpower on site'),
      findsWidgets,
    );

    await tester.enterText(
      find.widgetWithText(
        TextField,
        'Why was there none? (strongly '
        'recommended)',
      ),
      'Continuous rain from 06:00, site flooded',
    );
    await tester.pumpAndSettle();
    await fileIt(tester);

    final dpr = store.register.dprs.single;
    expect(dpr.manpowerStatus, SectionStatus.nilOnSite);
    expect(dpr.manpowerNilReason, 'Continuous rain from 06:00, site flooded');

    expect(find.text('NIL'), findsWidgets);
    expect(
      find.textContaining('Continuous rain from 06:00, site flooded'),
      findsWidgets,
    );
  });

  testWidgets('the home list keeps the two readings apart', (tester) async {
    final store = await pumpApp(tester);
    await openTodayForm(tester);
    await fileIt(tester);
    await clearSnackBar(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Manpower: no manpower recorded'), findsOneWidget);
    expect(find.text('Work: no work recorded'), findsOneWidget);
    expect(find.text('RECORDS NOTHING'), findsOneWidget);
    expect(
      store.register.dprs.single.manpowerStatus,
      SectionStatus.notRecorded,
    );
  });

  testWidgets('a report for an earlier day warns before and after filing', (
    tester,
  ) async {
    final store = await pumpApp(tester);

    await tester.tap(find.text('File for an earlier day'));
    await tester.pumpAndSettle();
    // Pick the first day of the shown month that is not in the future.
    final target = DateTime.now().subtract(const Duration(days: 2));
    await tester.tap(find.text('${target.day}').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('This will be marked FILED LATE'), findsOneWidget);
    expect(find.textContaining('filed late by 2 days'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Prepared by (name and role)'),
      'R. Nair',
    );
    await tester.pumpAndSettle();
    await fileIt(tester);

    final dpr = store.register.dprs.single;
    expect(dpr.filedLate, isTrue);
    expect(dpr.daysLate, 2);
    expect(find.text('Filed late'), findsOneWidget);
    expect(
      find.textContaining('FILED LATE: recorded 2 days after the report date'),
      findsOneWidget,
    );
  });

  testWidgets('a second report for the same day is refused, loudly', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await openTodayForm(tester);
    await fileIt(tester);
    await clearSnackBar(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // The button now offers a correction rather than a fresh report.
    expect(find.text('File a correction for today'), findsOneWidget);
    await tester.tap(find.text('File a correction for today'));
    await tester.pumpAndSettle();

    expect(find.text('This will be a correction'), findsOneWidget);
    expect(find.textContaining('append-only'), findsWidgets);

    await tester.enterText(
      find.widgetWithText(TextField, 'Prepared by (name and role)'),
      'R. Nair',
    );
    await tester.pumpAndSettle();

    // Without a reason the register refuses it, and says so on the screen.
    await fileIt(tester);
    expect(find.text('Not filed'), findsOneWidget);
    expect(find.textContaining('must say why'), findsOneWidget);
    expect(store.register.dprs.length, 1);

    await tester.enterText(
      find.widgetWithText(TextField, 'What was wrong with the earlier report?'),
      'Helper count was 9, the gate register says 12',
    );
    await tester.pumpAndSettle();
    await fileIt(tester);

    expect(store.register.dprs.length, 2);
    expect(store.register.dprs.last.supersedesId, store.register.dprs.first.id);
    expect(store.verify().isIntact, isTrue);
  });

  testWidgets('a photograph with no position says so, with the reason', (
    tester,
  ) async {
    final capture = FakeCapture(withPosition: false);
    final store = await pumpApp(tester, capture: capture);
    await openTodayForm(tester);

    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();

    expect(capture.calls, 1);
    expect(find.text('NO POSITION'), findsOneWidget);
    expect(
      find.textContaining('Location is switched off on this device'),
      findsOneWidget,
    );

    await fileIt(tester);
    final dpr = store.register.dprs.single;
    expect(dpr.photos.length, 1);
    expect(dpr.photos.single.hasGeotag, isFalse);
    expect(find.text('NO POSITION RECORDED'), findsOneWidget);
    expect(
      find.textContaining('records where the device claimed to be'),
      findsOneWidget,
    );
  });

  testWidgets('a camera that will not open is reported, not swallowed', (
    tester,
  ) async {
    final capture = FakeCapture(problem: 'The camera could not be used.');
    await pumpApp(tester, capture: capture);
    await openTodayForm(tester);

    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();

    expect(find.text('About the last photograph'), findsOneWidget);
    expect(find.text('The camera could not be used.'), findsOneWidget);
  });

  testWidgets('the head count reconciliation is shown while typing', (
    tester,
  ) async {
    await pumpApp(tester);
    await openTodayForm(tester);

    await tester.tap(find.text('Recorded').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a trade'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Trade'), 'mason');
    await tester.enterText(find.widgetWithText(TextField, 'How many'), '6');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('mason: 6'), findsOneWidget);
    expect(
      find.textContaining('Leave blank and the trades are the head count (6)'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(
        TextField,
        'Head count on site (gate register), if you have one',
      ),
      '9',
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'DOES NOT RECONCILE: the trades add up to 6, a '
        'difference of 3',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the register report view offers the printable page', (
    tester,
  ) async {
    await pumpApp(tester);
    await openTodayForm(tester);
    await fileIt(tester);

    expect(find.text('Report for the client (print to PDF)'), findsOneWidget);
    expect(find.textContaining('use your browser'), findsOneWidget);
    expect(find.textContaining('Entry 1 of 1'), findsOneWidget);
  });

  testWidgets('settings states who can read the register', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Who can read this register'), findsOneWidget);
    expect(
      find.textContaining(
        'Anyone who can unlock this device and open this '
        'app can read all of it',
      ),
      findsOneWidget,
    );
    expect(find.text('No scope items yet'), findsOneWidget);
    expect(
      find.textContaining('reports deleted from the end of the register'),
      findsOneWidget,
    );
    expect(find.text('What this tool does not do'), findsOneWidget);
  });
}
