import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_ports.dart';
import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

class DoneStep extends StatelessWidget {
  const DoneStep({super.key, required this.onFinished});
  final ValueChanged<OnboardingResult> onFinished;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final p = context.ob;
    final hasStatement = vm.result.statement != null;
    final message = vm.vaultCreated
        ? 'Your backup is encrypted, and only you can read it.'
        : vm.choseBackupLater
        ? 'No problem. Your data stays on this device. You can set up a private backup any time in Settings.'
        : 'Your data stays on this device.';
    return ObStepFrame(
      showProgress: false,
      centerActions: true,
      primaryLabel: hasStatement ? 'Sort my payments' : 'Go to Home',
      onPrimary: () =>
          onFinished(hasStatement ? vm.result : const OnboardingResult()),
      secondaryLabel: hasStatement ? 'Go to Home' : null,
      onSecondary: hasStatement
          ? () => onFinished(const OnboardingResult())
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: proud
          const ObMascot(size: 96),
          const SizedBox(height: ObSpace.xl),
          Semantics(
            header: true,
            child: Text(
              'You’re all set.',
              textAlign: TextAlign.center,
              style: ObType.display(context),
            ),
          ),
          const SizedBox(height: ObSpace.xs),
          Text(
            'Nice work.',
            style: ObType.headline(context).copyWith(color: p.brandText),
          ),
          const SizedBox(height: ObSpace.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: ObType.bodyLg(context),
            ),
          ),
        ],
      ),
    );
  }
}
