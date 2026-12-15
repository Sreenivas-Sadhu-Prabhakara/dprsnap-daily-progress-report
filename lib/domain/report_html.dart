/// The printable report: one self-contained HTML document per DPR.
///
/// "Output as a PDF to the client" is done by the browser, not by this app.
/// The app writes a single HTML file with the print rules in it - A4 page box,
/// no table row allowed to split across a page, photographs that cannot grow
/// wider than the text - and the user opens it and presses print, choosing
/// "Save as PDF". No PDF library, no renderer to keep up to date, and a report
/// the client can also just read in a browser.
///
/// The file fetches nothing: no stylesheet, no font, no script, and the
/// photographs are `data:` URIs inside the document. Open it on a laptop with
/// no network and it looks the same.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'dpr.dart';
import 'issues.dart';
import 'register.dart';

/// Escapes text for HTML. Everything a user typed goes through this.
String esc(String raw) => raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

/// The print stylesheet. Kept in one place so a layout fix cannot land on the
/// screen and miss the paper.
const String _printCss = '''
  @page { size: A4; margin: 14mm; }
  /* A border on an image inside a percentage-width figure pushed the
     photograph 2px past the printable column. Measured at A4 in a real
     browser, not guessed from the screen. */
  *, *::before, *::after { box-sizing: border-box; }
  html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  body {
    font: 10.5pt/1.45 "Helvetica Neue", Helvetica, Arial, sans-serif;
    color: #111; margin: 0; max-width: 182mm;
  }
  h1 { font-size: 15pt; margin: 0 0 2mm; }
  h2 {
    font-size: 11.5pt; margin: 6mm 0 2mm; padding-bottom: 1mm;
    border-bottom: 1.5pt solid #111; break-after: avoid; page-break-after: avoid;
  }
  h3 { font-size: 10.5pt; margin: 3mm 0 1mm; }
  p { margin: 0 0 2mm; }
  .sub { color: #444; font-size: 9pt; }
  .idblock { font-family: "SFMono-Regular", Consolas, monospace; font-size: 8pt; word-break: break-all; }
  table { border-collapse: collapse; width: 100%; margin: 0 0 3mm; }
  th, td { border: 0.5pt solid #999; padding: 1.4mm 2mm; text-align: left; vertical-align: top; }
  th { background: #eee; font-weight: 600; }
  td.num, th.num { text-align: right; white-space: nowrap; }
  tr { break-inside: avoid; page-break-inside: avoid; }
  thead { display: table-header-group; }
  tfoot { display: table-footer-group; font-weight: 600; background: #f3f3f3; }
  section { margin: 0 0 1mm; }
  .banner {
    border: 1.5pt solid #111; padding: 2.5mm 3mm; margin: 0 0 4mm;
    break-inside: avoid; page-break-inside: avoid;
  }
  .banner.late { background: #fde8e8; border-color: #8a1c1c; }
  .banner.ok { background: #eaf5ec; border-color: #1c6b2f; }
  .banner b { display: block; font-size: 11pt; margin-bottom: 1mm; }
  .status {
    border-left: 2.5pt solid #8a1c1c; background: #faf0f0;
    padding: 2mm 3mm; margin: 0 0 3mm;
    break-inside: avoid; page-break-inside: avoid;
  }
  .status.nil { border-left-color: #8a5a1c; background: #fdf4e8; }
  .caveat { color: #444; font-size: 8.5pt; margin: 0 0 3mm; }
  ul.issues { margin: 0 0 3mm; padding-left: 5mm; }
  ul.issues li { margin-bottom: 1.5mm; break-inside: avoid; page-break-inside: avoid; }
  li .lv { font-weight: 700; }
  li.severe .lv { color: #8a1c1c; }
  li.warning .lv { color: #8a5a1c; }
  .photos { font-size: 0; }
  figure {
    display: inline-block; width: 48%; margin: 0 4% 4mm 0; padding: 0;
    vertical-align: top; font-size: 9pt;
    break-inside: avoid; page-break-inside: avoid;
  }
  figure.even { margin-right: 0; }
  figure img {
    display: block; width: 100%; max-width: 100%; height: auto;
    border: 0.5pt solid #999;
  }
  figcaption { margin-top: 1mm; }
  footer {
    margin-top: 6mm; padding-top: 2mm; border-top: 0.5pt solid #999;
    font-size: 8.5pt; color: #333;
    break-inside: avoid; page-break-inside: avoid;
  }
  @media screen {
    body { margin: 16px auto; padding: 0 16px; }
  }
''';

