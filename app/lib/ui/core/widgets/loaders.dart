import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/theme/activity_palette.dart';

class LoadingRegion extends StatefulWidget {
  const LoadingRegion({
    super.key,
    required this.loading,
    required this.label,
    required this.placeholder,
    required this.child,
    this.waiting = const SizedBox.shrink(),
  });
  final bool loading;
  final String label;
  final Widget placeholder, child, waiting;
  @override
  State<LoadingRegion> createState() => _LoadingRegionState();
}

class _LoadingRegionState extends State<LoadingRegion> {
  Timer? delay, minimum;
  bool visible = false;
  @override
  void initState() {
    super.initState();
    sync();
  }

  @override
  void didUpdateWidget(LoadingRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading != widget.loading) sync();
  }

  void sync() {
    if (!widget.loading) {
      delay?.cancel();
      if (minimum?.isActive != true) visible = false;
    } else if (!visible) {
      delay = Timer(const Duration(milliseconds: 300), () {
        setState(() => visible = true);
        minimum = Timer(const Duration(milliseconds: 500), () {
          if (!widget.loading) setState(() => visible = false);
        });
      });
    }
  }

  @override
  void dispose() {
    delay?.cancel();
    minimum?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!visible) return widget.loading ? widget.waiting : widget.child;
    return Semantics(
      container: true,
      liveRegion: true,
      label: widget.label,
      excludeSemantics: true,
      child: widget.placeholder,
    );
  }
}

/// Runs [work] that must finish before a surface opens. When it takes longer
/// than 300 ms, inline status labelled [label] covers the current screen, and
/// stays at least 500 ms; the result is returned once the status is gone.
Future<T> whileLoading<T>(
  BuildContext context,
  String label,
  Future<T> Function() work,
) async {
  // The context of the root navigator itself has no overlay above it.
  final overlay =
      Overlay.maybeOf(context, rootOverlay: true) ??
      Navigator.of(context, rootNavigator: true).overlay!;
  OverlayEntry? entry;
  final minimum = Completer<void>();
  final delay = Timer(const Duration(milliseconds: 300), () {
    entry = OverlayEntry(builder: (_) => _LoadingVeil(label));
    overlay.insert(entry!);
    Timer(const Duration(milliseconds: 500), minimum.complete);
  });
  try {
    return await work();
  } finally {
    delay.cancel();
    if (entry case final shown?) {
      await minimum.future;
      shown
        ..remove()
        ..dispose();
    }
  }
}

