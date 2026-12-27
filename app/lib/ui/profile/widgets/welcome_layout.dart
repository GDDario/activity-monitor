import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/profile/widgets/welcome_plant.dart';

/// First-time setup on wide windows: a welcome panel beside the form. With
/// enlarged text that no longer fits side by side, the panel goes above it.
class WelcomeLayout extends StatelessWidget {
  const WelcomeLayout({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  /// The form's 480 px column and its own padding.
  static const _formWidth = 528.0;

  /// The narrowest window that holds both side by side, at normal text size.
  static const _sideBySideWidth = 840.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(14) / 14,
      );
      final form = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _formWidth),
            child: child,
          ),
        ),
      );
      if (constraints.maxWidth < _sideBySideWidth * scale) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WelcomePanel(
                title: title,
                width: constraints.maxWidth,
                viewport: constraints.maxHeight,
                fill: false,
              ),
              form,
            ],
          ),
        );
      }
      final panelWidth = constraints.maxWidth * .4;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: panelWidth,
            child: _WelcomePanel(
              title: title,
              width: panelWidth,
              viewport: constraints.maxHeight,
              fill: true,
            ),
          ),
          Expanded(child: form),
        ],
      );
    },
  );
}

class _WelcomePanel extends StatelessWidget {
  const _WelcomePanel({
    required this.title,
    required this.width,
    required this.viewport,
    required this.fill,
  });

  final String title;
  final double width, viewport;

  /// Whether the panel takes the window's height and scrolls on its own.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final text = Theme.of(context).textTheme;
    final roomy = width >= 440;
    final padding = roomy ? 56.0 : 32.0;
    final titleStyle = text.displayLarge!.copyWith(
      color: palette.onWelcomePanel,
    );
    final content = Padding(
      padding: EdgeInsets.all(padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: padding,
        children: [
          Text(
            'Activity Monitor',
            style: text.headlineMedium?.copyWith(color: palette.onWelcomePanel),
          ),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 420,
                maxHeight: viewport * .4,
              ),
              child: WelcomePlant(color: palette.welcomeDrawing),
            ),
          ),
          Semantics(
            header: true,
            child: ConstrainedBox(
              // Nine ems, so that the title breaks into balanced lines.
              constraints: BoxConstraints(maxWidth: roomy ? 504 : width),
              child: Text(
                title,
                style: roomy
                    ? titleStyle.copyWith(
                        fontSize: 56,
                        height: 60 / 56,
                        letterSpacing: -1,
                      )
                    : titleStyle,
              ),
            ),
          ),
        ],
      ),
    );
    return ColoredBox(
      color: palette.welcomePanel,
      child: fill
          ? SingleChildScrollView(
              primary: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport),
                child: content,
              ),
            )
          : content,
    );
  }
}
