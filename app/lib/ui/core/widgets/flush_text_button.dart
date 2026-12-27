import 'package:material_ui/material_ui.dart';

/// Puts the label of a text button, rather than its padding, under the text
/// around it.
class FlushTextButton extends StatelessWidget {
  const FlushTextButton({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Transform.translate(offset: const Offset(-12, 0), child: child),
  );
}
