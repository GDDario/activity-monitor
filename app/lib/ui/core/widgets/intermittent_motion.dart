import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A stretch of the cycle during which something moves.
typedef MotionBurst = ({Duration from, Duration to});

/// Decoration that moves, rests and starts over. The builder gets the position
/// in the cycle, to repaint from. A timer covers the rests, so no frames are
/// requested then. It stays at [startsAt] with reduced motion, while tickers
/// are off and while the application is not visible.
class IntermittentMotion extends StatefulWidget {
  const IntermittentMotion({
    super.key,
    required this.cycle,
    required this.startsAt,
    required this.bursts,
    required this.builder,
  });

  final Duration cycle;

  /// A still moment of the cycle; the time to the next burst is the first pause.
  final Duration startsAt;

  /// In order, within [cycle]. Both ends must be still poses.
  final List<MotionBurst> bursts;
  final Widget Function(BuildContext, ValueListenable<Duration> at) builder;

  @override
  State<IntermittentMotion> createState() => _IntermittentMotionState();
}

class _IntermittentMotionState extends State<IntermittentMotion>
    with SingleTickerProviderStateMixin {
  late final _at = ValueNotifier(widget.startsAt);
  late final AnimationController _controller;
  late final AppLifecycleListener _lifecycle;
  late MotionBurst _burst;
  Timer? _rest;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this)
      ..addListener(() {
        _at.value = _burst.from + (_burst.to - _burst.from) * _controller.value;
      });
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _update());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    final state = WidgetsBinding.instance.lifecycleState;
    final run =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (state == null ||
            state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive);
    if (run == _running) return;
    _running = run;
    if (run) {
      _schedule();
    } else {
      _rest?.cancel();
      _controller.stop();
      _at.value = widget.startsAt;
    }
  }

  void _schedule() {
    final now = _at.value;
    _burst = widget.bursts.firstWhere(
      (burst) => burst.from >= now,
      orElse: () => widget.bursts.first,
    );
    var pause = _burst.from - now;
    if (pause.isNegative) pause += widget.cycle;
    _rest = Timer(pause, () {
      _controller.duration = _burst.to - _burst.from;
      // Never completes when stopped, so nothing is scheduled after that.
      _controller.forward(from: 0).then((_) => _schedule());
    });
  }

  @override
  void dispose() {
    _rest?.cancel();
    _lifecycle.dispose();
    _controller.dispose();
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _at);
}
