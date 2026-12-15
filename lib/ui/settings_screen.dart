import 'package:flutter/material.dart';

import '../data/handover.dart';
import '../data/register_store.dart';
import '../domain/export.dart';
import '../domain/issues.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// The project this register is about, the scope work is recorded against,
/// the chain check, the ways out of the app, and the plain statement of what
/// this tool does not do.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final RegisterStore _store = RegisterScope.read(context);
  late final TextEditingController _project = TextEditingController(
    text: _store.register.projectName,
  );
  late final TextEditingController _contract = TextEditingController(
    text: _store.register.contractRef,
  );
  late final TextEditingController _contractor = TextEditingController(
    text: _store.register.contractorName,
  );
  late final TextEditingController _client = TextEditingController(
    text: _store.register.clientName,
  );

  @override
  void dispose() {
    _project.dispose();
    _contract.dispose();
    _contractor.dispose();
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final register = store.register;
    final chain = store.verify();

    return Scaffold(
      appBar: AppBar(title: const Text('Project and settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: <Widget>[
            const SectionHeading('The project'),
            TextField(
              controller: _project,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Project name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _contract,
              decoration: const InputDecoration(
                labelText: 'Contract or agreement number',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _contractor,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Contractor'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _client,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Client'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await store.setProject(
                  projectName: _project.text,
                  contractRef: _contract.text,
                  contractorName: _contractor.text,
                  clientName: _client.text,
                );
                messenger.showSnackBar(
                  const SnackBar(content: Text('Project details saved.')),
                );
              },
              child: const Text('Save project details'),
            ),

            const SectionHeading('Scope items'),
            Text(
              'Work in a report is recorded against one of these. Work with no '
              'scope item is flagged on the printed report, because it cannot '
              'be priced or measured against the contract.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            if (register.scope.isEmpty)
              const AlertBox(
                level: IssueLevel.warning,
                title: 'No scope items yet',
                body:
                    'Every block of work will be recorded against no scope '
                    'item until you add some.',
              ),
            for (final item in register.scope)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Card(
                  child: ListTile(
                    title: Text(item.title),
                    subtitle: item.ref.isEmpty ? null : Text(item.ref),
                    trailing: IconButton(
                      tooltip: 'Remove from the list',
                      icon: const Icon(Icons.close),
                      onPressed: () => _removeScope(store, item),
                    ),
                    onTap: () => _editScope(store, item),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add a scope item'),
              onPressed: () => _editScope(store, null),
            ),

            const SectionHeading('The chain over the register'),
            if (chain.needsAttention)
              AlertBox(
                title: chain.status == ChainStatus.broken
                    ? 'The register has been altered'
                    : 'The register cannot be checked',
                body: chain.headline,
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Chip2(
                            chain.status == ChainStatus.empty
                                ? 'EMPTY'
                                : 'INTACT',
                            ink: chain.status == ChainStatus.empty
                                ? null
                                : AppTheme.goodInk,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(chain.headline)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        'register head ${chain.headHash}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'What the chain does NOT catch: reports deleted from the end of '
              'the register. Nothing inside the register records how long it '
              'should be, so a truncated chain still verifies. Send the '
              'receipt below to the client regularly - once they hold the '
              'count and the head hash, a shorter register is visibly a '
              'different register. The chain also proves nothing about who '
              'wrote the register, or whether what it says is true.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Register receipt for the client'),
              onPressed: () => _hand(
                text: chainReceiptText(register, DateTime.now()),
                fileName: exportFileName('receipt', 'txt'),
                mimeType: 'text/plain',
                subject: 'DPR register receipt',
                advice: 'Paste it into a message to the client.',
              ),
            ),

            const SectionHeading('Taking the register out'),
            Text(
              'The register is on this device and nowhere else. There is no '
              'account, no server and no automatic backup: if the device is '
              'lost, wiped or reset, the register goes with it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.table_view_outlined),
              label: const Text('Summary sheet (CSV)'),
              onPressed: () => _hand(
                text: registerCsv(register),
                fileName: exportFileName('register', 'csv'),
                mimeType: 'text/csv',
                subject: 'DPR register summary',
                advice: 'Paste it into a file ending in .csv.',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.backup_outlined),
              label: const Text('Full backup, photographs included (JSON)'),
              onPressed: () => _hand(
                text: backupJson(register),
                fileName: exportFileName('backup', 'json'),
                mimeType: 'application/json',
                subject: 'DPR register backup',
                advice:
                    'Paste it into a file ending in .json and keep it '
                    'somewhere safe.',
              ),
            ),

            const SectionHeading('Who can read this register'),
            Text(
              'The register holds photographs that may show workers, and '
              'positions the device reported. It is one document in this '
              'device\'s own app storage. Anyone who can unlock this device '
              'and open this app can read all of it, and so can anyone '
              'holding a full backup of the device. Nothing is sent anywhere, '
              'and no part of it is copied into a filename: an export is '
              'named after the tool and its kind, and a report after its '
              'position in the register.',
              style: Theme.of(context).textTheme.bodySmall,
            ),

            const SectionHeading('What this tool does not do'),
            Text(
              'It records what the preparer says happened. It is not a '
              'measurement, a valuation, a certificate, or a determination of '
              'any claim, and it does not make anyone compliant with any '
              'contract. It fetches nothing: no weather, no map, no location '
              'lookup, no time from a server - which also means the recording '
              'time is only as right as this device\'s clock. Two devices '
              'cannot keep one register, and reports cannot be merged.',
              style: Theme.of(context).textTheme.bodySmall,
            ),

            const SizedBox(height: 22),
            OutlinedButton.icon(
              icon: const Icon(Icons.delete_forever_outlined),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.severeInk,
              ),
              label: const Text('Delete everything on this device'),
              onPressed: () => _deleteEverything(store),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hand({
    required String text,
    required String fileName,
    required String mimeType,
    required String subject,
    required String advice,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await handOver(
      text: text,
      fileName: fileName,
      mimeType: mimeType,
      subject: subject,
      clipboardAdvice: advice,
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

  Future<void> _editScope(RegisterStore store, ScopeItem? item) async {
    final values = await showLineSheet(
      context,
      title: item == null ? 'Add a scope item' : 'Edit this scope item',
      submitLabel: 'Save',
      note:
          'Reports already filed against this item keep the reference they '
          'were filed with.',
      fields: <FieldSpec>[
        FieldSpec.text(
          'Reference',
          hint: 'BOQ 4.2, WO-17',
          initial: item?.ref ?? '',
        ),
        FieldSpec.text(
          'Description',
          hint: 'RCC slab works',
          required: true,
          initial: item?.title ?? '',
        ),
      ],
    );
    if (values == null) return;
    await store.saveScopeItem(id: item?.id, ref: values[0], title: values[1]);
  }

  Future<void> _removeScope(RegisterStore store, ScopeItem item) async {
    final ok = await confirm(
      context,
      title: 'Remove "${item.title}" from the list?',
      body:
          'New work can no longer be recorded against it. Reports already '
          'filed against it are not changed: they keep the reference, and the '
          'report says the scope item is no longer in the project list.',
      confirmLabel: 'Remove',
    );
    if (ok) await store.removeScopeItem(item.id);
  }

  Future<void> _deleteEverything(RegisterStore store) async {
    final first = await confirm(
      context,
      title: 'Delete the whole register?',
      body:
          'Every report, every photograph and the chain over them. There is '
          'no copy anywhere else unless you took a backup.',
      confirmLabel: 'Continue',
    );
    if (!first || !mounted) return;
    final second = await confirm(
      context,
      title: 'This cannot be undone',
      body:
          '${store.register.dprs.length} report(s) will be gone from this '
          'device. Anything already sent to a client stays with the client, '
          'but this register will not.',
      confirmLabel: 'Delete everything',
    );
    if (!second || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await store.deleteEverything();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('The register on this device has been deleted.'),
      ),
    );
  }
}
