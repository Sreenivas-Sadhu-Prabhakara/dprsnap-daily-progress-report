import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/register_store.dart';
import '../domain/dates.dart';
import '../domain/dpr.dart';
import '../domain/issues.dart';
import '../domain/quantity.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'dpr_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Filling in one day's report.
///
/// The screen builds a [DprDraft] and hands it to [RegisterStore.fileDpr].
/// There is no field here for the recording time and no way to add one: the
/// draft type does not have one, and the store reads the device clock itself.
class DprFormScreen extends StatefulWidget {
  const DprFormScreen({required this.reportDate, super.key});

  final SiteDate reportDate;

  @override
  State<DprFormScreen> createState() => _DprFormScreenState();
}

class _DprFormScreenState extends State<DprFormScreen> {
  late final DprDraft _draft = DprDraft(reportDate: widget.reportDate);

  final TextEditingController _preparedBy = TextEditingController();
  final TextEditingController _headcount = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _manpowerNil = TextEditingController();
  final TextEditingController _equipmentNil = TextEditingController();
  final TextEditingController _progressNil = TextEditingController();
  final TextEditingController _materialsNil = TextEditingController();
  final TextEditingController _rainfall = TextEditingController();
  final TextEditingController _stoppage = TextEditingController();
  final TextEditingController _weatherNote = TextEditingController();
  final TextEditingController _otherCondition = TextEditingController();
  final TextEditingController _supersedeReason = TextEditingController();

  String _condition = '';
  String? _refusal;
  String? _captureMessage;
  bool _filing = false;

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _preparedBy,
      _headcount,
      _notes,
      _manpowerNil,
      _equipmentNil,
      _progressNil,
      _materialsNil,
      _rainfall,
      _stoppage,
      _weatherNote,
      _otherCondition,
      _supersedeReason,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _daysLate =>
      widget.reportDate.daysUntil(SiteDate.from(DateTime.now()));

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final standing = store.register.standingDprFor(widget.reportDate);

    return Scaffold(
      appBar: AppBar(title: Text('DPR ${widget.reportDate.label}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: <Widget>[
            _dateCard(),
            const SizedBox(height: 14),
            TextField(
              controller: _preparedBy,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Prepared by (name and role)',
                hintText: 'R. Nair, site engineer',
              ),
            ),
            if (standing != null) ...<Widget>[
              const SizedBox(height: 14),
              _correctionCard(standing),
            ],
            const SizedBox(height: 6),
            _manpowerSection(),
            _equipmentSection(),
            _progressSection(store.register),
            _materialsSection(),
            _weatherSection(),
            _photoSection(),
            const SectionHeading('Site notes'),
            TextField(
              controller: _notes,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Anything else worth recording',
                hintText: 'Visits, instructions, stoppages, safety events',
              ),
            ),
            const SizedBox(height: 22),
            if (_refusal != null) ...<Widget>[
              AlertBox(title: 'Not filed', body: _refusal!),
              const SizedBox(height: 14),
            ],
            FilledButton.icon(
              icon: const Icon(Icons.lock_outline),
              label: Text(_filing ? 'Filing...' : 'File this report'),
              onPressed: _filing ? null : () => _file(store, standing),
            ),
            const SizedBox(height: 8),
            Text(
              'Once filed, a report cannot be edited or deleted. A mistake is '
              'corrected by filing a new report that says what it replaces, '
              'and both stay in the register.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ the dates

  Widget _dateCard() {
    final late = _daysLate > 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Report date: ${widget.reportDate.label}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'The recording time is taken from this device when you press '
              'File, and cannot be set by hand.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (late) ...<Widget>[
              const SizedBox(height: 10),
              AlertBox(
                level: IssueLevel.warning,
                title: 'This will be marked FILED LATE',
                body:
                    'Today is ${SiteDate.from(DateTime.now()).label}, so '
                    'this report will carry "filed late by $_daysLate day'
                    '${_daysLate == 1 ? '' : 's'}" on its own face. A reader '
                    'deciding a delay or extension-of-time claim needs to '
                    'know which reports were written on the day.',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _correctionCard(Dpr standing) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'This will be a correction',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'A report for ${widget.reportDate.label} was already filed '
              '(recorded ${stampLabel(standing.recordedAt)}). The register is '
              'append-only, so that report stays exactly as it is. This one '
              'will be filed as superseding it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _supersedeReason,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What was wrong with the earlier report?',
                hintText: 'Helper count was 9, the gate register says 12',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------- the sections

  Widget _section({
    required String title,
    required String subject,
    required SectionStatus status,
    required ValueChanged<SectionStatus> onStatus,
    required TextEditingController nilReason,
    required VoidCallback onAdd,
    required String addLabel,
    required List<Widget> lines,
    List<Widget> extras = const <Widget>[],
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeading(title),
        SectionStatusPicker(
          subject: subject,
          status: status,
          onChanged: onStatus,
        ),
        if (status == SectionStatus.nilOnSite) ...<Widget>[
          const SizedBox(height: 10),
          TextField(
            controller: nilReason,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Why was there none? (strongly recommended)',
              hintText: 'Continuous rain from 06:00, site flooded',
            ),
          ),
        ],
        if (status == SectionStatus.recorded) ...<Widget>[
          const SizedBox(height: 10),
          ...lines,
          ...extras,
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: Text(addLabel),
            onPressed: onAdd,
          ),
        ],
      ],
    );
  }

  Widget _lineTile(String title, String subtitle, VoidCallback onRemove) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Card(
        child: ListTile(
          title: Text(title),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: IconButton(
            tooltip: 'Remove this line',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ),
      ),
    );
  }

