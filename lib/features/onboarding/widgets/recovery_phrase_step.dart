import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

/// Shows the 12 words once. The text is deliberately not selectable and there
/// is no copy button: clipboards and clipboard history leak.
class RecoveryPhraseStep extends StatelessWidget {
  const RecoveryPhraseStep({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final p = context.ob;
    final words = vm.phrase;
    return ObStepFrame(
      primaryLabel: 'I’ve written them down',
      onPrimary: words.length == 12 ? vm.acknowledgePhrase : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: serious, careful
          const ObStepHeader(
            title: 'Your recovery phrase.',
            body:
                'If you forget your password, these 12 words are the only way back in. Write them down and keep them somewhere safe.',
          ),
          const SizedBox(height: ObSpace.lg),
          ObCard(
            tinted: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_outline, size: 16, color: p.brandText),
                    const SizedBox(width: ObSpace.xs),
                    Text(
                      'YOUR 12 WORDS',
                      style: ObType.caption(
                        context,
                      ).copyWith(color: p.brandText),
                    ),
                  ],
                ),
                const SizedBox(height: ObSpace.md),
                for (var row = 0; row < 4; row++) ...[
                  if (row > 0) const SizedBox(height: ObSpace.sm),
                  Row(
                    children: [
                      for (var col = 0; col < 3; col++) ...[
                        if (col > 0) const SizedBox(width: ObSpace.sm),
                        Expanded(
                          child: _WordCell(
                            number: row * 3 + col + 1,
                            word: row * 3 + col < words.length
                                ? words[row * 3 + col]
                                : '',
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: ObSpace.md),
          const ObBanner(
            'Don’t take a screenshot.',
            icon: Icons.no_photography_outlined,
          ),
        ],
      ),
    );
  }
}

class _WordCell extends StatelessWidget {
  const _WordCell({required this.number, required this.word});
  final int number;
  final String word;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Semantics(
      label: 'Word $number: $word',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(ObRadius.md),
          border: Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              number.toString().padLeft(2, '0'),
              style: ObType.caption(context).copyWith(letterSpacing: 0),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                word,
                style: ObType.label(context).copyWith(fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
