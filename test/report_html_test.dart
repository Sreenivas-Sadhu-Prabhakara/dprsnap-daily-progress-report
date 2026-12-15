import 'dart:io';

import 'package:dprsnap/domain/dates.dart';
import 'package:dprsnap/domain/dpr.dart';
import 'package:dprsnap/domain/quantity.dart';
import 'package:dprsnap/domain/register.dart';
import 'package:dprsnap/domain/report_html.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// The printed report is the product: it is the thing that reaches the client
/// and the thing an arbitrator reads. Everything the app knows that weakens
/// the report has to appear on it, in words, not be left for the reader to
/// work out from a blank table.
void main() {
  final printedAt = DateTime(2026, 3, 11, 9, 30);

  Register projectWith(Dpr dpr) => Register.empty
      .copyWith(
        projectName: 'Lakeside Block B',
        contractRef: 'AGR/2025/114',
        contractorName: 'Hegde Constructions',
        clientName: 'Lakeside Developers Pvt Ltd',
        scope: const <ScopeItem>[
          ScopeItem(id: 's-1', ref: 'BOQ 4.2', title: 'RCC slab works'),
        ],
      )
      .appended(dpr);

  String htmlFor(Dpr dpr, {Register? register}) =>
      reportHtml(dpr, register ?? projectWith(dpr), printedAt: printedAt);

  Dpr fullReport({
    DateTime? recordedAt,
    int? headcountOnSite = 15,
    List<SitePhoto> photos = const <SitePhoto>[],
  }) => sealedDpr(
    reportDate: const SiteDate(2026, 3, 10),
    recordedAt: recordedAt ?? DateTime(2026, 3, 10, 18, 30),
    prevHash: chainGenesis,
    headcountOnSite: headcountOnSite,
    photos: photos,
    notes: 'Client representative visited at 11:00.',
  );

  test('it is one self-contained document that fetches nothing', () {
    final html = htmlFor(
      fullReport(
        photos: <SitePhoto>[
          SitePhoto(
            id: 'p-1',
            bytesBase64: tinyJpegBase64,
            takenAt: DateTime(2026, 3, 10, 9),
          ),
        ],
      ),
    );
    expect(html, startsWith('<!doctype html>'));
    expect(html, contains('<style>'));
    expect(html, isNot(contains('<link')));
    expect(html, isNot(contains('<script')));
    expect(html, isNot(contains('http://')));
    expect(html, isNot(contains('https://')));
    expect(html, contains('src="data:image/jpeg;base64,'));
  });

  test('it carries the A4 page box and the rules that keep rows whole', () {
    final html = htmlFor(fullReport());
    expect(html, contains('@page { size: A4; margin: 14mm; }'));
    expect(html, contains('tr { break-inside: avoid;'));
    expect(html, contains('thead { display: table-header-group; }'));
    expect(html, contains('figure img'));
    expect(html, contains('max-width: 100%'));
  });

  group('the two dates are never conflated', () {
    test('both are labelled for what they are', () {
      final html = htmlFor(fullReport());
      expect(html, contains('Report date (asserted by the preparer):'));
      expect(html, contains('10 Mar 2026'));
      expect(
        html,
        contains('Recorded (device clock, set when the report was filed):'),
      );
      expect(html, contains('10 Mar 2026 18:30'));
      expect(html, contains('cannot be set by hand'));
    });

    test('a contemporaneous report says so', () {
      final html = htmlFor(fullReport());
      expect(html, contains('banner ok'));
      expect(html, contains('Contemporaneous: recorded on the report date.'));
      expect(html, isNot(contains('FILED LATE')));
    });

    test('a late report is marked late on its own face', () {
      final html = htmlFor(fullReport(recordedAt: DateTime(2026, 3, 14, 10)));
      expect(html, contains('banner late'));
      expect(
        html,
        contains(
          'FILED LATE: recorded 4 days after the report '
          'date.',
        ),
      );
      expect(
        html,
        contains('Filed 4 days after the report date'),
        reason: 'and again in the findings, where a reader looks',
      );
    });
  });

  group('nothing recorded versus nil on site', () {
    Dpr sections(SectionStatus status, {String reason = ''}) => sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 18),
      prevHash: chainGenesis,
      manpowerStatus: status,
      manpower: const <ManpowerLine>[],
      manpowerNilReason: reason,
      equipmentStatus: status,
      equipment: const <EquipmentLine>[],
      progressStatus: status,
      progress: const <BlockProgress>[],
      materialsStatus: status,
      materials: const <MaterialReceipt>[],
      weather: null,
    );

    test('a blank section prints NOT RECORDED and refuses the inference', () {
      final html = htmlFor(sections(SectionStatus.notRecorded));
      expect(html, contains('<b>NOT RECORDED</b>'));
      expect(
        html,
        contains(
          'this report makes no statement about manpower on site. It '
          'is <b>not</b> a record that there was none.',
        ),
      );
      expect(html, isNot(contains('<b>NIL</b>')));
      expect(html, contains('This report records nothing'));
    });

    test('a nil section prints NIL with the reason given', () {
      final html = htmlFor(
        sections(
          SectionStatus.nilOnSite,
          reason: 'continuous rain from 06:00, site flooded',
        ),
      );
      expect(html, contains('<b>NIL</b>'));
      expect(
        html,
        contains('the preparer states there was no manpower on site'),
      );
      expect(html, contains('continuous rain from 06:00, site flooded'));
      expect(html, isNot(contains('makes no statement about manpower')));
    });

    test('a nil section with no reason says no reason was given', () {
      final html = htmlFor(sections(SectionStatus.nilOnSite));
      expect(html, contains('No reason was given.'));
    });
  });

  test('manpower totals and the head count both print, variance named', () {
    final html = htmlFor(fullReport(headcountOnSite: 22));
    expect(html, contains('Total from trades'));
    expect(html, contains('<td class="num">15</td>'));
    expect(html, contains('<td class="num">22</td>'));
    expect(html, contains('DOES NOT RECONCILE: difference of 7'));
  });

  test('a reconciling head count says so', () {
    expect(htmlFor(fullReport()), contains('reconciles with the trades'));
  });

  test('a quantity with no unit prints as NO UNIT', () {
    final dpr = sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 18),
      prevHash: chainGenesis,
      materials: const <MaterialReceipt>[
        MaterialReceipt(
          item: 'river sand',
          quantity: Quantity(thousandths: 12000, unit: ''),
        ),
      ],
    );
    final html = htmlFor(dpr);
    expect(html, contains('12 (NO UNIT)'));
    expect(html, contains('the tool has not guessed'));
  });

  test('work with no scope says so in the scope column', () {
    final dpr = sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 18),
      prevHash: chainGenesis,
      progress: const <BlockProgress>[
        BlockProgress(block: 'Tower B', activity: 'slab reinforcement'),
      ],
    );
    expect(htmlFor(dpr), contains('NOT RECORDED AGAINST ANY SCOPE ITEM'));
  });

  test('weather says it was entered on site and never fetched', () {
    final html = htmlFor(fullReport());
    expect(html, contains('Light rain'));
    expect(html, contains('4.2 mm'));
    expect(html, contains('1.5 h'));
    expect(html, contains('entered by the person on site'));
    expect(html, contains('makes no network calls'));
    expect(html, contains('not a reading from a distant station'));
  });

  group('photographs', () {
    test('a geotag is described as what the device claimed, not as proof', () {
      final html = htmlFor(
        fullReport(
          photos: <SitePhoto>[
            SitePhoto(
              id: 'p-1',
              bytesBase64: tinyJpegBase64,
              takenAt: DateTime(2026, 3, 10, 9, 14),
              caption: 'bay 3 reinforcement before pour',
              geotag: Geotag(
                latMicro: 12971599,
                lonMicro: 77594566,
                accuracyMetres: 8,
                at: DateTime(2026, 3, 10, 9, 14),
              ),
            ),
          ],
        ),
      );
      expect(html, contains('12.971599, 77.594566 (+/- 8 m)'));
      expect(html, contains('records where the device claimed to be'));
      expect(
        html,
        contains(
          'not proof that the work shown in the photograph happened '
          'at that place',
        ),
      );
      expect(html, contains('contacts no location or map service'));
    });

    test('a photograph with no position says none recorded', () {
      final html = htmlFor(
        fullReport(
          photos: <SitePhoto>[
            SitePhoto(
              id: 'p-1',
              bytesBase64: tinyJpegBase64,
              takenAt: DateTime(2026, 3, 10, 9),
            ),
          ],
        ),
      );
      expect(html, contains('Position: <b>none recorded</b>'));
    });

    test('no photographs says none attached, loudly', () {
      expect(htmlFor(fullReport()), contains('<b>NONE ATTACHED</b>'));
    });
  });

  group('the chain footer', () {
    test('prints the position, the hashes and the head', () {
      final dpr = fullReport();
      final register = projectWith(dpr);
      final html = htmlFor(dpr, register: register);
      expect(html, contains('entry 1 of 1 in the register'));
      expect(html, contains('this entry sha256 ${dpr.entryHash}'));
      expect(html, contains('previous entry sha256 $chainGenesis'));
      expect(html, contains('register head sha256 ${register.headHash}'));
      expect(html, contains('canonical form $dprCanonicalVersionV1'));
      expect(html, contains('Chain intact across 1 report(s)'));
    });

    test('says plainly what the chain does not catch', () {
      final html = htmlFor(fullReport());
      expect(
        html,
        contains(
          'does <b>not</b> detect reports deleted from the '
          'end of the register',
        ),
      );
      expect(html, contains('compare the register head printed above'));
      expect(
        html,
        contains(
          'proves nothing about who wrote the register or whether '
          'what it says is true',
        ),
      );
    });

    test('it never claims to be a certificate', () {
      final html = htmlFor(fullReport());
      expect(html, contains('not a certificate, a measurement, a valuation'));
    });
  });

  test('a correction names the report it supersedes, which is kept', () {
    final first = fullReport();
    final second = sealedDpr(
      id: 'd-2',
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 20),
      prevHash: first.entryHash,
      supersedesId: first.id,
      supersedeReason: 'helper count was 9, the gate register says 12',
    );
    final register = projectWith(first).appended(second);
    final html = reportHtml(second, register, printedAt: printedAt);
    expect(html, contains('<b>This report supersedes</b>'));
    expect(html, contains('helper count was 9, the gate register says 12'));
    expect(html, contains('has not been deleted or changed'));
  });

  test('user text is escaped, so a report cannot carry markup', () {
    final dpr = sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 10, 18),
      prevHash: chainGenesis,
      preparedBy: '<script>alert(1)</script>',
      notes: 'bay "3" & bay 4 <b>done</b>',
    );
    final html = htmlFor(dpr);
    expect(html, isNot(contains('<script>alert')));
    expect(html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
    expect(html, contains('bay &quot;3&quot; &amp; bay 4 &lt;b&gt;done'));
  });

  test('esc covers every character that could break out', () {
    expect(esc('<&>"\''), '&lt;&amp;&gt;&quot;&#39;');
  });

  test('the fixture report is written for the browser print check', () {
    // The A4 check is a real browser rendering this exact file; the Playwright
    // script in .tmp/ loads it. Written here so the fixture and the code that
    // builds it cannot drift apart.
    final photos = List<SitePhoto>.generate(
      4,
      (i) => SitePhoto(
        id: 'p-$i',
        bytesBase64: tinyJpegBase64,
        takenAt: DateTime(2026, 3, 10, 9 + i),
        caption:
            'Bay ${i + 1}: reinforcement checked before pour, cover '
            'blocks placed, shuttering line verified against the setting out '
            'drawing',
        geotag: i.isEven
            ? Geotag(
                latMicro: 12971599,
                lonMicro: 77594566,
                accuracyMetres: 8 + i,
                at: DateTime(2026, 3, 10, 9 + i),
              )
            : null,
      ),
    );
    final dpr = sealedDpr(
      reportDate: const SiteDate(2026, 3, 10),
      recordedAt: DateTime(2026, 3, 13, 11, 5),
      prevHash: chainGenesis,
      headcountOnSite: 42,
      manpower: List<ManpowerLine>.generate(
        12,
        (i) => ManpowerLine(
          trade: 'trade ${i + 1} with a long name that wraps onto two lines',
          count: i + 1,
          note: 'worked the full shift on the north face, no overtime booked',
        ),
      ),
      equipmentStatus: SectionStatus.nilOnSite,
      equipment: const <EquipmentLine>[],
      equipmentNilReason:
          'all plant withdrawn to the adjacent package on the '
          'contractor instruction of 8 March',
      weather: null,
      progress: List<BlockProgress>.generate(
        8,
        (i) => BlockProgress(
          block: 'Tower B, floor ${i + 1}',
          activity:
              'slab reinforcement bay ${i + 1}, cover blocks and '
              'shuttering checked, pour planned for the following shift',
          scopeItemId: i == 3 ? '' : 's-1',
        ),
      ),
      materials: List<MaterialReceipt>.generate(
        9,
        (i) => MaterialReceipt(
          item: 'material ${i + 1}',
          quantity: Quantity(
            thousandths: 1000 * (i + 1),
            unit: i == 2 ? '' : 'MT',
          ),
          challanRef: 'DC-${4400 + i}',
          supplier: 'supplier ${i + 1}',
        ),
      ),
      photos: photos,
      notes:
          'Client representative visited at 11:00 and inspected bay 3.\n'
          'Second line of notes, to check that a line break survives.',
    );
    final html = htmlFor(dpr);
    Directory('.tmp').createSync(recursive: true);
    File('.tmp/report.html').writeAsStringSync(html);
    expect(html.length, greaterThan(4000));
  });
}
