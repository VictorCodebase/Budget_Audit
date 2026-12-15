import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_ports.dart';
import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

const _labels = <BackupStage, String>{
  BackupStage.makeKey: 'Making your key',
  BackupStage.protectKey: 'Protecting it with your password and phrase',
  BackupStage.saveKeys: 'Saving the protected key to your account',
  BackupStage.linkDevice: 'Linking this device',
};

/// Progress is driven by the stages the vault service reports as complete.
/// Nothing here runs on a timer.
class SecuringStep extends StatelessWidget {
  const SecuringStep({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final failed = vm.securingFailed;
    return ObStepFrame(
      primaryLabel: failed ? 'Try again' : null,
      onPrimary: failed ? vm.retrySecuring : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: focused, working
          ObStepHeader(
            title: failed ? 'That didn’t finish.' : 'Locking things up…',
            body:
                'Your key is made on this device, so only you can unlock your data.',
          ),
          const SizedBox(height: ObSpace.lg),
          ObCard(
            tinted: true,
            padding: const EdgeInsets.all(ObSpace.sm),
            child: Column(
              children: [
                for (final stage in BackupStage.values) ...[
                  if (stage.index > 0) const SizedBox(height: ObSpace.sm),
                  _StageRow(
                    label: _labels[stage]!,
                    state: stage.index < vm.stagesDone
                        ? _StageState.done
                        : (stage.index == vm.stagesDone && !failed)
                        ? _StageState.working
                        : _StageState.queued,
                  ),
                ],
              ],
            ),
          ),
          if (failed && vm.error != null) ...[
            const SizedBox(height: ObSpace.md),
            ObBanner(vm.error!),
          ],
          const SizedBox(height: ObSpace.lg),
          const ObPrivacyNote('Encrypted before it leaves this device.'),
        ],
      ),
    );
  }
}

enum _StageState { done, working, queued }

class _StageRow extends StatelessWidget {
  const _StageRow({required this.label, required this.state});
  final String label;
  final _StageState state;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final (statusText, color) = switch (state) {
      _StageState.done => ('Done', p.good),
      _StageState.working => ('Working', p.brandText),
      _StageState.queued => ('Queued', p.inkMuted),
    };
    return Semantics(
      label: '$label. $statusText',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(ObRadius.md),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: switch (state) {
                _StageState.done => Icon(
                  Icons.check_circle,
                  size: 22,
                  color: p.good,
                ),
                _StageState.working => Padding(
                  padding: const EdgeInsets.all(3),
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: p.brandText,
                  ),
                ),
                _StageState.queued => Icon(
                  Icons.schedule,
                  size: 22,
                  color: p.inkMuted,
                ),
              },
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: ObType.label(context).copyWith(
                  color: state == _StageState.queued ? p.inkMuted : p.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(ObRadius.md),
              ),
              child: Text(
                statusText,
                style: ObType.caption(
                  context,
                ).copyWith(color: color, letterSpacing: 0),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
