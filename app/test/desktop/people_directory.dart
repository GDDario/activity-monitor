import 'dart:async';
import 'dart:math';

import 'package:app/domain/models/person.dart';

import '../helpers/fake_people_repository.dart';
import '../helpers/home_fixture.dart';

/// Three people, whose histories can be held back or made to fail.
class PeopleDirectory extends FakePeopleRepository {
  PeopleDirectory([PeopleSnapshot? snapshot]) : super(snapshot ?? _snapshot());

  /// Every history read, as `id page ascending`.
  final reads = <String>[];

  /// Holds back the history of one person.
  final held = <String, Completer<void>>{};
  bool historyFails = false;

  static PeopleSnapshot _snapshot() => PeopleSnapshot(
    people: [
      Person(
        id: 'a',
        name: 'Ana Souza',
        role: 'Sister',
        categories: const {PersonCategory.family, PersonCategory.household},
      ),
      Person(
        id: 'b',
        name: 'Leo',
        role: 'Housemate',
        categories: const {PersonCategory.household},
      ),
      Person(id: 'c', name: 'Marina', categories: const {PersonCategory.work}),
    ],
    stats: const {
      'a': PersonStats(
        active: 2,
        lastTitle: 'Cook dinner',
        lastDate: '2026-11-12',
      ),
    },
    solo: 5,
    shared: 2,
    activeShared: 2,
  );

  @override
  Future<PeopleResult<PersonActivityPage>> loadPersonActivities(
    String id, {
    int page = 0,
    bool ascending = false,
  }) async {
    reads.add('$id $page $ascending');
    await held[id]?.future;
    if (historyFails) {
      return const PeopleResult.error(PeopleFailure.storageUnavailable);
    }
    final count = min(20, 21 - page * 20);
    return PeopleResult.success(
      PersonActivityPage(
        entries: [
          for (var i = 0; i < count; i++)
            homeTask(
              '$id-${page * 20 + i}',
              title: '$id activity ${page * 20 + i}',
            ),
        ],
        total: 21,
        page: page,
      ),
    );
  }
}
