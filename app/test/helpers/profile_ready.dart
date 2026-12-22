import 'package:flutter_riverpod/misc.dart';
import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/ui/profile/view_models/profile_view_model.dart';

import 'fake_profile_repository.dart';

List<Override> profileReadyOverrides([LocalProfile? profile]) => [
  profileSessionProvider.overrideWith((ref) {
    final saved = profile ?? exampleProfile();
    final model = ProfileSessionViewModel(
      initial: saved,
      load: () async => ProfileResult.success(saved),
    );
    ref.onDispose(model.dispose);
    return model;
  }),
  profileChangesProvider.overrideWith((ref) => const Stream.empty()),
];
