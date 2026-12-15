import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

/// Two phases on one step: enter the email, then enter the six-digit code.
class EmailStep extends StatefulWidget {
  const EmailStep({super.key});

  @override
  State<EmailStep> createState() => _EmailStepState();
}

class _EmailStepState extends State<EmailStep> {
  late final TextEditingController _email;
  final TextEditingController _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(
      text: context.read<OnboardingViewModel>().email,
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    // The view model clears the code on a fresh send or when going back.
    if (vm.code.isEmpty && _code.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _code.clear();
      });
    }
    final enteringCode = vm.emailPhase == EmailPhase.codeSent;
    return ObStepFrame(
      primaryLabel: enteringCode ? 'Verify code' : 'Send code',
      onPrimary: enteringCode
          ? (vm.code.length == 6 ? vm.verifyCode : null)
          : (vm.emailValid ? vm.sendCode : null),
      primaryBusy: vm.busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: attentive
          ObStepHeader(
            title: enteringCode ? 'Check your email.' : 'What’s your email?',
            body: enteringCode
                ? 'I sent a six-digit code to ${vm.email.trim()}.'
                : 'I’ll send you a six-digit code. No password needed for this part.',
          ),
          const SizedBox(height: ObSpace.lg),
          if (enteringCode) ...[
            ObField(
              label: 'Six-digit code',
              controller: _code,
              hint: '000000',
              largeText: true,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              autofocus: true,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onChanged: vm.updateCode,
            ),
            const SizedBox(height: ObSpace.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ObTextButton(
                  label: 'Use a different email',
                  onPressed: vm.changeEmail,
                ),
                ObTextButton(
                  label: vm.resendIn > 0
                      ? 'Resend in ${vm.resendIn}s'
                      : 'Resend code',
                  onPressed: vm.resendIn > 0 || vm.busy ? null : vm.resendCode,
                ),
              ],
            ),
          ] else
            ObField(
              label: 'Email address',
              controller: _email,
              hint: 'you@example.com',
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.send,
              autofocus: true,
              onChanged: vm.updateEmail,
              onSubmitted: (_) => vm.emailValid ? vm.sendCode() : null,
            ),
          if (vm.error != null) ...[
            const SizedBox(height: ObSpace.md),
            ObBanner(vm.error!),
          ],
          const SizedBox(height: ObSpace.lg),
          const ObPrivacyNote(
            'Your backup is encrypted. Only you can read it.',
          ),
        ],
      ),
    );
  }
}