class _LoadingVeil extends StatelessWidget {
  const _LoadingVeil(this.label);
  final String label;
  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return Stack(
      children: [
        const ModalBarrier(dismissible: false),
        SafeArea(
          child: Center(
            child: Semantics(
              container: true,
              liveRegion: true,
              label: label,
              excludeSemantics: true,
              child: Material(
                color: palette.surface,
                elevation: 2,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: LoadingStatus(text: label),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Motion extends StatefulWidget {
  const _Motion(this.builder, {this.ms = 1800, this.still = 0.5});
  final Widget Function(double) builder;
  final int ms;
  final double still;
  @override
  State<_Motion> createState() => _MotionState();
}

class _MotionState extends State<_Motion> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.ms),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: controller,
      builder: (_, _) => widget.builder(
        controller.isAnimating ? controller.value : widget.still,
      ),
    ),
  );
}

const _ease = Cubic(.45, .05, .55, .95);
double _pulse(double t) => Curves.easeInOut.transform(1 - (2 * t - 1).abs());

class RhythmRing extends StatelessWidget {
  const RhythmRing({super.key, this.size = 24, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SizedBox.square(
      dimension: size,
      child: _Motion(
        (t) => CustomPaint(
          painter: _Arc(
            color?.withValues(alpha: .24) ?? palette.surfaceStrong,
            color ??
                (palette.dark ? palette.primary : palette.primaryContainer),
            reduced ? 0 : _ease.transform(t),
            reduced ? 0.3 : (14 + 32 * _pulse(t)) / 107,
          ),
        ),
        ms: 1600,
      ),
    );
  }
}

class _Arc extends CustomPainter {
  _Arc(this.track, this.ink, this.turn, this.fraction);
  final Color track, ink;
  final double turn, fraction;
  @override
  void paint(Canvas canvas, Size size) {
    final d = size.shortestSide;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: d * .425,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = d >= 40
          ? 4
          : d >= 24
          ? 3
          : 2
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawOval(rect, paint);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        (turn - .25) * 2 * math.pi,
        fraction * 2 * math.pi,
        false,
        paint..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(_Arc old) =>
      track != old.track ||
      ink != old.ink ||
      turn != old.turn ||
      fraction != old.fraction;
}

class QuietThread extends StatelessWidget {
  const QuietThread({super.key});
  @override
  Widget build(BuildContext context) {
    final p = ActivityPalette.of(context);
    return SizedBox(
      height: 4,
      width: double.infinity,
      child: ColoredBox(
        color: p.surfaceStrong,
        child: ClipRect(
          child: _Motion(
            (t) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: .3,
                child: FractionalTranslation(
                  translation: Offset(-1 + 4.4 * _ease.transform(t), 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.dark ? p.primary : p.primaryContainer,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LoadingStatus extends StatelessWidget {
  const LoadingStatus({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const RhythmRing(size: 16),
      const SizedBox(width: 10),
      Flexible(child: Text(text)),
    ],
  );
}

class BusyLabel extends StatelessWidget {
  const BusyLabel({
    super.key,
    required this.busy,
    required this.label,
    required this.busyLabel,
  });
  final bool busy;
  final String label, busyLabel;
  @override
  Widget build(BuildContext context) {
    final idle = Text(label);
    Widget saving(bool show) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        show
            ? RhythmRing(
                size: 16,
                color: DefaultTextStyle.of(context).style.color,
              )
            : const SizedBox.square(dimension: 16),
        const SizedBox(width: 10),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(busyLabel, maxLines: 1),
          ),
        ),
      ],
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Visibility(
          visible: false,
          maintainSize: true,
          maintainState: true,
          maintainAnimation: true,
          child: saving(false),
        ),
        LoadingRegion(
          loading: busy,
          label: busyLabel,
          placeholder: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(opacity: 0, child: idle),
              saving(true),
            ],
          ),
          waiting: idle,
          child: idle,
        ),
      ],
    );
  }
}

class EmptyRing extends StatelessWidget {
  const EmptyRing({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _Arc(
        ActivityPalette.of(context).surfaceStrong,
        Colors.transparent,
        0,
        0,
      ),
      child: Center(child: LoadingBone(.4, 12)),
    ),
  );
}

class LoadingBone extends StatelessWidget {
  const LoadingBone(this.width, this.height, {super.key});
  final double width, height;
  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: width,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: ActivityPalette.of(context).surfaceStrong,
        borderRadius: BorderRadius.circular(12),
      ),
    ),
  );
}

class LoadingPaper extends StatelessWidget {
  const LoadingPaper(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => _Motion(
    (t) => Opacity(opacity: 1 - .45 * _pulse(t), child: child),
    still: 0,
  );
}

class LoadingRows extends StatelessWidget {
  const LoadingRows({super.key});
  @override
  Widget build(BuildContext context) => LoadingPaper(
    Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        for (final width in [.68, .47, .58])
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: ActivityPalette.of(context).surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              spacing: 12,
              children: [
                const SizedBox(width: 24, child: LoadingBone(1, 24)),
                Expanded(child: LoadingBone(width, 12)),
              ],
            ),
          ),
      ],
    ),
  );
}

class LoadingCard extends StatelessWidget {
  const LoadingCard({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: ActivityPalette.of(context).surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: const LoadingPaper(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          LoadingBone(.65, 16),
          Row(
            spacing: 8,
            children: [
              Flexible(child: LoadingBone(1, 22)),
              Flexible(child: LoadingBone(.75, 22)),
              Spacer(),
            ],
          ),
          LoadingBone(.38, 20),
          LoadingBone(1, 6),
        ],
      ),
    ),
  );
}
