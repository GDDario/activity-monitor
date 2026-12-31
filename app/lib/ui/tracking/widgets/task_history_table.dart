import 'dart:math';
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/tracking/tracking_strings.dart';

/// Whether values in [unit] are read as hours and minutes on wide windows.
bool isDurationUnit(String? unit) => unit == 'seconds';

/// A saved value of a setup or log field, in words. A [unit] of seconds reads
/// as hours and minutes.
String trackingValueText(
  TrackingStrings l,
  Object? value, {
  bool builtin = false,
  String? unit,
}) {
  if (value is bool) return value ? l.tr('Yes', 'Sim') : l.tr('No', 'Não');
  if (value is num) {
    return isDurationUnit(unit) ? l.duration(value) : l.number(value);
  }
  if (value is List) {
    return value
        .map((v) {
          final m = v as Map;
          if (m.containsKey('exercise')) {
            return '${m['exercise']} · ${m['reps']} ${l.text('reps')}${m['weight'] == null ? '' : ' · ${m['weight']} ${m['unit'] ?? 'kg'}'}';
          }
          if (m.containsKey('episode')) {
            return '${l.text('season')} ${m['season'] ?? 1}, ${l.text('episode')} ${m['episode']}';
          }
          return '${m['done'] == true ? '✓' : '○'} ${m['title']}';
        })
        .join('\n');
  }
  return builtin ? l.text(value?.toString() ?? '') : value?.toString() ?? '';
}

/// When a log happened, on this device.
String activityDate(BuildContext context, ActivityLog log) {
  final at = log.recordedAt.toLocal();
  return '${MaterialLocalizations.of(context).formatMediumDate(at)} · ${TimeOfDay.fromDateTime(at).format(context)}';
}

/// The activity history with one column per recorded field. It scrolls
/// sideways when the columns do not fit.
class TaskHistoryTable extends StatefulWidget {
  const TaskHistoryTable({
    super.key,
    required this.logs,
    required this.typeId,
    required this.onEdit,
    required this.onDelete,
  });

  /// Newest first.
  final List<ActivityLog> logs;

  /// The task's current type; logs of other types say theirs.
  final String typeId;
  final ValueChanged<ActivityLog> onEdit, onDelete;

  @override
  State<TaskHistoryTable> createState() => _TaskHistoryTableState();
}

class _TaskHistoryTableState extends State<TaskHistoryTable> {
  final _scroll = ScrollController();

  /// The two 48 px buttons.
  static const _actions = 96.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = TrackingStrings.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final fields = <String, ({String label, bool wide})>{};
    for (final log in widget.logs) {
      for (final f in log.type.fields) {
        if (!log.values.containsKey(f.id)) continue;
        fields.putIfAbsent(
          f.id,
          () => (
            label: l.field(f, builtin: log.type.builtin),
            wide: !f.numeric && f.kind != FieldKind.checkbox,
          ),
        );
      }
    }
    final typed = widget.logs.any((log) => log.type.id != widget.typeId);
    final names = [
      l.tr('Date', 'Data'),
      if (typed) l.text('type'),
      for (final field in fields.values) field.label,
    ];
    final widths = <double>[
      180,
      if (typed) 120,
      for (final field in fields.values) field.wide ? 170 : 96,
    ];
    List<String> cells(ActivityLog log) => [
      activityDate(context, log),
      if (typed) l.type(log.type),
      for (final id in fields.keys)
        if (log.type.fields.where((f) => f.id == id).firstOrNull case final f?
            when log.values.containsKey(id))
          trackingValueText(
            l,
            log.values[id],
            builtin: log.type.builtin && f.kind == FieldKind.choice,
            unit: f.unit,
          )
        else
          '—',
    ];
    final heading = theme.labelMedium?.copyWith(color: palette.subtleText);
    final line = BoxDecoration(
      border: Border(bottom: BorderSide(color: palette.border)),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
        final needed = widths.fold(0.0, (a, b) => a + b) * scale + _actions;
        final total = max(needed, constraints.maxWidth);
        final factor = (total - _actions) / widths.fold(0.0, (a, b) => a + b);
        Widget cell(double width, Widget child, {bool header = false}) =>
            SizedBox(
              width: width,
              child: Semantics(
                role: header ? SemanticsRole.columnHeader : SemanticsRole.cell,
                container: true,
                child: child,
              ),
            );
        Widget row(List<Widget> children) => Semantics(
          role: SemanticsRole.row,
          container: true,
          explicitChildNodes: true,
          child: DecoratedBox(
            decoration: line,
            child: Row(children: children),
          ),
        );
        Widget text(String value, TextStyle? style) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text(value, style: style),
        );
        final table = SizedBox(
          width: total,
          child: Semantics(
            role: SemanticsRole.table,
            container: true,
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row([
                  for (final (i, name) in names.indexed)
                    cell(widths[i] * factor, text(name, heading), header: true),
                  cell(
                    _actions,
                    Semantics(
                      label: l.tr('Actions', 'Ações'),
                      child: const SizedBox(height: 36),
                    ),
                    header: true,
                  ),
                ]),
                for (final log in widget.logs)
                  row([
                    for (final (i, value) in cells(log).indexed)
                      cell(
                        widths[i] * factor,
                        text(
                          value,
                          theme.bodyMedium?.copyWith(
                            color: i == 0 ? palette.ink : palette.mutedInk,
                            fontWeight: i == 0 ? FontWeight.w600 : null,
                          ),
                        ),
                      ),
                    cell(
                      _actions,
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: l.tr('Edit activity', 'Editar atividade'),
                            onPressed: () => widget.onEdit(log),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: l.tr(
                              'Delete activity',
                              'Excluir atividade',
                            ),
                            onPressed: () => widget.onDelete(log),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ),
                  ]),
              ],
            ),
          ),
        );
        return Scrollbar(
          controller: _scroll,
          thumbVisibility: needed > constraints.maxWidth,
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: table,
          ),
        );
      },
    );
  }
}
