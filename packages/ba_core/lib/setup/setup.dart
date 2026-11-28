import 'dart:convert';

enum SetupAct { local, secure }

enum SecureSetupChoice { now, later }

class SetupProgress {
  final String stepId;
  final bool localComplete;
  final bool migrated;
  final bool complete;
  final SecureSetupChoice? secureChoice;

  const SetupProgress({
    this.stepId = 'welcome',
    this.localComplete = false,
    this.migrated = false,
    this.complete = false,
    this.secureChoice,
  });

  SetupProgress copyWith({
    String? stepId,
    bool? localComplete,
    bool? migrated,
    bool? complete,
    SecureSetupChoice? secureChoice,
    bool clearSecureChoice = false,
  }) {
    return SetupProgress(
      stepId: stepId ?? this.stepId,
      localComplete: localComplete ?? this.localComplete,
      migrated: migrated ?? this.migrated,
      complete: complete ?? this.complete,
      secureChoice: clearSecureChoice
          ? null
          : secureChoice ?? this.secureChoice,
    );
  }

  Map<String, Object?> toJson() => {
    'step_id': stepId,
    'local_complete': localComplete,
    'migrated': migrated,
    'complete': complete,
    'secure_choice': secureChoice?.name,
  };

  factory SetupProgress.fromJson(Map<String, dynamic> json) {
    final stepId = json['step_id'];
    final localComplete = json['local_complete'];
    final migrated = json['migrated'];
    final complete = json['complete'];
    final secureChoiceName = json['secure_choice'];
    if (stepId is! String ||
        localComplete is! bool ||
        migrated is! bool ||
        complete is! bool ||
        (secureChoiceName != null && secureChoiceName is! String)) {
      throw const SetupModelException('Invalid setup progress data');
    }
    final choice = secureChoiceName == null
        ? null
        : SecureSetupChoice.values
              .where((value) => value.name == secureChoiceName)
              .firstOrNull;
    if (secureChoiceName != null && choice == null) {
      throw const SetupModelException('Invalid secure setup choice');
    }
    return SetupProgress(
      stepId: stepId,
      localComplete: localComplete,
      migrated: migrated,
      complete: complete,
      secureChoice: choice,
    );
  }
}

class SetupPipelineStep {
  final String id;
  final SetupAct act;
  final bool required;
  final int stepNumber;
  final int stepCount;

  const SetupPipelineStep({
    required this.id,
    required this.act,
    required this.required,
    required this.stepNumber,
    required this.stepCount,
  });
}

class SetupModelException implements Exception {
  final String message;

  const SetupModelException(this.message);

  @override
  String toString() => 'SetupModelException: $message';
}

class SetupPipeline {
  const SetupPipeline();

