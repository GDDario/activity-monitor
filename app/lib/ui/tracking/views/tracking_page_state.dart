import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';

/// A page over its own [TrackingViewModel], which it loads and disposes.
mixin TrackingPageState<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  TrackingViewModel? model;

  /// Whether the model could not be made, and whether it has loaded once.
  bool failed = false, loaded = false;
  bool _opening = false, _loading = false, _again = false;

  Future<void> read(TrackingViewModel model);

  /// Brings the selection up to date with what was just read.
  void sync();

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void dispose() {
    model?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    if (failed) setState(() => failed = false);
    try {
      final created = await ref.read(trackingFactoryProvider)();
      if (!mounted) return created.dispose();
      setState(() => model = created);
      await reload();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      _opening = false;
    }
  }

  /// Reads again; a request made while reading is answered by one more read.
  Future<void> reload() async {
    final model = this.model;
    if (model == null) return _open();
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    do {
      _again = false;
      await read(model);
      if (!mounted) return;
    } while (_again);
    _loading = false;
    setState(() {
      // A model kept busy by a command answers without having read.
      if (model.failure != null || model.busy) return;
      loaded = true;
      sync();
    });
  }

  /// What to show until there is something to list, or `null` once there is.
  Widget? pending(BuildContext context, String unavailable) {
    if (loaded) return null;
    if (!failed && model?.failure == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(unavailable), retry(context)],
      ),
    );
  }

  Widget retry(BuildContext context) => TextButton.icon(
    onPressed: reload,
    icon: const Icon(Icons.refresh),
    label: Text(TrackingStrings.of(context).text('retry')),
  );
}
