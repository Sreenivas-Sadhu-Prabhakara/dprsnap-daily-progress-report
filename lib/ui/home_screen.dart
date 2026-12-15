import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/dpr.dart';
import '../domain/issues.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'dpr_form_screen.dart';
import 'dpr_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The register, newest report first, with whatever is wrong at the top.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final register = store.register;
    final chain = store.verify();
    final reports = register.newestFirst;
    final superseded = register.supersededIds;
    final today = SiteDate.from(DateTime.now());
    final standingToday = register.standingDprFor(today);

    return Scaffold(
      appBar: AppBar(
        title: const Text('DPRsnap'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Project and settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: <Widget>[
            if (store.loadProblem != null) ...<Widget>[
              AlertBox(
                title: 'The stored register would not open',
                body: store.loadProblem!,
              ),
              const SizedBox(height: 12),
            ],
            if (store.saveProblem != null) ...<Widget>[
              AlertBox(
                title: 'Nothing is being saved',
                body: store.saveProblem!,
              ),
              const SizedBox(height: 12),
            ],
            if (!store.isPersistent && store.saveProblem == null) ...<Widget>[
              const AlertBox(
                title: 'This device gave the app no storage',
                body:
                    'Reports will stay only while the app is open. Do not '
                    'rely on anything filed here.',
              ),
              const SizedBox(height: 12),
            ],
            _ChainCard(chain: chain, register: register),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(
                standingToday == null
                    ? 'File the report for today'
                    : 'File a correction for today',
              ),
              onPressed: () => _openForm(context, today),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.event_outlined),
              label: const Text('File for an earlier day'),
              onPressed: () => _pickDayAndOpen(context),
            ),
            const SizedBox(height: 20),
            if (reports.isEmpty)
              const _EmptyRegister()
            else
              ...reports.map(
                (dpr) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ReportTile(
                    dpr: dpr,
                    register: register,
                    superseded: superseded.contains(dpr.id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openForm(BuildContext context, SiteDate date) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DprFormScreen(reportDate: date)),
    );
  }

  Future<void> _pickDayAndOpen(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 3),
      // No future days: a daily progress report is a record of a day that has
      // happened, and the save path refuses one anyway.
      lastDate: now,
      helpText: 'Which day is the report about?',
    );
    if (picked == null || !context.mounted) return;
    await _openForm(context, SiteDate.from(picked));
  }
}

class _ChainCard extends StatelessWidget {
  const _ChainCard({required this.chain, required this.register});

  final ChainVerification chain;
  final Register register;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (chain.needsAttention) {
      return AlertBox(
        title: chain.status == ChainStatus.broken
            ? 'The register has been altered'
            : 'The register cannot be checked',
        body: chain.headline,
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              register.projectName.isEmpty
                  ? 'No project name set'
                  : register.projectName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (register.contractRef.isNotEmpty)
              Text(
                register.contractRef,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Chip2(
                  chain.status == ChainStatus.empty ? 'EMPTY' : 'CHAIN INTACT',
                  ink: chain.status == ChainStatus.empty
                      ? scheme.onSurfaceVariant
                      : AppTheme.goodInk,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    chain.headline,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRegister extends StatelessWidget {
  const _EmptyRegister();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'No reports filed yet',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'A daily progress report is worth most on the day it is about. '
              'This app stamps every report with the device clock when you '
              'file it, keeps the day you say it is about as a separate '
              'field, and marks any report filed after its own day as filed '
              'late, on the report itself.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Text(
              'Set the project name and the scope list in settings first, so '
              'work can be recorded against a scope item.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.dpr,
    required this.register,
    required this.superseded,
  });

  final Dpr dpr;
  final Register register;
  final bool superseded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final issues = issuesFor(dpr, register);
    final worst = worstLevel(issues);

    return Card(
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => DprScreen(dprId: dpr.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      dpr.reportDate.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (dpr.filedLate)
                    Chip2(
                      'FILED LATE +${dpr.daysLate}d',
                      ink: AppTheme.warningInk,
                    )
                  else if (dpr.recordedBeforeReportDate)
                    const Chip2('IMPOSSIBLE TIME', ink: AppTheme.severeInk)
                  else
                    const Chip2('SAME DAY', ink: AppTheme.goodInk),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Recorded ${stampLabel(dpr.recordedAt)}'
                '${dpr.preparedBy.isEmpty ? '' : ' by ${dpr.preparedBy}'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(
                _manpowerLine(),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              Text(_workLine(), style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  if (superseded)
                    const Chip2('SUPERSEDED', ink: AppTheme.warningInk),
                  if (dpr.supersedesId != null)
                    const Chip2('CORRECTION', ink: AppTheme.warningInk),
                  if (dpr.recordsNothing)
                    const Chip2('RECORDS NOTHING', ink: AppTheme.severeInk),
                  if (dpr.photos.isNotEmpty)
                    Chip2(
                      '${dpr.photos.length} PHOTO'
                      '${dpr.photos.length == 1 ? '' : 'S'}',
                    ),
                  if (worst != null)
                    Chip2(
                      '${issues.length} FINDING${issues.length == 1 ? '' : 'S'}',
                      ink: AppTheme.issueInk(worst, scheme),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Never "0 workers" when nothing was written down: the two readings of an
  /// empty section are kept apart here as everywhere else.
  String _manpowerLine() => switch (dpr.manpowerStatus) {
    SectionStatus.notRecorded => 'Manpower: no manpower recorded',
    SectionStatus.nilOnSite => 'Manpower: NIL - no workers on site',
    SectionStatus.recorded =>
      'Manpower: ${dpr.effectiveHeadcount} across '
          '${dpr.manpower.length} trade'
          '${dpr.manpower.length == 1 ? '' : 's'}'
          '${dpr.headcountVariance == 0 ? '' : ' (does not reconcile)'}',
  };

  String _workLine() => switch (dpr.progressStatus) {
    SectionStatus.notRecorded => 'Work: no work recorded',
    SectionStatus.nilOnSite => 'Work: NIL - no work done on site',
    SectionStatus.recorded =>
      'Work: ${dpr.progress.length} block'
          '${dpr.progress.length == 1 ? '' : 's'}',
  };
}
