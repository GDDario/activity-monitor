import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

class IndicatorDragHandle extends StatelessWidget {
  const IndicatorDragHandle({
    super.key,
    required this.label,
    required this.feedback,
    required this.enabled,
    required this.onPointerDown,
    required this.onPointerCancel,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
  });

  final String label;
  final Widget feedback;
  final bool enabled;
  final PointerDownEventListener onPointerDown;
  final PointerCancelEventListener onPointerCancel;
  final VoidCallback onStart;
  final DragUpdateCallback onUpdate;
  final DraggableCanceledCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final handle = Tooltip(
      message: label,
      // Its own long press would win over the drag's on touch.
      triggerMode: TooltipTriggerMode.manual,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.grab : SystemMouseCursors.basic,
        child: const SizedBox(
          width: 40,
          height: 48,
          child: Icon(Icons.drag_indicator),
        ),
      ),
    );
    if (!enabled) return handle;
    return Listener(
      onPointerDown: onPointerDown,
      onPointerCancel: onPointerCancel,
      child: _MouseDrag(
        feedback: feedback,
        onDragStarted: onStart,
        onDragUpdate: onUpdate,
        onDraggableCanceled: onEnd,
        child: _TouchDrag(
          feedback: feedback,
          onDragStarted: onStart,
          onDragUpdate: onUpdate,
          onDraggableCanceled: onEnd,
          child: handle,
        ),
      ),
    );
  }
}

class _MouseDrag extends Draggable<String> {
  const _MouseDrag({
    required super.child,
    required super.feedback,
    required super.onDragStarted,
    required super.onDragUpdate,
    required super.onDraggableCanceled,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy);

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback start,
  ) => ImmediateMultiDragGestureRecognizer(
    supportedDevices: {PointerDeviceKind.mouse, PointerDeviceKind.trackpad},
  )..onStart = start;
}

class _TouchDrag extends LongPressDraggable<String> {
  const _TouchDrag({
    required super.child,
    required super.feedback,
    required super.onDragStarted,
    required super.onDragUpdate,
    required super.onDraggableCanceled,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy);

  @override
  DelayedMultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback start,
  ) => DelayedMultiDragGestureRecognizer(
    delay: delay,
    supportedDevices: {
      PointerDeviceKind.touch,
      PointerDeviceKind.stylus,
      PointerDeviceKind.invertedStylus,
    },
  )..onStart = start;
}
