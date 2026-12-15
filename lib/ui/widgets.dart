import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/dpr.dart';
import '../domain/issues.dart';
import 'theme.dart';

/// A loud box. Used for anything the user must not be able to scroll past: the
/// storage failing, the chain broken, a report that records nothing.
class AlertBox extends StatelessWidget {
  const AlertBox({
    required this.title,
    required this.body,
    this.level = IssueLevel.severe,
    this.action,
    super.key,
  });

  final String title;
  final String body;
  final IssueLevel level;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = AppTheme.issueInk(level, scheme);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.10),
        border: Border(left: BorderSide(color: ink, width: 4)),
        borderRadius: const BorderRadius.all(Radius.circular(8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(body, style: Theme.of(context).textTheme.bodyMedium),
          if (action != null) ...<Widget>[const SizedBox(height: 8), action!],
        ],
      ),
    );
  }
}

/// A small word on a coloured ground: "FILED LATE", "NIL", "SUPERSEDED".
class Chip2 extends StatelessWidget {
  const Chip2(this.label, {this.ink, super.key});

  final String label;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colour = ink ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.14),
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: colour,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// The findings on a report, in full. Never summarised to a count, because a
/// count is exactly what a reader skips.
class IssueList extends StatelessWidget {
  const IssueList(this.issues, {super.key});

  final List<DprIssue> issues;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (issues.isEmpty) {
      return Text(
        'No defects found in the completeness checks this tool runs. That is '
        'a statement about this form being filled in, not about the work.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: issues.map((issue) {
        final ink = AppTheme.issueInk(issue.level, scheme);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 2, right: 8),
                child: Chip2(issue.level.name.toUpperCase(), ink: ink),
              ),
              Expanded(
                child: Text(
                  issue.message,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

/// A heading with a rule under it, to break a long form into readable parts.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {this.trailing, super.key});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The three-way choice that keeps "nothing was written down" apart from
/// "there was none on site".
///
/// It has no default that means either of those: a section starts as *not
/// recorded* and only becomes a nil return when somebody says so.
class SectionStatusPicker extends StatelessWidget {
  const SectionStatusPicker({
    required this.subject,
    required this.status,
    required this.onChanged,
    super.key,
  });

  /// What the section is about, in a word: `manpower`, `equipment`.
  final String subject;
  final SectionStatus status;
  final ValueChanged<SectionStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SegmentedButton<SectionStatus>(
          segments: const <ButtonSegment<SectionStatus>>[
            ButtonSegment<SectionStatus>(
              value: SectionStatus.notRecorded,
              label: Text('Not recorded'),
            ),
            ButtonSegment<SectionStatus>(
              value: SectionStatus.nilOnSite,
              label: Text('None on site'),
            ),
            ButtonSegment<SectionStatus>(
              value: SectionStatus.recorded,
              label: Text('Recorded'),
            ),
          ],
          selected: <SectionStatus>{status},
          showSelectedIcon: false,
          onSelectionChanged: (set) => onChanged(set.first),
        ),
        const SizedBox(height: 6),
        Text(
          status.headline(subject),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: status == SectionStatus.recorded
                ? scheme.onSurfaceVariant
                : AppTheme.issueInk(
                    status == SectionStatus.nilOnSite
                        ? IssueLevel.warning
                        : IssueLevel.severe,
                    scheme,
                  ),
          ),
        ),
      ],
    );
  }
}

/// What one field of a line sheet asks for.
class FieldSpec {
  const FieldSpec.text(
    this.label, {
    this.hint = '',
    this.required = false,
    this.initial = '',
  }) : numeric = false,
       options = null;

  const FieldSpec.number(
    this.label, {
    this.hint = '',
    this.required = false,
    this.initial = '',
  }) : numeric = true,
       options = null;

  /// A picker. Every option carries an explicit value; nothing is ever
  /// submitted because it happened to be the label on screen.
  const FieldSpec.choice(
    this.label, {
    required this.options,
    this.initial = '',
    this.required = false,
  }) : numeric = false,
       hint = '';

  final String label;
  final String hint;
  final bool required;
  final bool numeric;
  final String initial;

  /// Value, then what the user reads. The value is what comes back.
  final List<(String, String)>? options;
}

/// Asks for one line of a section and gives back its fields, or null if the
/// user backed out.
Future<List<String>?> showLineSheet(
  BuildContext context, {
  required String title,
  required List<FieldSpec> fields,
  String submitLabel = 'Add',
  String? note,
}) => showModalBottomSheet<List<String>>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _LineSheet(
    title: title,
    fields: fields,
    submitLabel: submitLabel,
    note: note,
  ),
);

class _LineSheet extends StatefulWidget {
  const _LineSheet({
    required this.title,
    required this.fields,
    required this.submitLabel,
    this.note,
  });

  final String title;
  final List<FieldSpec> fields;
  final String submitLabel;
  final String? note;

  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  late final List<TextEditingController> _controllers = widget.fields
      .map((f) => TextEditingController(text: f.initial))
      .toList();
  late final List<String> _choices = widget.fields
      .map(
        (f) => f.initial.isNotEmpty
            ? f.initial
            : (f.options == null || f.options!.isEmpty
                  ? ''
                  : f.options!.first.$1),
      )
      .toList();

  String? _problem;

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final values = <String>[];
    for (var i = 0; i < widget.fields.length; i++) {
      final field = widget.fields[i];
      final value = field.options != null
          ? _choices[i]
          : _controllers[i].text.trim();
      if (field.required && value.isEmpty) {
        setState(() => _problem = '${field.label} is needed.');
        return;
      }
      values.add(value);
    }
    Navigator.of(context).pop(values);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 18,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            if (widget.note != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(widget.note!, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 14),
            for (var i = 0; i < widget.fields.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _field(i),
              ),
            if (_problem != null) ...<Widget>[
              AlertBox(
                title: 'Not added',
                body: _problem!,
                level: IssueLevel.warning,
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(widget.submitLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(int i) {
    final field = widget.fields[i];
    final options = field.options;
    if (options != null) {
      return DropdownButtonFormField<String>(
        initialValue: _choices[i].isEmpty ? null : _choices[i],
        decoration: InputDecoration(labelText: field.label),
        items: options
            .map(
              (option) => DropdownMenuItem<String>(
                // Explicit value, never the label text.
                value: option.$1,
                child: Text(option.$2, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: (value) => setState(() => _choices[i] = value ?? ''),
      );
    }
    return TextField(
      controller: _controllers[i],
      keyboardType: field.numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: field.numeric
          ? <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ]
          : null,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: field.label,
        hintText: field.hint.isEmpty ? null : field.hint,
      ),
    );
  }
}

/// Yes/no, with the consequence spelled out. Used before anything that cannot
/// be undone.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  String confirmLabel = 'Yes',
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return answer ?? false;
}