/// Builds the whole printable report for one filed DPR.
///
/// [printedAt] is passed in rather than read from the clock here so the
/// function stays pure and testable; the UI passes `DateTime.now()`.
String reportHtml(Dpr dpr, Register register, {required DateTime printedAt}) {
  final issues = issuesFor(dpr, register);
  final serial = register.serialOf(dpr.id);
  final b = StringBuffer();

  b.writeln('<!doctype html>');
  b.writeln('<html lang="en"><head><meta charset="utf-8">');
  b.writeln(
    '<meta name="viewport" content="width=device-width, '
    'initial-scale=1">',
  );
  b.writeln(
    '<title>DPR ${esc(dpr.reportDate.iso)}'
    '${register.projectName.isEmpty ? '' : ' - ${esc(register.projectName)}'}'
    '</title>',
  );
  b.writeln('<style>$_printCss</style>');
  b.writeln('</head><body>');

  // ---- heading ------------------------------------------------------------
  b.writeln('<h1>Daily Progress Report - ${esc(dpr.reportDate.label)}</h1>');
  b.writeln(
    '<p class="sub">'
    '${_pair('Project', register.projectName)}'
    '${_pair('Contract', register.contractRef)}'
    '${_pair('Contractor', register.contractorName)}'
    '${_pair('Client', register.clientName)}'
    '</p>',
  );

  // ---- the filing banner: the first thing a reader must see ---------------
  final lateClass = dpr.contemporaneous ? 'ok' : 'late';
  b.writeln('<div class="banner $lateClass">');
  b.writeln('<b>${esc(dpr.filingLabel)}</b>');
  b.writeln(
    '<p><b style="display:inline">Report date (asserted by the '
    'preparer):</b> ${esc(dpr.reportDate.label)}<br>'
    '<b style="display:inline">Recorded (device clock, set when the report '
    'was filed):</b> ${esc(stampLabel(dpr.recordedAt))}<br>'
    '<b style="display:inline">Prepared by:</b> '
    '${esc(dpr.preparedBy.isEmpty ? 'not stated' : dpr.preparedBy)}</p>',
  );
  b.writeln(
    '<p class="caveat">The report date is what the preparer says this '
    'report is about. The recording time is taken from the device clock '
    'inside the app at the moment of filing and cannot be set by hand; the '
    'app refuses a report dated in the future. A report recorded after its '
    'report date is marked as filed late, above and in the findings below.'
    '</p>',
  );
  if (dpr.supersedesId != null) {
    final target = register.dprById(dpr.supersedesId!);
    b.writeln(
      '<p><b>This report supersedes</b> the report filed for '
      '${esc(target?.reportDate.label ?? 'an earlier date')}'
      '${target == null ? '' : ' at ${esc(stampLabel(target.recordedAt))}'}'
      '. Reason: ${esc(dpr.supersedeReason)}. The superseded report has not '
      'been deleted or changed; it is still in the register.</p>',
    );
  }
  b.writeln('</div>');

  // ---- findings -----------------------------------------------------------
  b.writeln('<section><h2>Findings on this report</h2>');
  if (issues.isEmpty) {
    b.writeln(
      '<p>No defects found in the completeness checks this tool '
      'runs. That is a statement about this form being filled in, not about '
      'the work.</p>',
    );
  } else {
    b.writeln('<ul class="issues">');
    for (final issue in issues) {
      b.writeln(
        '<li class="${issue.level.name}"><span class="lv">'
        '${issue.level.name.toUpperCase()}</span> - ${esc(issue.message)}'
        '</li>',
      );
    }
    b.writeln('</ul>');
  }
  b.writeln('</section>');

  // ---- manpower -----------------------------------------------------------
  b.writeln('<section><h2>Manpower</h2>');
  b.write(
    _sectionStatus(
      dpr.manpowerStatus,
      'manpower on site',
      dpr.manpowerNilReason,
    ),
  );
  if (dpr.manpowerStatus == SectionStatus.recorded) {
    b.writeln(
      '<table><thead><tr><th>Trade</th><th class="num">Number</th>'
      '<th>Note</th></tr></thead><tbody>',
    );
    for (final line in dpr.manpower) {
      b.writeln(
        '<tr><td>${esc(line.trade)}</td>'
        '<td class="num">${line.count}</td>'
        '<td>${esc(line.note)}</td></tr>',
      );
    }
    b.writeln(
      '</tbody><tfoot><tr><td>Total from trades</td>'
      '<td class="num">${dpr.manpowerFromTrades}</td><td></td></tr>',
    );
    if (dpr.headcountOnSite != null) {
      b.writeln(
        '<tr><td>Head count on site, as stated by the preparer</td>'
        '<td class="num">${dpr.headcountOnSite}</td>'
        '<td>${dpr.headcountVariance == 0 ? 'reconciles with the trades' : 'DOES NOT RECONCILE: difference of ${dpr.headcountVariance.abs()}'}</td></tr>',
      );
    }
    b.writeln('</tfoot></table>');
  }
  b.writeln('</section>');

  // ---- equipment ----------------------------------------------------------
  b.writeln('<section><h2>Equipment</h2>');
  b.write(
    _sectionStatus(
      dpr.equipmentStatus,
      'equipment on site',
      dpr.equipmentNilReason,
    ),
  );
  if (dpr.equipmentStatus == SectionStatus.recorded) {
    b.writeln(
      '<table><thead><tr><th>Equipment</th><th class="num">Number</th>'
      '<th class="num">Hours worked</th><th>If idle, why</th></tr></thead>'
      '<tbody>',
    );
    for (final line in dpr.equipment) {
      b.writeln(
        '<tr><td>${esc(line.name)}</td>'
        '<td class="num">${line.count}</td>'
        '<td class="num">${line.hoursText}</td>'
        '<td>${esc(line.idleReason)}</td></tr>',
      );
    }
    b.writeln('</tbody></table>');
  }
  b.writeln('</section>');

  // ---- work done ----------------------------------------------------------
  b.writeln('<section><h2>Work done, by block</h2>');
  b.write(
    _sectionStatus(dpr.progressStatus, 'work done', dpr.progressNilReason),
  );
  if (dpr.progressStatus == SectionStatus.recorded) {
    b.writeln(
      '<table><thead><tr><th>Block / location</th><th>Work done</th>'
      '<th>Scope item</th><th>Note</th></tr></thead><tbody>',
    );
    for (final line in dpr.progress) {
      final scope = line.scopeItemId.isEmpty
          ? 'NOT RECORDED AGAINST ANY SCOPE ITEM'
          : (register.scopeById(line.scopeItemId)?.label ??
                'scope item ${line.scopeItemId} is no longer in the project list');
      b.writeln(
        '<tr><td>${esc(line.block)}</td>'
        '<td>${esc(line.activity)}</td>'
        '<td>${esc(scope)}</td>'
        '<td>${esc(line.note)}</td></tr>',
      );
    }
    b.writeln('</tbody></table>');
  }
  b.writeln('</section>');

  // ---- materials ----------------------------------------------------------
  b.writeln('<section><h2>Materials received</h2>');
  b.write(
    _sectionStatus(
      dpr.materialsStatus,
      'material received',
      dpr.materialsNilReason,
    ),
  );
  if (dpr.materialsStatus == SectionStatus.recorded) {
    b.writeln(
      '<table><thead><tr><th>Material</th><th class="num">Quantity</th>'
      '<th>Challan / DR</th><th>Supplier</th></tr></thead><tbody>',
    );
    for (final line in dpr.materials) {
      b.writeln(
        '<tr><td>${esc(line.item)}</td>'
        '<td class="num">${esc(line.quantity.label)}</td>'
        '<td>${esc(line.challanRef)}</td>'
        '<td>${esc(line.supplier)}</td></tr>',
      );
    }
    b.writeln('</tbody></table>');
    b.writeln(
      '<p class="caveat">Quantities are printed exactly as entered. '
      'A quantity shown as (NO UNIT) was entered without one; the tool has '
      'not guessed.</p>',
    );
  }
  b.writeln('</section>');

  // ---- weather ------------------------------------------------------------
  b.writeln('<section><h2>Weather</h2>');
  final w = dpr.weather;
  if (w == null) {
    b.writeln(
      '<div class="status"><b>NOT RECORDED</b> - no weather was '
      'entered for this date.</div>',
    );
  } else {
    b.writeln(
      '<table><tbody>'
      '<tr><th>Condition</th><td>${esc(w.condition)}</td></tr>'
      '<tr><th>Rainfall recorded</th><td>${esc(w.rainfallText)}</td></tr>'
      '<tr><th>Work stopped by weather</th><td>${esc(w.stoppageText)}</td></tr>'
      '<tr><th>Note</th><td>${esc(w.note)}</td></tr>'
      '</tbody></table>',
    );
  }
  b.writeln(
    '<p class="caveat">Weather in this report was entered by the '
    'person on site. This tool makes no network calls and fetches no '
    'forecast or observation from any weather service, so every figure here '
    'is an observation the preparer stands behind, at the work face - not a '
    'reading from a distant station.</p>',
  );
  b.writeln('</section>');

  // ---- photographs --------------------------------------------------------
  b.writeln('<section><h2>Photographs</h2>');
  if (dpr.photos.isEmpty) {
    b.writeln(
      '<div class="status"><b>NONE ATTACHED</b> - no photographs were '
      'attached to this report.</div>',
    );
  } else {
    b.writeln('<div class="photos">');
    for (var i = 0; i < dpr.photos.length; i++) {
      final photo = dpr.photos[i];
      final even = i.isOdd ? ' even' : '';
      b.writeln('<figure class="shot$even">');
      b.writeln(
        '<img src="${photo.dataUri}" alt="Site photograph '
        '${i + 1} of ${dpr.photos.length}">',
      );
      b.writeln('<figcaption>');
      b.writeln('<b>${i + 1}.</b> ${esc(photo.caption)}<br>');
      b.writeln('Taken ${esc(stampLabel(photo.takenAt))}<br>');
      final g = photo.geotag;
      b.writeln(
        g == null
            ? 'Position: <b>none recorded</b>'
            : 'Position: ${esc(g.label)}, fixed '
                  '${esc(stampLabel(g.at))}',
      );
      b.writeln('</figcaption></figure>');
    }
    b.writeln('</div>');
    b.writeln(
      '<p class="caveat">A position shown against a photograph is '
      'what the device reported about itself when the photograph was taken. '
      'It records where the device claimed to be. It is not proof that the '
      'work shown in the photograph happened at that place, and a device '
      'can be wrong about its own position or be made to report a false '
      'one. Positions come from the device only; this tool contacts no '
      'location or map service.</p>',
    );
  }
  b.writeln('</section>');

  // ---- notes --------------------------------------------------------------
  if (dpr.notes.trim().isNotEmpty) {
    b.writeln(
      '<section><h2>Site notes</h2><p>'
      '${esc(dpr.notes).replaceAll('\n', '<br>')}</p></section>',
    );
  }

  // ---- the chain footer ---------------------------------------------------
  final chain = verifyRegisterChain(register);
  b.writeln('<footer>');
  b.writeln(
    '<p><b>Register position.</b> This is entry $serial of '
    '${register.dprs.length} in the register it was filed in.</p>',
  );
  b.writeln(
    '<p class="idblock">report id ${esc(dpr.id)}<br>'
    'canonical form ${esc(dpr.canonicalVersion)}<br>'
    'this entry sha256 ${esc(dpr.entryHash)}<br>'
    'previous entry sha256 ${esc(dpr.prevHash)}<br>'
    'register head sha256 ${esc(chain.headHash)} '
    '(${chain.entryCount} entries)</p>',
  );
  b.writeln(
    '<p><b>Chain check at the time of printing:</b> '
    '${esc(chain.headline)}</p>',
  );
  b.writeln(
    '<p class="caveat">Each report in the register carries the sha256 '
    'of the report before it, so changing or reordering any report already '
    'filed breaks the chain at that report and the app names it. The chain '
    'does <b>not</b> detect reports deleted from the end of the register, '
    'because nothing inside the register records how long it should be - '
    'keep this page, and compare the register head printed above with the '
    'head shown in the app, to see whether anything filed after this report '
    'has since been removed. The chain also proves nothing about who wrote '
    'the register or whether what it says is true.</p>',
  );
  b.writeln(
    '<p class="caveat">Printed ${esc(stampLabel(printedAt))} by '
    'DPRsnap, an Open MSME tool. This report is the preparer\'s record. It '
    'is not a certificate, a measurement, a valuation, or a determination of '
    'any claim.</p>',
  );
  b.writeln('</footer>');

  b.writeln('</body></html>');
  return b.toString();
}

String _pair(String label, String value) =>
    value.trim().isEmpty ? '' : '<b>${esc(label)}:</b> ${esc(value)} &nbsp; ';

/// The block that says what a section is claiming, printed even when there is
/// a table under it, because "not recorded" and "nil" must never be left for
/// the reader to infer from an empty table.
String _sectionStatus(SectionStatus status, String subject, String nilReason) {
  switch (status) {
    case SectionStatus.recorded:
      return '';
    case SectionStatus.notRecorded:
      return '<div class="status"><b>NOT RECORDED</b> - this report makes no '
          'statement about ${esc(subject)}. It is <b>not</b> a record that '
          'there was none.</div>\n';
    case SectionStatus.nilOnSite:
      final reason = nilReason.trim().isEmpty
          ? 'No reason was given.'
          : 'Reason given: ${esc(nilReason)}';
      return '<div class="status nil"><b>NIL</b> - the preparer states there '
          'was no ${esc(subject)} on this date. $reason</div>\n';
  }
}
