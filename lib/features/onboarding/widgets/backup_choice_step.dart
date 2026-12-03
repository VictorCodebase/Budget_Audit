import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

class BackupChoiceStep extends StatelessWidget {
  const BackupChoiceStep({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    return ObStepFrame(
      primaryLabel: 'Continue',
      onPrimary: vm.next,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: curious
          const ObStepHeader(
            title: 'Want a private backup?',
            body:
                'Use Budget Audit on more than one device. It’s encrypted before it leaves this one.',
          ),
          const SizedBox(height: ObSpace.lg),
          _ChoiceCard(
            title: 'Set up now',
            subtitle: 'About three minutes',
            selected: vm.backupChoice == BackupChoice.setUpNow,
            onTap: () => vm.selectBackupChoice(BackupChoice.setUpNow),
          ),
          const SizedBox(height: ObSpace.sm),
          _ChoiceCard(
            title: 'Maybe later',
            subtitle: 'Stays on this device. You can set it up in Settings.',
            selected: vm.backupChoice == BackupChoice.maybeLater,
            onTap: () => vm.selectBackupChoice(BackupChoice.maybeLater),
          ),
          const SizedBox(height: ObSpace.lg),
          const ObPrivacyNote('Only you can read your backup.'),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ObRadius.lg),
      side: BorderSide(
        color: selected ? p.brand : p.border,
        width: selected ? 2 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '$title. $subtitle',
      child: Material(
        color: selected ? p.surfaceAlt : p.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(ObSpace.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: ObType.headline(context)),
                      const SizedBox(height: ObSpace.xs),
                      Text(subtitle, style: ObType.bodyMd(context)),
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: obDuration(context, 150),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? p.brand : Colors.transparent,
                    border: Border.all(
                      color: selected ? p.brand : p.border,
                      width: 1.5,
                    ),
                  ),
                  child: selected
                      ? Icon(Icons.check, size: 16, color: p.onBrand)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