  List<SetupPipelineStep> stepsFor(SetupProgress progress) {
    final ids = <(String, SetupAct, bool)>[];
    if (!progress.localComplete) {
      ids.addAll(const [
        ('welcome', SetupAct.local, true),
        ('spend', SetupAct.local, true),
        ('budget', SetupAct.local, true),
        ('statement', SetupAct.local, false),
      ]);
    } else if (progress.migrated) {
      ids.add(('welcome', SetupAct.local, true));
    } else {
      ids.add(('statement', SetupAct.local, false));
    }
    ids.add(('gate', SetupAct.secure, false));
    if (progress.secureChoice == SecureSetupChoice.now) {
      ids.addAll(const [
        ('email_code', SetupAct.secure, false),
        ('vault_password', SetupAct.secure, false),
        ('recovery_phrase', SetupAct.secure, false),
        ('lock_up', SetupAct.secure, false),
      ]);
    }
    ids.add(('done', SetupAct.local, true));

    final counts = <SetupAct, int>{};
    for (final (id, act, _) in ids) {
      if (id != 'gate' && id != 'done') {
        counts.update(act, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final positions = <SetupAct, int>{};
    return List.unmodifiable(
      ids.map((entry) {
        final (id, act, required) = entry;
        if (id == 'gate' || id == 'done') {
          return SetupPipelineStep(
            id: id,
            act: act,
            required: required,
            stepNumber: 0,
            stepCount: 0,
          );
        }
        final position = positions.update(
          act,
          (value) => value + 1,
          ifAbsent: () => 1,
        );
        return SetupPipelineStep(
          id: id,
          act: act,
          required: required,
          stepNumber: position,
          stepCount: counts[act]!,
        );
      }),
    );
  }

  SetupProgress resume(SetupProgress progress) {
    if (!stepsFor(progress).any((step) => step.id == progress.stepId)) {
      throw SetupModelException(
        'Cannot resume setup at step "${progress.stepId}"',
      );
    }
    return progress;
  }

  SetupProgress chooseSecureAct(
    SetupProgress progress,
    SecureSetupChoice choice,
  ) {
    _requireCurrentStep(progress, 'gate');
    return progress.copyWith(secureChoice: choice);
  }

  SetupProgress advance(SetupProgress progress) {
    resume(progress);
    if (progress.complete) return progress;
    if (progress.stepId == 'done') {
      return progress.copyWith(complete: true);
    }
    if (progress.stepId == 'gate' && progress.secureChoice == null) {
      throw const SetupModelException('Choose now or later at the secure gate');
    }
    final steps = stepsFor(progress);
    final currentIndex = steps.indexWhere((step) => step.id == progress.stepId);
    if (currentIndex < 0 || currentIndex + 1 >= steps.length) {
      throw const SetupModelException('No next setup step');
    }
    return progress.copyWith(stepId: steps[currentIndex + 1].id);
  }

  SetupProgress skipOptional(SetupProgress progress) {
    resume(progress);
    final step = stepsFor(
      progress,
    ).firstWhere((item) => item.id == progress.stepId);
    if (step.required) {
      throw SetupModelException('Step "${step.id}" cannot be skipped');
    }
    if (step.id == 'statement') {
      return progress.copyWith(stepId: 'gate');
    }
    if (step.id == 'gate' || step.act == SetupAct.secure) {
      return progress.copyWith(
        stepId: 'done',
        secureChoice: SecureSetupChoice.later,
      );
    }
    throw SetupModelException('Step "${step.id}" cannot be skipped');
  }

  void _requireCurrentStep(SetupProgress progress, String stepId) {
    if (progress.stepId != stepId) {
      throw SetupModelException('Expected setup step "$stepId"');
    }
  }
}

class SetupCategoryDraft {
  final String? starterId;
  final String name;
  final String? groupId;
  final bool isSaving;
  final String color;

  const SetupCategoryDraft({
    this.starterId,
    required this.name,
    this.groupId,
    required this.isSaving,
    required this.color,
  });

  Map<String, Object?> toJson() => {
    'starter_id': starterId,
    'name': name,
    'group_id': groupId,
    'is_saving': isSaving,
    'color': color,
  };

  factory SetupCategoryDraft.fromJson(Map<String, dynamic> json) {
    final starterId = json['starter_id'];
    final name = json['name'];
    final groupId = json['group_id'];
    final isSaving = json['is_saving'];
    final color = json['color'];
    if ((starterId != null && starterId is! String) ||
        name is! String ||
        (groupId != null && groupId is! String) ||
        isSaving is! bool ||
        color is! String) {
      throw const SetupModelException('Invalid setup category draft');
    }
    return SetupCategoryDraft(
      starterId: starterId,
      name: name,
      groupId: groupId,
      isSaving: isSaving,
      color: color,
    );
  }
}

class SetupDraft {
  final String? budgetShapeId;
  final int? monthlyTotalMinor;
  final String currencyCode;
  final String? email;
  final List<SetupCategoryDraft> categories;
  final Map<String, int> categoryAmountsMinor;

  const SetupDraft({
    this.budgetShapeId,
    this.monthlyTotalMinor,
    this.currencyCode = 'KES',
    this.email,
    this.categories = const [],
    this.categoryAmountsMinor = const {},
  });

  Map<String, Object?> toJson() => {
    'budget_shape_id': budgetShapeId,
    'monthly_total_minor': monthlyTotalMinor,
    'currency_code': currencyCode,
    'email': email,
    'categories': categories.map((item) => item.toJson()).toList(),
    'category_amounts_minor': categoryAmountsMinor,
  };

  factory SetupDraft.fromJson(Map<String, dynamic> json) {
    final shapeId = json['budget_shape_id'];
    final monthlyTotal = json['monthly_total_minor'];
    final currency = json['currency_code'];
    final email = json['email'];
    final categories = json['categories'];
    final amounts = json['category_amounts_minor'];
    if ((shapeId != null && shapeId is! String) ||
        (monthlyTotal != null && monthlyTotal is! int) ||
        currency is! String ||
        (email != null && email is! String) ||
        categories is! List ||
        amounts is! Map) {
      throw const SetupModelException('Invalid setup draft');
    }
    final parsedAmounts = <String, int>{};
    for (final entry in amounts.entries) {
      if (entry.key is! String || entry.value is! int) {
        throw const SetupModelException('Invalid setup budget amounts');
      }
      parsedAmounts[entry.key as String] = entry.value as int;
    }
    return SetupDraft(
      budgetShapeId: shapeId,
      monthlyTotalMinor: monthlyTotal,
      currencyCode: currency,
      email: email,
      categories: categories
          .map(
            (item) => SetupCategoryDraft.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      categoryAmountsMinor: Map.unmodifiable(parsedAmounts),
    );
  }
}

class StarterGroup {
  final String id;
  final String name;
  final String color;

  const StarterGroup({
    required this.id,
    required this.name,
    required this.color,
  });
}

class StarterCategory {
  final String id;
  final String name;
  final String? groupId;
  final bool isSaving;
  final String color;

  const StarterCategory({
    required this.id,
    required this.name,
    required this.groupId,
    required this.isSaving,
    required this.color,
  });
}

class StarterBudgetShape {
  final String id;
  final String name;
  final Map<String, int> groupSharesPercent;

  const StarterBudgetShape({
    required this.id,
    required this.name,
    required this.groupSharesPercent,
  });
}

class StarterPack {
  final List<String> swatches;
  final List<StarterGroup> groups;
  final List<StarterCategory> categories;
  final List<StarterBudgetShape> budgetShapes;

  const StarterPack({
    required this.swatches,
    required this.groups,
    required this.categories,
    required this.budgetShapes,
  });

  factory StarterPack.decode(String source) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const SetupModelException('Starter pack must be valid JSON');
    }
    if (decoded is! Map) {
      throw const SetupModelException('Starter pack must be a JSON object');
    }
    return StarterPack.fromJson(Map<String, dynamic>.from(decoded));
  }

  factory StarterPack.fromJson(Map<String, dynamic> json) {
    try {
      if (json['version'] != 1) {
        throw const SetupModelException('Unsupported starter pack version');
      }
      final swatches = (json['swatches'] as List).cast<String>();
      final groups = (json['groups'] as List).map((value) {
        final row = Map<String, dynamic>.from(value as Map);
        return StarterGroup(
          id: row['id'] as String,
          name: row['name'] as String,
          color: row['color'] as String,
        );
      }).toList();
      final categories = (json['categories'] as List).map((value) {
        final row = Map<String, dynamic>.from(value as Map);
        return StarterCategory(
          id: row['id'] as String,
          name: row['name'] as String,
          groupId: row['group_id'] as String?,
          isSaving: row['is_saving'] as bool,
          color: row['color'] as String,
        );
      }).toList();
      final shapes = (json['budget_shapes'] as List).map((value) {
        final row = Map<String, dynamic>.from(value as Map);
        final rawShares = Map<String, dynamic>.from(row['group_shares'] as Map);
        return StarterBudgetShape(
          id: row['id'] as String,
          name: row['name'] as String,
          groupSharesPercent: {
            for (final entry in rawShares.entries)
              entry.key: entry.value as int,
          },
        );
      }).toList();
      final pack = StarterPack(
        swatches: List.unmodifiable(swatches),
        groups: List.unmodifiable(groups),
        categories: List.unmodifiable(categories),
        budgetShapes: List.unmodifiable(shapes),
      );
      final errors = pack.validate();
      if (errors.isNotEmpty) {
        throw SetupModelException(errors.join('; '));
      }
      return pack;
    } on SetupModelException {
      rethrow;
    } on TypeError catch (error) {
      throw SetupModelException('Invalid starter pack field: $error');
    } on NoSuchMethodError catch (error) {
      throw SetupModelException('Invalid starter pack structure: $error');
    }
  }

  List<String> validate() {
    final errors = <String>[];
    final groupIds = groups.map((group) => group.id).toSet();
    final categoryIds = categories.map((category) => category.id).toSet();
    if (groupIds.length != groups.length ||
        categoryIds.length != categories.length) {
      errors.add('Group and category ids must be unique');
    }
    final names = <String>{};
    if (groups.any((group) => group.id.trim().isEmpty) ||
        categories.any((category) => category.id.trim().isEmpty)) {
      errors.add('Group and category ids must not be empty');
    }
    for (final name in [
      ...groups.map((group) => group.name),
      ...categories.map((category) => category.name),
    ]) {
      if (name.trim().isEmpty || !names.add(name.trim().toLowerCase())) {
        errors.add('Starter names must be non-empty and unique');
      }
    }
    final validSwatches = swatches.toSet();
    if (validSwatches.length != swatches.length ||
        swatches.any((color) => !_isColor(color))) {
      errors.add('Swatches must be unique six-digit hex colours');
    }
    for (final group in groups) {
      if (!_isColor(group.color) || !validSwatches.contains(group.color)) {
        errors.add('Group "${group.name}" uses an invalid swatch');
      }
    }
    for (final category in categories) {
      if (category.groupId != null && !groupIds.contains(category.groupId)) {
        errors.add('Category "${category.name}" references an unknown group');
      }
      if (!_isColor(category.color) ||
          !validSwatches.contains(category.color)) {
        errors.add('Category "${category.name}" uses an invalid swatch');
      }
    }
    if (budgetShapes.map((shape) => shape.id).toSet().length !=
        budgetShapes.length) {
      errors.add('Budget shape ids must be unique');
    }
    if (budgetShapes.any(
      (shape) => shape.id.trim().isEmpty || shape.name.trim().isEmpty,
    )) {
      errors.add('Budget shapes need non-empty ids and names');
    }
    for (final shape in budgetShapes) {
      final shares = shape.groupSharesPercent;
      if (shares.values.any((share) => share < 0 || share > 100)) {
        errors.add('Budget shape "${shape.name}" has an invalid share');
      }
      if (shares.values.fold<int>(0, (total, share) => total + share) !=
          (shares.isEmpty ? 0 : 100)) {
        errors.add('Budget shape "${shape.name}" shares must sum to 100');
      }
      for (final groupId in shares.keys) {
        if (!groupIds.contains(groupId) ||
            !categories.any((category) => category.groupId == groupId)) {
          errors.add('Budget shape "${shape.name}" has an unused group share');
        }
      }
    }
    return errors;
  }

  Map<String, int> allocateBudget({
    required String shapeId,
    required int totalMinor,
  }) {
    if (totalMinor < 0) {
      throw ArgumentError.value(
        totalMinor,
        'totalMinor',
        'Must be non-negative',
      );
    }
    final shape = budgetShapes.where((item) => item.id == shapeId).firstOrNull;
    if (shape == null) {
      throw ArgumentError.value(shapeId, 'shapeId', 'Unknown budget shape');
    }
    final amounts = {for (final category in categories) category.id: 0};
    if (shape.groupSharesPercent.isEmpty || totalMinor == 0) {
      return Map.unmodifiable(amounts);
    }

    final groupAmounts = _allocateByShares(
      totalMinor,
      shape.groupSharesPercent,
    );
    for (final entry in groupAmounts.entries) {
      final groupCategories =
          categories.where((category) => category.groupId == entry.key).toList()
            ..sort((a, b) => a.id.compareTo(b.id));
      final base = entry.value ~/ groupCategories.length;
      var remainder = entry.value % groupCategories.length;
      for (final category in groupCategories) {
        amounts[category.id] = base + (remainder > 0 ? 1 : 0);
        if (remainder > 0) remainder--;
      }
    }
    return Map.unmodifiable(amounts);
  }

  StarterBudgetShape shape(String id) {
    return budgetShapes.where((shape) => shape.id == id).firstOrNull ??
        (throw ArgumentError.value(id, 'id', 'Unknown budget shape'));
  }

  static bool _isColor(String value) =>
      RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value);

  static Map<String, int> _allocateByShares(
    int total,
    Map<String, int> shares,
  ) {
    final result = <String, int>{};
    final remainders = <String, int>{};
    var allocated = 0;
    for (final entry in shares.entries) {
      result[entry.key] = total * entry.value ~/ 100;
      remainders[entry.key] = total * entry.value % 100;
      allocated += result[entry.key]!;
    }
    final orderedRemainders = remainders.entries.toList()
      ..sort((a, b) {
        final remainder = b.value.compareTo(a.value);
        return remainder != 0 ? remainder : a.key.compareTo(b.key);
      });
    for (var index = 0; index < total - allocated; index++) {
      final groupId = orderedRemainders[index].key;
      result[groupId] = result[groupId]! + 1;
    }
    return result;
  }
}
