import 'package:material_ui/material_ui.dart';

/// A context that lives as long as the application, for what a person asked
/// for from a widget that may be gone by the time it happens: narrowing the
/// window removes a pane, and leaving a page removes the page.
BuildContext lastingContext(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).context;
