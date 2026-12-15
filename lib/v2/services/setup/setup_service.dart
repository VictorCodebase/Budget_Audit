import 'dart:convert';

import 'package:ba_core/ba_core.dart';
import 'package:ba_data/ba_data.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

class SetupService {
  SetupService(this.database, {Uuid? uuid}) : uuid = uuid ?? const Uuid();

  final AppDatabase database;
  final Uuid uuid;

  static const _progressKey = 'local.setup_progress';
  static const _draftKey = 'local.setup_draft';
  static const _deviceIdKey = 'local.device_id';
  static const _appliedKey = 'local.setup_applied';
  static const _currencyKey = 'currency';

  Future<void> applyLocal({
    required StarterPack starterPack,
    required SetupDraft draft,
    required DateTime effectiveFrom,
    String budgetName = 'First budget',
    String? deviceId,
  }) async {
    final packErrors = starterPack.validate();
    if (packErrors.isNotEmpty) {
      throw SetupServiceException(packErrors.join('; '));
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(draft.currencyCode)) {
      throw const SetupServiceException('Currency must be a three-letter code');
    }
    if ((draft.budgetShapeId == null) != (draft.monthlyTotalMinor == null)) {
      throw const SetupServiceException(
        'A budget shape and monthly total must be provided together',
      );
    }
    if (draft.monthlyTotalMinor != null && draft.monthlyTotalMinor! < 0) {
      throw const SetupServiceException(
        'Monthly budget total cannot be negative',
      );
    }
    if (budgetName.trim().isEmpty ||
        (deviceId != null && deviceId.trim().isEmpty)) {
      throw const SetupServiceException(
        'Budget name and device id must not be empty',
      );
    }

    final categories = _categoriesFor(starterPack, draft);
    final starterCategoryIds = starterPack.categories
        .map((category) => category.id)
        .toSet();
    final starterGroupIds = starterPack.groups.map((group) => group.id).toSet();
    final names = <String>{};
    final selectedStarterIds = <String>{};
    for (final category in categories) {
      if (category.name.trim().isEmpty ||
          !names.add(category.name.trim().toLowerCase())) {
        throw const SetupServiceException(
          'Selected category names must be non-empty and unique',
        );
      }
      if (category.starterId != null &&
          (!starterCategoryIds.contains(category.starterId) ||
              !selectedStarterIds.add(category.starterId!))) {
        throw SetupServiceException(
          'Unknown or repeated starter category "${category.starterId}"',
        );
      }
      if (category.groupId != null &&
          !starterGroupIds.contains(category.groupId)) {
        throw SetupServiceException(
          'Unknown starter group "${category.groupId}"',
        );
      }
      if (!starterPack.swatches.contains(category.color)) {
        throw SetupServiceException(
          'Category "${category.name}" uses an unknown colour',
        );
      }
    }
    final shapeAmounts =
        draft.budgetShapeId != null && draft.monthlyTotalMinor != null
        ? starterPack.allocateBudget(
            shapeId: draft.budgetShapeId!,
            totalMinor: draft.monthlyTotalMinor!,
          )
        : const <String, int>{};
    final amounts = <String, int>{};
    for (final category in categories) {
      final key = category.starterId ?? category.name;
      final amount =
          draft.categoryAmountsMinor[key] ??
          (category.starterId == null
              ? null
              : shapeAmounts[category.starterId!]) ??
          0;
      if (amount < 0) {
        throw SetupServiceException(
          'Budget amount for "${category.name}" cannot be negative',
        );
      }
      amounts[key] = amount;
    }
    if (draft.categoryAmountsMinor.keys.any(
      (key) => !amounts.containsKey(key),
    )) {
      throw const SetupServiceException(
        'Budget includes a category that is not selected',
      );
    }
    if (amounts.values.every((amount) => amount == 0)) {
      throw const SetupServiceException(
        'At least one budget amount must be greater than zero',
      );
    }
    if (draft.monthlyTotalMinor != null &&
        amounts.values.fold<int>(0, (total, amount) => total + amount) !=
            draft.monthlyTotalMinor) {
      throw const SetupServiceException(
        'Category amounts must add up to the monthly total',
      );
    }

    final selectedGroupIds = categories
        .map((category) => category.groupId)
        .whereType<String>()
        .toSet();
    final groupsById = {
      for (final group in starterPack.groups) group.id: group,
    };
    for (final groupId in selectedGroupIds) {
      if (!groupsById.containsKey(groupId)) {
        throw SetupServiceException('Unknown starter group "$groupId"');
      }
    }

    final timestamp = effectiveFrom.millisecondsSinceEpoch;
    await database.transaction(() async {
      final existing = await _readMeta(_appliedKey);
      if (existing != null) return;

      final databaseGroupIds = <String, String>{};
      for (final groupId in selectedGroupIds) {
        final group = groupsById[groupId]!;
        final id = uuid.v4();
        databaseGroupIds[groupId] = id;
        await database
            .into(database.groups)
            .insert(
              GroupsCompanion.insert(
                id: id,
                name: group.name,
                sort: starterPack.groups.indexOf(group),
                color: group.color,
                updatedAt: timestamp,
              ),
            );
      }

      final databaseCategoryIds = <String, String>{};
      for (final category in categories) {
        final id = uuid.v4();
        final key = category.starterId ?? category.name;
        databaseCategoryIds[key] = id;
        await database
            .into(database.categories)
            .insert(
              CategoriesCompanion.insert(
                id: id,
                groupId: category.groupId == null
                    ? const Value.absent()
                    : Value(databaseGroupIds[category.groupId]),
                name: category.name.trim(),
                isSaving: category.isSaving,
                color: category.color,
                updatedAt: timestamp,
              ),
            );
      }

      final budgetId = uuid.v4();
      await database
          .into(database.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: budgetId,
              name: budgetName,
              period: 'monthly',
              effectiveFrom: timestamp,
              updatedAt: timestamp,
            ),
          );
      for (final category in categories) {
        final key = category.starterId ?? category.name;
        await database
            .into(database.budgetLines)
            .insert(
              BudgetLinesCompanion.insert(
                budgetId: budgetId,
                categoryId: databaseCategoryIds[key]!,
                amountMinor: amounts[key]!,
              ),
            );
      }

      await _writeMeta(_currencyKey, draft.currencyCode);
      await _writeMeta(_deviceIdKey, deviceId ?? uuid.v4());
      await _writeMeta(
        _progressKey,
        jsonEncode(
          const SetupProgress(
            stepId: 'statement',
            localComplete: true,
          ).toJson(),
        ),
      );
      await _writeMeta(_appliedKey, 'true');
      await _deleteMeta(_draftKey);
    });
  }

  Future<void> saveProgress(SetupProgress progress) async {
    const SetupPipeline().resume(progress);
    await _writeMeta(_progressKey, jsonEncode(progress.toJson()));
  }

  Future<SetupProgress?> loadProgress() async {
    final raw = await _readMeta(_progressKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const SetupServiceException('Saved setup progress is invalid');
    }
    final progress = SetupProgress.fromJson(Map<String, dynamic>.from(decoded));
    const SetupPipeline().resume(progress);
    return progress;
  }

  Future<void> saveDraft(SetupDraft draft) {
    return _writeMeta(_draftKey, jsonEncode(draft.toJson()));
  }

  Future<SetupDraft?> loadDraft() async {
    final raw = await _readMeta(_draftKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const SetupServiceException('Saved setup draft is invalid');
    }
    return SetupDraft.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<void> markLocalDone(bool migrated) async {
    final progress = SetupProgress(
      stepId: migrated ? 'welcome' : 'statement',
      localComplete: true,
      migrated: migrated,
    );
    await database.transaction(() async {
      await _writeMeta(_progressKey, jsonEncode(progress.toJson()));
      await _writeMeta(_appliedKey, 'true');
    });
  }

  List<SetupCategoryDraft> _categoriesFor(
    StarterPack starterPack,
    SetupDraft draft,
  ) {
    if (draft.categories.isNotEmpty) {
      return List.unmodifiable(draft.categories);
    }
    return List.unmodifiable(
      starterPack.categories.map(
        (category) => SetupCategoryDraft(
          starterId: category.id,
          name: category.name,
          groupId: category.groupId,
          isSaving: category.isSaving,
          color: category.color,
        ),
      ),
    );
  }

  Future<String?> _readMeta(String key) async {
    final row = await (database.select(
      database.meta,
    )..where((item) => item.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _writeMeta(String key, String value) async {
    await database
        .into(database.meta)
        .insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));
  }

  Future<void> _deleteMeta(String key) async {
    await (database.delete(
      database.meta,
    )..where((item) => item.key.equals(key))).go();
  }
}

class SetupServiceException implements Exception {
  final String message;

  const SetupServiceException(this.message);

  @override
  String toString() => 'SetupServiceException: $message';
}
