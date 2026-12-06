import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budget_audit/v2/services/setup/setup_service.dart';

import '../../../../packages/ba_data/test/sqlite_test_setup.dart';

void main() {
  setUpAll(configureSqliteTestLibrary);
  late AppDatabase database;
  late StarterPack starterPack;
  late SetupService service;

  setUp(() async {
    database = AppDatabase();
    starterPack = StarterPack.decode(
      await File('assets/seed/starter_pack.json').readAsString(),
    );
    service = SetupService(database);
  });

  tearDown(() => database.close());

  test(
    'applies starter data atomically, saves local metadata and is idempotent',
    () async {
      const draft = SetupDraft(
        budgetShapeId: '50_30_20',
        monthlyTotalMinor: 1000000,
        currencyCode: 'KES',
      );
      await service.saveDraft(draft);
      expect(await service.loadDraft(), isNotNull);

      await service.applyLocal(
        starterPack: starterPack,
        draft: draft,
        effectiveFrom: DateTime.utc(2026, 1, 1),
        deviceId: 'device-1',
      );

      final firstGroups = await database.select(database.groups).get();
      final firstCategories = await database.select(database.categories).get();
      final firstBudgets = await database.select(database.budgets).get();
      final firstLines = await database.select(database.budgetLines).get();
      expect(firstGroups, hasLength(starterPack.groups.length));
      expect(firstCategories, hasLength(starterPack.categories.length));
      expect(firstBudgets, hasLength(1));
      expect(firstLines, hasLength(starterPack.categories.length));
      expect(
        firstLines.fold<int>(0, (total, line) => total + line.amountMinor),
        1000000,
      );
      expect(await service.loadDraft(), isNull);
      expect((await service.loadProgress())?.stepId, 'statement');
      expect((await service.loadProgress())?.localComplete, isTrue);
      expect(await _metaValue(database, 'currency'), 'KES');
      expect(await _metaValue(database, 'local.device_id'), 'device-1');
      expect(await _metaValue(database, 'local.setup_applied'), 'true');

      await service.applyLocal(
        starterPack: starterPack,
        draft: draft,
        effectiveFrom: DateTime.utc(2026, 1, 1),
        deviceId: 'device-1',
      );

      expect(
        await database.select(database.groups).get(),
        hasLength(starterPack.groups.length),
      );
      expect(
        await database.select(database.categories).get(),
        hasLength(starterPack.categories.length),
      );
      expect(await database.select(database.budgets).get(), hasLength(1));
      expect(
        await database.select(database.budgetLines).get(),
        hasLength(starterPack.categories.length),
      );
    },
  );

  test('rolls back all rows and metadata when a later insert fails', () async {
    await database.customStatement(
      "CREATE TRIGGER reject_setup_budget BEFORE INSERT ON budgets "
      "BEGIN SELECT RAISE(ABORT, 'planned setup failure'); END",
    );

    await expectLater(
      service.applyLocal(
        starterPack: starterPack,
        draft: const SetupDraft(
          budgetShapeId: '50_30_20',
          monthlyTotalMinor: 1000000,
        ),
        effectiveFrom: DateTime.utc(2026, 1, 1),
      ),
      throwsA(anything),
    );

    expect(await database.select(database.groups).get(), isEmpty);
    expect(await database.select(database.categories).get(), isEmpty);
    expect(await database.select(database.budgets).get(), isEmpty);
    expect(await database.select(database.budgetLines).get(), isEmpty);
    expect(await database.select(database.meta).get(), isEmpty);
  });

  test('persists and restores progress and non-secret setup drafts', () async {
    const progress = SetupProgress(
      stepId: 'budget',
      secureChoice: SecureSetupChoice.now,
    );
    const draft = SetupDraft(
      budgetShapeId: 'blank',
      monthlyTotalMinor: 500000,
      email: 'person@example.test',
    );
    await service.saveProgress(progress);
    await service.saveDraft(draft);

    expect((await service.loadProgress())?.stepId, 'budget');
    expect((await service.loadProgress())?.secureChoice, SecureSetupChoice.now);
    expect((await service.loadDraft())?.email, draft.email);
    final keys = (await database.select(database.meta).get())
        .map((row) => row.key)
        .toSet();
    expect(keys, containsAll(['local.setup_progress', 'local.setup_draft']));
    expect(keys, isNot(contains('setup_progress')));
  });

  test(
    'marks migrated setup complete and resumes at its welcome summary',
    () async {
      await service.markLocalDone(true);

      final progress = await service.loadProgress();
      expect(progress?.stepId, 'welcome');
      expect(progress?.localComplete, isTrue);
      expect(progress?.migrated, isTrue);
      expect(const SetupPipeline().stepsFor(progress!).map((step) => step.id), [
        'welcome',
        'gate',
        'done',
      ]);
    },
  );

  test(
    'rejects a budget whose lines do not add up to its stated total',
    () async {
      await expectLater(
        service.applyLocal(
          starterPack: starterPack,
          draft: const SetupDraft(
            budgetShapeId: '50_30_20',
            monthlyTotalMinor: 1000000,
            categoryAmountsMinor: {'food': 1},
          ),
          effectiveFrom: DateTime.utc(2026, 1, 1),
        ),
        throwsA(isA<SetupServiceException>()),
      );

      expect(await database.select(database.categories).get(), isEmpty);
      expect(await database.select(database.budgets).get(), isEmpty);
    },
  );
}

Future<String?> _metaValue(AppDatabase database, String key) async {
  final row = await (database.select(
    database.meta,
  )..where((item) => item.key.equals(key))).getSingleOrNull();
  return row?.value;
}
