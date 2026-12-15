import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../password_strength.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

class PasswordStep extends StatefulWidget {
  const PasswordStep({super.key});

  @override
  State<PasswordStep> createState() => _PasswordStepState();
}

class _PasswordStepState extends State<PasswordStep> {
  late final TextEditingController _password;
  late final TextEditingController _confirm;
  bool _showPassword = false;
  bool _showConfirm = false;

  @override
  void initState() {
    super.initState();
    final vm = context.read<OnboardingViewModel>();
    _password = TextEditingController(text: vm.password);
    _confirm = TextEditingController(text: vm.confirm);
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Widget _eye(bool visible, VoidCallback onTap, String name) => IconButton(
    tooltip: visible ? 'Hide $name' : 'Show $name',
    icon: Icon(
      visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
    ),
    color: context.ob.inkMuted,
    onPressed: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    return ObStepFrame(
      primaryLabel: 'Continue',
      onPrimary: vm.canContinuePassword ? vm.continueFromPassword : null,
      primaryBusy: vm.busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: reassuring
          const ObStepHeader(
            title: 'Create your password.',
            body:
                'It locks your data on this device. I never see it, so I can’t reset it.',
          ),
          const SizedBox(height: ObSpace.lg),
          ObField(
            label: 'Password',
            controller: _password,
            hint: 'Choose a password',
            obscure: !_showPassword,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            autofocus: true,
            suffix: _eye(
              _showPassword,
              () => setState(() => _showPassword = !_showPassword),
              'password',
            ),
            onChanged: vm.updatePassword,
          ),
          const SizedBox(height: ObSpace.sm),
          _StrengthMeter(strength: vm.passwordStrength),
          const SizedBox(height: ObSpace.md),
          ObField(
            label: 'Confirm password',
            controller: _confirm,
            hint: 'Type it once more',
            obscure: !_showConfirm,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            suffix: _eye(
              _showConfirm,
              () => setState(() => _showConfirm = !_showConfirm),
              'password',
            ),
            errorText: vm.showMismatch ? 'These two don’t match yet.' : null,
            onChanged: vm.updateConfirm,
            onSubmitted: (_) =>
                vm.canContinuePassword ? vm.continueFromPassword() : null,
          ),
          if (vm.error != null) ...[
            const SizedBox(height: ObSpace.md),
            ObBanner(vm.error!),
          ],
        ],
      ),
    );
  }
}

class _StrengthMeter extends StatelessWidget {
  const _StrengthMeter({required this.strength});
  final PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final color = switch (strength.segments) {
      1 => p.over,
      2 => p.watch,
      _ => p.good,
    };
    return Semantics(
      label: strength.segments == 0
          ? 'Password strength'
          : 'Password strength: ${strength.label}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: ObSpace.xs),
                Expanded(
                  child: AnimatedContainer(
                    duration: obDuration(context, 200),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < strength.segments ? color : p.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: ObSpace.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                strength.label,
                style: ObType.label(context).copyWith(color: color),
              ),
              Text(
                'At least 10 characters',
                style: ObType.bodyMd(context).copyWith(fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