  Widget _manpowerSection() => _section(
    title: 'Manpower',
    subject: 'manpower on site',
    status: _draft.manpowerStatus,
    onStatus: (s) => setState(() => _draft.manpowerStatus = s),
    nilReason: _manpowerNil,
    addLabel: 'Add a trade',
    onAdd: _addTrade,
    lines: <Widget>[
      for (var i = 0; i < _draft.manpower.length; i++)
        _lineTile(
          '${_draft.manpower[i].trade}: ${_draft.manpower[i].count}',
          _draft.manpower[i].note,
          () => setState(
            () =>
                _draft.manpower = List<ManpowerLine>.of(_draft.manpower)
                  ..removeAt(i),
          ),
        ),
    ],
    extras: <Widget>[
      const SizedBox(height: 4),
      TextField(
        controller: _headcount,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Head count on site (gate register), if you have one',
          helperText: _headcountHelper(),
          helperMaxLines: 3,
        ),
      ),
    ],
  );

  String _headcountHelper() {
    final trades = _draft.manpower.fold<int>(0, (s, l) => s + l.count);
    final stated = int.tryParse(_headcount.text.trim());
    if (stated == null) {
      return 'Leave blank and the trades are the head count ($trades).';
    }
    final variance = stated - trades;
    if (variance == 0) return 'Reconciles with the trades ($trades).';
    return 'DOES NOT RECONCILE: the trades add up to $trades, a difference of '
        '${variance.abs()}. Both figures will be printed as entered.';
  }

  Future<void> _addTrade() async {
    final values = await showLineSheet(
      context,
      title: 'Add a trade',
      note:
          'A trade that was expected and did not turn up is worth a line '
          'reading zero.',
      fields: const <FieldSpec>[
        FieldSpec.text(
          'Trade',
          hint: 'mason, bar bender, helper',
          required: true,
        ),
        FieldSpec.number('How many', required: true),
        FieldSpec.text('Note', hint: 'worked the night shift'),
      ],
    );
    if (values == null) return;
    final count = int.tryParse(values[1]);
    if (count == null || count < 0) return;
    setState(
      () => _draft.manpower = <ManpowerLine>[
        ..._draft.manpower,
        ManpowerLine(trade: values[0], count: count, note: values[2]),
      ],
    );
  }

  Widget _equipmentSection() => _section(
    title: 'Equipment',
    subject: 'equipment on site',
    status: _draft.equipmentStatus,
    onStatus: (s) => setState(() => _draft.equipmentStatus = s),
    nilReason: _equipmentNil,
    addLabel: 'Add equipment',
    onAdd: _addEquipment,
    lines: <Widget>[
      for (var i = 0; i < _draft.equipment.length; i++)
        _lineTile(
          '${_draft.equipment[i].name} x${_draft.equipment[i].count}: '
          '${_draft.equipment[i].hoursText} h',
          _draft.equipment[i].idleReason.isEmpty
              ? ''
              : 'Idle: ${_draft.equipment[i].idleReason}',
          () => setState(
            () =>
                _draft.equipment = List<EquipmentLine>.of(_draft.equipment)
                  ..removeAt(i),
          ),
        ),
    ],
  );

  Future<void> _addEquipment() async {
    final values = await showLineSheet(
      context,
      title: 'Add equipment',
      note:
          'A machine that stood idle all day is the line a delay claim is '
          'built from, so give the reason.',
      fields: const <FieldSpec>[
        FieldSpec.text(
          'Equipment',
          hint: 'excavator, transit mixer',
          required: true,
        ),
        FieldSpec.number('How many', initial: '1', required: true),
        FieldSpec.number('Hours worked', hint: '6.5'),
        FieldSpec.text('If idle, why', hint: 'waiting on the pump line'),
      ],
    );
    if (values == null) return;
    final count = int.tryParse(values[1]);
    if (count == null || count < 0) return;
    final hours = Quantity.parseThousandths(values[2]) ?? 0;
    setState(
      () => _draft.equipment = <EquipmentLine>[
        ..._draft.equipment,
        EquipmentLine(
          name: values[0],
          count: count,
          // Hours are held in tenths; the sheet accepts up to three
          // decimals, so anything finer is truncated to a tenth here.
          hoursTenths: hours ~/ 100,
          idleReason: values[3],
        ),
      ],
    );
  }

  Widget _progressSection(Register register) => _section(
    title: 'Work done, by block',
    subject: 'work done',
    status: _draft.progressStatus,
    onStatus: (s) => setState(() => _draft.progressStatus = s),
    nilReason: _progressNil,
    addLabel: 'Add work in a block',
    onAdd: () => _addProgress(register),
    lines: <Widget>[
      for (var i = 0; i < _draft.progress.length; i++)
        _lineTile(
          '${_draft.progress[i].block}: ${_draft.progress[i].activity}',
          _draft.progress[i].scopeItemId.isEmpty
              ? 'NOT AGAINST ANY SCOPE ITEM'
              : register.scopeById(_draft.progress[i].scopeItemId)?.label ??
                    'scope item no longer in the project list',
          () => setState(
            () =>
                _draft.progress = List<BlockProgress>.of(_draft.progress)
                  ..removeAt(i),
          ),
        ),
    ],
  );

  Future<void> _addProgress(Register register) async {
    final values = await showLineSheet(
      context,
      title: 'Add work in a block',
      note: register.scope.isEmpty
          ? 'There are no scope items in this project yet. Add them in '
                'settings: work recorded against no scope cannot be priced or '
                'measured against the contract.'
          : 'Work recorded against no scope item is flagged on the report.',
      fields: <FieldSpec>[
        const FieldSpec.text(
          'Block or location',
          hint: 'Tower B 4th floor, Ch. 2+400',
          required: true,
        ),
        const FieldSpec.text(
          'Work done',
          hint: 'slab reinforcement, bay 3',
          required: true,
        ),
        FieldSpec.choice(
          'Scope item',
          options: <(String, String)>[
            // An explicit empty value, so choosing "none" submits nothing
            // rather than the words on the button.
            ('', 'No scope item (will be flagged)'),
            ...register.scope.map((s) => (s.id, s.label)),
          ],
        ),
        const FieldSpec.text('Note'),
      ],
    );
    if (values == null) return;
    setState(
      () => _draft.progress = <BlockProgress>[
        ..._draft.progress,
        BlockProgress(
          block: values[0],
          activity: values[1],
          scopeItemId: values[2],
          note: values[3],
        ),
      ],
    );
  }

  Widget _materialsSection() => _section(
    title: 'Materials received',
    subject: 'material received',
    status: _draft.materialsStatus,
    onStatus: (s) => setState(() => _draft.materialsStatus = s),
    nilReason: _materialsNil,
    addLabel: 'Add a delivery',
    onAdd: _addMaterial,
    lines: <Widget>[
      for (var i = 0; i < _draft.materials.length; i++)
        _lineTile(
          '${_draft.materials[i].item}: '
          '${_draft.materials[i].quantity.label}',
          <String>[
            if (_draft.materials[i].challanRef.isNotEmpty)
              'Challan ${_draft.materials[i].challanRef}',
            if (_draft.materials[i].supplier.isNotEmpty)
              _draft.materials[i].supplier,
          ].join(' - '),
          () => setState(
            () =>
                _draft.materials = List<MaterialReceipt>.of(_draft.materials)
                  ..removeAt(i),
          ),
        ),
    ],
  );

  Future<void> _addMaterial() async {
    final values = await showLineSheet(
      context,
      title: 'Add a delivery',
      note:
          'A quantity with no unit cannot be reconciled against a challan, '
          'so it is flagged on the report rather than given a unit.',
      fields: <FieldSpec>[
        const FieldSpec.text('Material', hint: 'cement OPC 53', required: true),
        const FieldSpec.number('Quantity', hint: '12.5', required: true),
        FieldSpec.choice(
          'Unit',
          options: <(String, String)>[
            ('', 'No unit (will be flagged)'),
            ...suggestedUnits.map((u) => (u, u)),
          ],
        ),
        const FieldSpec.text('Challan / DR number', hint: 'DC-4471'),
        const FieldSpec.text('Supplier'),
      ],
    );
    if (values == null) return;
    final thousandths = Quantity.parseThousandths(values[1]);
    if (thousandths == null) {
      setState(
        () => _refusal =
            'That quantity could not be read exactly: "${values[1]}". Use up to '
            'three decimal places.',
      );
      return;
    }
    setState(() {
      _refusal = null;
      _draft.materials = <MaterialReceipt>[
        ..._draft.materials,
        MaterialReceipt(
          item: values[0],
          quantity: Quantity(thousandths: thousandths, unit: values[2]),
          challanRef: values[3],
          supplier: values[4],
        ),
      ];
    });
  }

  // ----------------------------------------------------------- weather

  Widget _weatherSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeading('Weather'),
        Text(
          'Entered by you, from the work face. This app contacts no weather '
          'service and never will, so a blank here means nobody wrote it '
          'down.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _condition.isEmpty ? null : _condition,
          decoration: const InputDecoration(labelText: 'Condition'),
          items: <DropdownMenuItem<String>>[
            const DropdownMenuItem<String>(
              value: '',
              child: Text('Not recorded'),
            ),
            ...weatherConditions.map(
              (c) => DropdownMenuItem<String>(value: c, child: Text(c)),
            ),
            const DropdownMenuItem<String>(
              value: 'other',
              child: Text('Other (type it below)'),
            ),
          ],
          onChanged: (value) => setState(() => _condition = value ?? ''),
        ),
        if (_condition == 'other') ...<Widget>[
          const SizedBox(height: 10),
          TextField(
            controller: _otherCondition,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Condition, in words'),
          ),
        ],
        if (_condition.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _rainfall,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Rainfall (mm)'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _stoppage,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Work stopped (hours)',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _weatherNote,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note',
              hintText: 'No gauge on site; rain judged by eye',
            ),
          ),
        ],
      ],
    );
  }

  // --------------------------------------------------------- photographs

  Widget _photoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeading(
          'Photographs (${_draft.photos.length} of '
          '$maxPhotosPerReport)',
        ),
        Text(
          'A position comes from this device only. It records where the '
          'device said it was, not proof that the work happened there, and '
          'the printed report says so.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        if (_captureMessage != null) ...<Widget>[
          AlertBox(
            level: IssueLevel.warning,
            title: 'About the last photograph',
            body: _captureMessage!,
          ),
          const SizedBox(height: 10),
        ],
        for (var i = 0; i < _draft.photos.length; i++)
          _photoTile(_draft.photos[i], i),
        if (_draft.photos.length < maxPhotosPerReport)
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Camera'),
                  onPressed: () => _addPhoto(fromGallery: false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Gallery'),
                  onPressed: () => _addPhoto(fromGallery: true),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _photoTile(SitePhoto photo, int index) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                child: Image.memory(
                  base64Decode(photo.bytesBase64),
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Container(
                    width: 72,
                    height: 72,
                    color: scheme.surfaceContainerHighest,
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Taken ${stampLabel(photo.takenAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                    photo.geotag == null
                        ? const Chip2('NO POSITION', ink: AppTheme.warningInk)
                        : Text(
                            photo.geotag!.label,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                    const SizedBox(height: 6),
                    TextField(
                      onChanged: (text) => _draft.photos[index] = SitePhoto(
                        id: photo.id,
                        bytesBase64: photo.bytesBase64,
                        takenAt: photo.takenAt,
                        caption: text,
                        geotag: photo.geotag,
                      ),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Caption',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove this photograph',
                icon: const Icon(Icons.close),
                onPressed: () => setState(
                  () =>
                      _draft.photos = List<SitePhoto>.of(_draft.photos)
                        ..removeAt(index),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addPhoto({required bool fromGallery}) async {
    final result = await CaptureScope.of(
      context,
    ).capture(fromGallery: fromGallery);
    if (!mounted) return;
    setState(() {
      _captureMessage = result.problem ?? result.locationProblem;
      final photo = result.photo;
      if (photo != null) {
        _draft.photos = <SitePhoto>[..._draft.photos, photo];
      }
    });
  }

  // -------------------------------------------------------------- filing

  Future<void> _file(RegisterStore store, Dpr? standing) async {
    setState(() {
      _filing = true;
      _refusal = null;
    });

    _draft
      ..preparedBy = _preparedBy.text
      ..notes = _notes.text
      ..manpowerNilReason = _manpowerNil.text
      ..equipmentNilReason = _equipmentNil.text
      ..progressNilReason = _progressNil.text
      ..materialsNilReason = _materialsNil.text
      ..headcountOnSite = int.tryParse(_headcount.text.trim())
      ..weather = _weather()
      ..supersedesId = standing?.id
      ..supersedeReason = _supersedeReason.text;

    final outcome = await store.fileDpr(_draft);
    if (!mounted) return;

    if (!outcome.wasFiled) {
      setState(() {
        _filing = false;
        _refusal = outcome.refusedBecause;
      });
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => DprScreen(dprId: outcome.filed!.id),
      ),
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          outcome.isSafe
              ? 'Filed and hashed into the register.'
              : outcome.storageProblem!,
        ),
        duration: Duration(seconds: outcome.isSafe ? 3 : 10),
      ),
    );
  }

  Weather? _weather() {
    if (_condition.isEmpty) return null;
    final condition = _condition == 'other'
        ? _otherCondition.text.trim()
        : _condition;
    if (condition.isEmpty) return null;
    return Weather(
      condition: condition,
      rainfallTenthsMm: (Quantity.parseThousandths(_rainfall.text) ?? 0) ~/ 100,
      workStoppedTenthsHour:
          (Quantity.parseThousandths(_stoppage.text) ?? 0) ~/ 100,
      note: _weatherNote.text.trim(),
    );
  }
}
