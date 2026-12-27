import 'package:material_ui/material_ui.dart';

const _wideWindowWidth = 840.0;

/// Whether the window gets the desktop layout; any other window is compact.
bool isWideWindow(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= _wideWindowWidth;

/// The widths, at normal text size, at which a screen's details pane and list
/// both stay readable.
class SplitWidths {
  const SplitWidths._(this.details, this.minList);

  final double details, minList;

  /// Today, People, Finished tasks and task details.
  static const standard = SplitWidths._(336, 520);
  static const calendar = SplitWidths._(300, 700);
  static const progress = SplitWidths._(400, 520);
  static const taskTypes = SplitWidths._(420, 520);
}
