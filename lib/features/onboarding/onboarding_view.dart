import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'onboarding_ports.dart';
import 'onboarding_viewmodel.dart';

import 'onboarding_tokens.dart';
import 'widgets/backup_choice_step.dart';
import 'widgets/budget_step.dart';
import 'widgets/categories_step.dart';
import 'widgets/done_step.dart';
import 'widgets/email_step.dart';
import 'widgets/password_step.dart';
import 'widgets/recovery_phrase_step.dart';
import 'widgets/securing_step.dart';
import 'widgets/statement_step.dart';
import 'widgets/welcome_step.dart';

/// Entry point of the v2 onboarding flow. Expects an [OnboardingViewModel]
/// above it in the tree (Provider), like every other v2 view.
class OnboardingView extends StatelessWidget {
  const OnboardingView({
    super.key,
    required this.onFinished,
    this.onRestoreRequested,
  });

  /// Called once, from the last step. When the result carries a statement the
  /// shell should open Import with it.
  final ValueChanged<OnboardingResult> onFinished;

  /// Supply only when restoring from another device exists. Without it the
  /// welcome step does not mention restoring.
  final VoidCallback? onRestoreRequested;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final p = context.ob;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) vm.handleSystemBack();
      },
      child: Scaffold(
        backgroundColor: p.canvas,
        body: AnimatedSwitcher(
          duration: obDuration(context, 250),
          child: KeyedSubtree(
            key: ValueKey(vm.step),
            child: switch (vm.step) {
              OnboardingStep.welcome => WelcomeStep(
                onRestoreRequested: onRestoreRequested,
              ),
              OnboardingStep.backupChoice => const BackupChoiceStep(),
              OnboardingStep.email => const EmailStep(),
              OnboardingStep.password => const PasswordStep(),
              OnboardingStep.recoveryPhrase => const RecoveryPhraseStep(),
              OnboardingStep.securing => const SecuringStep(),
              OnboardingStep.categories => const CategoriesStep(),
              OnboardingStep.budget => const BudgetStep(),
              OnboardingStep.statement => const StatementStep(),
              OnboardingStep.done => DoneStep(onFinished: onFinished),
            },
          ),
        ),
      ),
    );
  }
}
