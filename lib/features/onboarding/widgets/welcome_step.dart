import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

class WelcomeStep extends StatelessWidget {
  const WelcomeStep({super.key, this.onRestoreRequested});

  /// Shown only when restoring from another device is wired in.
  final VoidCallback? onRestoreRequested;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<OnboardingViewModel>();
    return ObStepFrame(
      showProgress: false,
      centerActions: true,
      primaryLabel: 'Let’s start',
      onPrimary: vm.next,
      secondaryLabel: onRestoreRequested == null
          ? null
          : 'I already use Budget Audit on another device',
      onSecondary: onRestoreRequested,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: happy, welcoming
          const ObMascot(size: 96),
          const SizedBox(height: ObSpace.xl),
          Semantics(
            header: true,
            child: Text(
              'Hi! Let’s get your budget ready.',
              textAlign: TextAlign.center,
              style: ObType.display(context),
            ),
          ),
          const SizedBox(height: ObSpace.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              'It only takes a few minutes. Your data stays on this device unless you set up a backup.',
              textAlign: TextAlign.center,
              style: ObType.bodyLg(context),
            ),
          ),
          const SizedBox(height: ObSpace.xl),
          const ObPrivacyNote('Private and works offline'),
        ],
      ),
    );
  }
}
