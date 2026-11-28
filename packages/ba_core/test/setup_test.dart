import 'dart:io';

import 'package:ba_core/ba_core.dart';
import 'package:test/test.dart';

void main() {
  late StarterPack starterPack;

  setUpAll(() async {
    final source = await File(
      '../../assets/seed/starter_pack.json',
    ).readAsString();
    starterPack = StarterPack.decode(source);
  });

  group('SetupPipeline', () {
    const pipeline = SetupPipeline();

    test('resumes from every persisted local and secure step', () {
      final local = SetupProgress();
      for (final step in pipeline.stepsFor(local)) {
        expect(
          pipeline.resume(local.copyWith(stepId: step.id)).stepId,
          step.id,
        );
      }

      final secure = SetupProgress(
        stepId: 'statement',
        localComplete: true,
        secureChoice: SecureSetupChoice.now,
      );
      for (final step in pipeline.stepsFor(secure)) {
        expect(
          pipeline.resume(secure.copyWith(stepId: step.id)).stepId,
          step.id,
        );
      }
    });

    test('moves through local setup and skipping keeps a local-only state', () {
      var progress = const SetupProgress();
      progress = pipeline.advance(progress);
      expect(progress.stepId, 'spend');
      progress = pipeline.advance(progress);
      expect(progress.stepId, 'budget');
      progress = pipeline.advance(progress);
      expect(progress.stepId, 'statement');
      progress = pipeline.skipOptional(progress);
      expect(progress.stepId, 'gate');
      progress = pipeline.skipOptional(progress);

      expect(progress.stepId, 'done');
      expect(progress.secureChoice, SecureSetupChoice.later);
      progress = pipeline.advance(progress);
      expect(progress.complete, isTrue);
    });

    test('migrated users see the summary and skip local setup steps', () {
      final migrated = SetupProgress(
        stepId: 'welcome',
        localComplete: true,
        migrated: true,
      );

      expect(pipeline.stepsFor(migrated).map((step) => step.id), [
        'welcome',
        'gate',
        'done',
      ]);
      expect(
        () => pipeline.resume(migrated.copyWith(stepId: 'spend')),
        throwsA(isA<SetupModelException>()),
      );
    });

    test('can defer an in-progress secure act and resume at the done step', () {
      final emailStep = SetupProgress(
        stepId: 'email_code',
        localComplete: true,
        secureChoice: SecureSetupChoice.now,
      );
      final deferred = pipeline.skipOptional(emailStep);

      expect(deferred.stepId, 'done');
      expect(deferred.secureChoice, SecureSetupChoice.later);
      expect(pipeline.resume(deferred), same(deferred));
    });

    test('persists progress without storing any secret fields', () {
      final progress = SetupProgress(
        stepId: 'recovery_phrase',
        localComplete: true,
        secureChoice: SecureSetupChoice.now,
      );
      final restored = SetupProgress.fromJson(progress.toJson());
      final fields = progress.toJson().keys.map((key) => key.toLowerCase());

      expect(restored.stepId, progress.stepId);
      expect(restored.secureChoice, SecureSetupChoice.now);
      expect(fields, isNot(contains('password')));
      expect(fields, isNot(contains('phrase')));
      expect(fields, isNot(contains('dek')));
    });

    test('numbers steps per act and leaves gate and done unnumbered', () {
      final steps = pipeline.stepsFor(
        const SetupProgress(
          stepId: 'email_code',
          localComplete: true,
          secureChoice: SecureSetupChoice.now,
        ),
      );
      final email = steps.firstWhere((step) => step.id == 'email_code');
      final gate = steps.firstWhere((step) => step.id == 'gate');
      final done = steps.firstWhere((step) => step.id == 'done');

      expect(email.stepNumber, 1);
      expect(email.stepCount, 4);
      expect(gate.stepNumber, 0);
      expect(done.stepNumber, 0);
    });
  });

  group('StarterPack', () {
    test('loads unique starter names and valid palette swatches', () {
      expect(starterPack.validate(), isEmpty);
      expect(
        starterPack.categories.any((category) => category.isSaving),
        isTrue,
      );
      expect(starterPack.groups.map((group) => group.id), [
        'needs',
        'wants',
        'savings',
      ]);
    });

    test(
      'allocates 50/30/20 budgets exactly, including minor-unit remainder',
      () {
        final amounts = starterPack.allocateBudget(
          shapeId: '50_30_20',
          totalMinor: 1234567,
        );
        final byGroup = <String, int>{};
        for (final category in starterPack.categories) {
          byGroup.update(
            category.groupId!,
            (amount) => amount + amounts[category.id]!,
            ifAbsent: () => amounts[category.id]!,
          );
        }

        expect(amounts.values.fold<int>(0, (a, b) => a + b), 1234567);
        expect(byGroup['needs'], 617284);
        expect(byGroup['wants'], 370370);
        expect(byGroup['savings'], 246913);
      },
    );

    test('blank shape returns zero amounts for every category', () {
      final amounts = starterPack.allocateBudget(
        shapeId: 'blank',
        totalMinor: 500000,
      );

      expect(
        amounts.keys,
        containsAll(starterPack.categories.map((c) => c.id)),
      );
      expect(amounts.values, everyElement(0));
    });

    test('rejects invalid colours, duplicate names and non-total shares', () {
      final invalid = StarterPack(
        swatches: const ['#GGGGGG'],
        groups: const [StarterGroup(id: 'g', name: 'Group', color: '#GGGGGG')],
        categories: const [
          StarterCategory(
            id: 'a',
            name: 'Group',
            groupId: 'g',
            isSaving: false,
            color: '#GGGGGG',
          ),
        ],
        budgetShapes: const [
          StarterBudgetShape(
            id: 'bad',
            name: 'Bad',
            groupSharesPercent: {'g': 70},
          ),
        ],
      );

      expect(invalid.validate(), isNotEmpty);
    });

    test('draft round trip contains only non-secret onboarding data', () {
      const draft = SetupDraft(
        budgetShapeId: '50_30_20',
        monthlyTotalMinor: 1234567,
        currencyCode: 'KES',
        email: 'person@example.test',
        categories: [
          SetupCategoryDraft(
            starterId: 'food',
            name: 'Food',
            groupId: 'needs',
            isSaving: false,
            color: '#E0A64B',
          ),
        ],
        categoryAmountsMinor: {'food': 100000},
      );
      final restored = SetupDraft.fromJson(draft.toJson());
      final fields = draft.toJson().keys.map((key) => key.toLowerCase());

      expect(restored.email, draft.email);
      expect(restored.categories.single.name, 'Food');
      expect(restored.categoryAmountsMinor['food'], 100000);
      expect(fields, isNot(contains('password')));
      expect(fields, isNot(contains('phrase')));
      expect(fields, isNot(contains('dek')));
    });
  });
}
