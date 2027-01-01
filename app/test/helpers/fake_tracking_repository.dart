import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/allocate_log_time.dart';
import 'package:app/domain/value_objects/local_date_range.dart';

class FakeTrackingRepository extends TrackingRepository {
  FakeTrackingRepository() : super(const TrackingDatabase('unused'));
  @override
  Future<List<TaskType>> loadTypes() async => builtinTaskTypes();
  @override
  Future<List<ActivityLog>> loadLogs(
    Set<String> taskIds, {
    LocalDateRange? range,
    StartOfDay startOfDay = deviceStartOfDay,
  }) async => const [];
}
