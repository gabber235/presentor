import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Rows to add, change, move and remove, with a control for each of [fields]
/// in every row.
class KnobRows extends StatelessWidget {
  /// Creates the control of [edit].
  const KnobRows(this.edit, this.fields, {super.key});

  /// The rows to change.
  final KnobEdit<List<KnobValues>> edit;

  /// The fields of a row, in the order they are shown.
  final List<Knob<Object>> fields;

  /// Whether the fields fit beside each other, under one line of names.
  bool get _beside =>
      fields.length <= 3 &&
      fields.every(
        (field) => switch (field.kind) {
          TextKind(:final lines) => lines == 1,
          NumberKind() || IntegerKind() || DurationKind() => true,
          ToggleKind() || ChoiceKind() => true,
          _ => false,
        },
      );

  int _flexOf(Knob<Object> field) => switch (field.kind) {
    TextKind() || ChoiceKind() => 5,
    _ => 3,
  };

  /// The edit of the row at [index]. A row that was just removed reads as an
  /// empty one until the control is built again.
  KnobEdit<KnobValues> _rowAt(int index) => edit.part(
    (rows) => rows.elementAtOrNull(index) ?? KnobValues(),
    (rows, row) => [...rows.take(index), row, ...rows.skip(index + 1)],
    label: "row ${index + 1}",
  );

  Widget _fieldOf(BuildContext context, Knob<Object> field, int index) =>
      field.kind.control(context, _rowAt(index).of(field));

  Widget _row(BuildContext context, int index) => Padding(
    key: ValueKey(index),
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReorderableDragStartListener(
          index: index,
          child: const MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: SizedBox(
              width: 18,
              height: 32,
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 15,
                color: ChromeColors.muted,
              ),
            ),
          ),
        ),
        Expanded(
          child: _beside
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    for (final field in fields)
                      Expanded(
                        flex: _flexOf(field),
                        child: _fieldOf(context, field, index),
                      ),
                  ],
                )
              : Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF20232B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      for (final field in fields) ...[
                        Text(
                          field.label,
                          style: 12.0.chrome(color: ChromeColors.muted),
                        ),
                        _fieldOf(context, field, index),
                      ],
                    ],
                  ),
                ),
        ),
        SizedBox(
          width: 26,
          height: 32,
          child: IconButton(
            tooltip: "Remove row ${index + 1}",
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.close_rounded, size: 15),
            color: ChromeColors.muted,
            onPressed: () => edit.set([...edit.value]..removeAt(index)),
          ),
        ),
      ],
    ),
  );

  void _move(int from, int to) {
    final rows = [...edit.value];
    final row = rows.removeAt(from);
    edit.set(rows..insert(to, row));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_beside && edit.value.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 18, right: 26, bottom: 4),
          child: Row(
            spacing: 6,
            children: [
              for (final field in fields)
                Expanded(
                  flex: _flexOf(field),
                  child: Text(
                    field.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 11.0.chrome(color: ChromeColors.muted),
                  ),
                ),
            ],
          ),
        ),
      ReorderableListView(
        shrinkWrap: true,
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        proxyDecorator: (child, _, _) =>
            Material(type: MaterialType.transparency, child: child),
        onReorderItem: _move,
        children: [
          for (var index = 0; index < edit.value.length; index++)
            _row(context, index),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: KnobButton(
          "Add a row",
          icon: Icons.add_rounded,
          onPressed: () => edit.set([...edit.value, KnobValues()]),
        ),
      ),
    ],
  );
}
