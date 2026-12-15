import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/handover.dart';
import '../domain/dates.dart';
import '../domain/dpr.dart';
import '../domain/export.dart';
import '../domain/issues.dart';
import '../domain/register.dart';
import '../domain/report_html.dart';
import 'app_scope.dart';
import 'dpr_form_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// One filed report, as it stands, with everything that weakens it said out
/// loud - and the button that turns it into the page the client gets.
class DprScreen extends StatelessWidget {
  const DprScreen({required this.dprId, super.key});

  final String dprId;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final register = store.register;
    final dpr = register.dprById(dprId);

    if (dpr == null) {
      // A report that is not there is a failure, not an empty screen.
      return Scaffold(
        appBar: AppBar(title: const Text('Report not found')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: AlertBox(
            title: 'This report is no longer in the register',
            body:
                'It was in the register when this screen opened and is not '
                'now. Nothing in this app deletes a filed report, so check '
                'the chain in settings.',
          ),
        ),
      );
    }

    final issues = issuesFor(dpr, register);
    final serial = register.serialOf(dpr.id);
    final supersededBy = register.dprs
        .where((d) => d.supersedesId == dpr.id)
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text('DPR ${dpr.reportDate.label}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: <Widget>[
            _FilingCard(dpr: dpr, register: register),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.print_outlined),
              label: const Text('Report for the client (print to PDF)'),
              onPressed: () => _shareReport(context, dpr, register, serial),
            ),
            const SizedBox(height: 6),
            Text(
              'Hands over one self-contained HTML page, laid out for A4. Open '
              'it and use your browser\'s Print, then choose Save as PDF. The '
              'page fetches nothing and works offline.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SectionHeading('Findings on this report'),
            IssueList(issues),
            if (supersededBy.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              AlertBox(
                level: IssueLevel.warning,
                title: 'Superseded',
                body:
                    'A later report filed '
                    '${stampLabel(supersededBy.last.recordedAt)} replaces '
                    'this one. Reason given: '
                    '${supersededBy.last.supersedeReason}',
              ),
            ],
            _manpower(context, dpr),
            _equipment(context, dpr),
            _progress(context, dpr, register),
            _materials(context, dpr),
            _weather(context, dpr),
            _photos(context, dpr),
            if (dpr.notes.isNotEmpty) ...<Widget>[
              const SectionHeading('Site notes'),
              Text(dpr.notes, style: Theme.of(context).textTheme.bodyMedium),
            ],
            const SectionHeading('Where this sits in the register'),
            _ChainFacts(dpr: dpr, register: register, serial: serial),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('File a correction for this day'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DprFormScreen(reportDate: dpr.reportDate),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'A filed report is never edited or deleted. A correction is a '
              'new report that names this one and says what was wrong; both '
              'stay in the register and the chain covers both.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareReport(
    BuildContext context,
    Dpr dpr,
    Register register,
    int serial,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await handOver(
      text: reportHtml(dpr, register, printedAt: DateTime.now()),
      fileName: reportFileName(serial),
      mimeType: 'text/html',
      subject: 'Daily progress report ${dpr.reportDate.iso}',
      clipboardAdvice:
          'Paste it into a file whose name ends in .html, open '
          'that file in a browser, and print it.',
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(result.message),
        duration: Duration(
          seconds: result.outcome == HandoverOutcome.shared ? 4 : 10,
        ),
      ),
    );
  }

  // ------------------------------------------------------------ sections

  Widget _statusBlock(
    BuildContext context,
    SectionStatus status,
    String subject,
    String nilReason,
  ) {
    if (status == SectionStatus.recorded) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AlertBox(
        level: status == SectionStatus.nilOnSite
            ? IssueLevel.warning
            : IssueLevel.severe,
        title: status == SectionStatus.nilOnSite ? 'NIL' : 'NOT RECORDED',
        body: status == SectionStatus.nilOnSite
            ? 'The preparer states there was no $subject on this date. '
                  '${nilReason.isEmpty ? 'No reason was given.' : 'Reason: $nilReason'}'
            : 'This report makes no statement about $subject. It is not a '
                  'record that there was none.',
      ),
    );
  }

  Widget _manpower(BuildContext context, Dpr dpr) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const SectionHeading('Manpower'),
      _statusBlock(
        context,
        dpr.manpowerStatus,
        'manpower on site',
        dpr.manpowerNilReason,
      ),
      if (dpr.manpowerStatus == SectionStatus.recorded) ...<Widget>[
        for (final line in dpr.manpower)
          _Row(left: line.trade, right: '${line.count}', note: line.note),
        const Divider(),
        _Row(
          left: 'Total from trades',
          right: '${dpr.manpowerFromTrades}',
          bold: true,
        ),
        if (dpr.headcountOnSite != null)
          _Row(
            left: 'Head count stated on site',
            right: '${dpr.headcountOnSite}',
            bold: true,
            note: dpr.headcountVariance == 0
                ? 'reconciles with the trades'
                : 'DOES NOT RECONCILE: difference of '
                      '${dpr.headcountVariance.abs()}',
            alarm: dpr.headcountVariance != 0,
          ),
      ],
    ],
  );

  Widget _equipment(BuildContext context, Dpr dpr) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const SectionHeading('Equipment'),
      _statusBlock(
        context,
        dpr.equipmentStatus,
        'equipment on site',
        dpr.equipmentNilReason,
      ),
      if (dpr.equipmentStatus == SectionStatus.recorded)
        for (final line in dpr.equipment)
          _Row(
            left: '${line.name} x${line.count}',
            right: '${line.hoursText} h',
            note: line.idleReason.isEmpty ? '' : 'idle: ${line.idleReason}',
          ),
    ],
  );

  Widget _progress(BuildContext context, Dpr dpr, Register register) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const SectionHeading('Work done, by block'),
      _statusBlock(
        context,
        dpr.progressStatus,
        'work done',
        dpr.progressNilReason,
      ),
      if (dpr.progressStatus == SectionStatus.recorded)
        for (final line in dpr.progress)
          _Row(
            left: line.block,
            right: '',
            note:
                '${line.activity}\n'
                '${line.scopeItemId.isEmpty ? 'NOT RECORDED AGAINST ANY SCOPE ITEM' : register.scopeById(line.scopeItemId)?.label ?? 'scope item no longer in the project list'}',
            alarm: line.scopeItemId.isEmpty,
          ),
    ],
  );

  Widget _materials(BuildContext context, Dpr dpr) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const SectionHeading('Materials received'),
      _statusBlock(
        context,
        dpr.materialsStatus,
        'material received',
        dpr.materialsNilReason,
      ),
      if (dpr.materialsStatus == SectionStatus.recorded)
        for (final line in dpr.materials)
          _Row(
            left: line.item,
            right: line.quantity.label,
            note: <String>[
              if (line.challanRef.isNotEmpty) 'challan ${line.challanRef}',
              if (line.supplier.isNotEmpty) line.supplier,
            ].join(' - '),
            alarm: !line.quantity.hasUnit,
          ),
    ],
  );

  Widget _weather(BuildContext context, Dpr dpr) {
    final w = dpr.weather;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeading('Weather'),
        if (w == null)
          const AlertBox(
            level: IssueLevel.notice,
            title: 'NOT RECORDED',
            body:
                'No weather was entered for this date. This app fetches no '
                'forecast or observation from anywhere, so a blank means '
                'nobody wrote it down.',
          )
        else ...<Widget>[
          _Row(left: 'Condition', right: w.condition),
          _Row(left: 'Rainfall recorded', right: w.rainfallText),
          _Row(left: 'Work stopped by weather', right: w.stoppageText),
          if (w.note.isNotEmpty) _Row(left: 'Note', right: '', note: w.note),
          const SizedBox(height: 6),
          Text(
            'Entered by the person on site. Never fetched from a weather '
            'service.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _photos(BuildContext context, Dpr dpr) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeading('Photographs'),
        if (dpr.photos.isEmpty)
          const AlertBox(
            level: IssueLevel.notice,
            title: 'NONE ATTACHED',
            body: 'No photographs were attached to this report.',
          )
        else ...<Widget>[
          for (final photo in dpr.photos)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                    child: Image.memory(
                      base64Decode(photo.bytesBase64),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Container(
                        height: 120,
                        color: scheme.surfaceContainerHighest,
                        alignment: Alignment.center,
                        child: const Text('This photograph will not open'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (photo.caption.isNotEmpty)
                    Text(
                      photo.caption,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  Text(
                    'Taken ${stampLabel(photo.takenAt)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  photo.geotag == null
                      ? const Chip2(
                          'NO POSITION RECORDED',
                          ink: AppTheme.warningInk,
                        )
                      : Text(
                          photo.geotag!.label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                ],
              ),
            ),
          Text(
            'A position is what the device reported about itself when the '
            'photograph was taken. It records where the device claimed to be, '
            'not proof that the work shown happened there.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _FilingCard extends StatelessWidget {
  const _FilingCard({required this.dpr, required this.register});

  final Dpr dpr;
  final Register register;

  @override
  Widget build(BuildContext context) {
    final late = !dpr.contemporaneous;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (late)
          AlertBox(
            level: dpr.recordedBeforeReportDate
                ? IssueLevel.severe
                : IssueLevel.warning,
            title: dpr.recordedBeforeReportDate
                ? 'Impossible recording time'
                : 'Filed late',
            body: dpr.filingLabel,
          )
        else
          const AlertBox(
            level: IssueLevel.notice,
            title: 'Contemporaneous',
            body: 'Recorded on the day it reports on.',
          ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _Row(
                  left: 'Report date',
                  right: dpr.reportDate.label,
                  note: 'asserted by the preparer',
                ),
                _Row(
                  left: 'Recorded',
                  right: stampLabel(dpr.recordedAt),
                  note: 'device clock, set when the report was filed',
                ),
                _Row(
                  left: 'Prepared by',
                  right: dpr.preparedBy.isEmpty ? 'not stated' : dpr.preparedBy,
                ),
                if (register.projectName.isNotEmpty)
                  _Row(left: 'Project', right: register.projectName),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ChainFacts extends StatelessWidget {
  const _ChainFacts({
    required this.dpr,
    required this.register,
    required this.serial,
  });

  final Dpr dpr;
  final Register register;
  final int serial;

  @override
  Widget build(BuildContext context) {
    final mono = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Entry $serial of ${register.dprs.length}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SelectableText(
              'canonical form ${dpr.canonicalVersion}\n'
              'this entry  ${dpr.entryHash}\n'
              'previous    ${dpr.prevHash}\n'
              'register head ${register.headHash}',
              style: mono,
            ),
            const SizedBox(height: 8),
            Text(
              'Each report carries the sha256 of the one before it, so '
              'changing or reordering anything already filed breaks the chain '
              'and the app names the report it breaks at. It does not detect '
              'reports deleted from the end - send the register receipt in '
              'settings to the client regularly, which is what makes that '
              'detectable.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// A label, a value and an optional note under them.
class _Row extends StatelessWidget {
  const _Row({
    required this.left,
    required this.right,
    this.note = '',
    this.bold = false,
    this.alarm = false,
  });

  final String left;
  final String right;
  final String note;
  final bool bold;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: Text(left, style: style)),
              if (right.isNotEmpty)
                Text(
                  right,
                  style: style?.copyWith(fontWeight: FontWeight.w600),
                ),
            ],
          ),
          if (note.isNotEmpty)
            Text(
              note,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: alarm
                    ? AppTheme.issueInk(IssueLevel.warning, scheme)
                    : scheme.onSurfaceVariant,
                fontWeight: alarm ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
        ],
      ),
    );
  }
}
