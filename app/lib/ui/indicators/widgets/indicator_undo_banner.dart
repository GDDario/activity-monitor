import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/indicators/indicator_strings.dart';
import 'package:app/ui/indicators/view_models/indicators_view_model.dart';
import 'package:app/ui/tasks/widgets/task_undo_banner.dart';

class IndicatorUndoBanner extends StatefulWidget {
  const IndicatorUndoBanner({
    super.key,
    required this.receipt,
    required this.onUndo,
    required this.onExpired,
    this.busy = false,
  });

  final IndicatorRemoval receipt;
  final Future<String?> Function(IndicatorRemoval) onUndo;
  final VoidCallback onExpired;
  final bool busy;

  @override
  State<IndicatorUndoBanner> createState() => _IndicatorUndoBannerState();
}

class _IndicatorUndoBannerState extends State<IndicatorUndoBanner> {
  final _undoFocus = FocusNode();
  Timer? _timer;
  Duration _remaining = const Duration(seconds: 5);
  Duration _messageRemaining = Duration.zero;
  bool _focused = false, _accessible = false, _pending = false, _canUndo = true;
  int _lastTick = 0;
  String? _failure;
  bool _restored = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), _tick);
  }

  void _tick(Timer timer) {
    final elapsed = Duration(milliseconds: (timer.tick - _lastTick) * 100);
    _lastTick = timer.tick;
    if (_pending || widget.busy || (_canUndo && (_focused || _accessible))) {
      return;
    }
    if (_canUndo) {
      final before = _remaining.inMilliseconds ~/ 1000;
      _remaining -= elapsed;
      if (_remaining <= Duration.zero) {
        widget.onExpired();
      } else if (before != _remaining.inMilliseconds ~/ 1000) {
        setState(() {});
      }
    } else {
      _messageRemaining -= elapsed;
      if (_messageRemaining <= Duration.zero) widget.onExpired();
    }
  }

  Future<void> _undo() async {
    if (_pending || !_canUndo) return;
    setState(() {
      _pending = true;
      _failure = null;
    });
    final failure = await widget.onUndo(widget.receipt);
    if (!mounted) return;
    setState(() {
      _pending = false;
      _failure = failure;
      if (failure == null || failure == 'conflict' || failure == 'notFound') {
        _canUndo = false;
        _restored = failure == null;
        _messageRemaining = Duration(seconds: failure == null ? 5 : 10);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _undoFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = IndicatorStrings.of(context);
    _accessible = MediaQuery.accessibleNavigationOf(context);
    final message = switch (_failure) {
      'conflict' || 'notFound' => strings.removalConflict,
      final String code => strings.actionFailure(code),
      null when _restored => strings.actionUndone,
      null => strings.indicatorRemoved,
    };
    return UndoFeedbackBanner(
      message: message,
      undoLabel: strings.undo,
      remainingSeconds: _canUndo
          ? (_remaining.inMilliseconds / 1000).ceil()
          : null,
      onUndo: _canUndo && !_pending && !widget.busy ? _undo : null,
      undoFocus: _undoFocus,
      onFocusChange: (focused) => _focused = focused,
    );
  }
}
