import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/tracking/view_models/field_editor_model.dart';

void main() {
  test('formats whole targets and preserves fractional precision', () {
    for (final (value, expected) in [(10.0, '10'), (1.234567, '1.234567')]) {
      final model = FieldEditorModel(
        newId: () => 'new',
        original: TrackingField(
          id: 'field',
          label: 'Target',
          kind: FieldKind.number,
          scope: FieldScope.log,
          target: value,
        ),
      );
      expect(model.target, expected);
      model.dispose();
    }
  });
}
