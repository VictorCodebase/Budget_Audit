import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';

/// Shared layout for every step: progress header, a scrolling content column
/// (centred when short, 560 wide at most) and a pinned action bar. The same
/// structure on phones and desktops, so nothing changes shape between them.
class ObStepFrame extends StatelessWidget {
  const ObStepFrame({
    super.key,
    required this.child,
    this.primaryLabel,
    this.onPrimary,
    this.primaryBusy = false,
    this.secondaryLabel,
    this.onSecondary,
    this.showProgress = true,
    this.centerActions = false,
    this.showBack,
  }) : assert(
         centerActions || secondaryLabel == null || primaryLabel == null,
         'The action bar holds a primary or a secondary action, not both. '
         'Use centerActions for the pair.',
       );

  final Widget child;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final bool primaryBusy;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool showProgress;

  /// Stacked, centred actions (welcome and done).
  final bool centerActions;

  /// Overrides the view model's `canGoBack`.
  final bool? showBack;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final p = context.ob;
    return ColoredBox(
      color: p.canvas,
      child: SafeArea(
        child: Column(
          children: [
            if (showProgress)
              _Constrained(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    ObSpace.md,
                    ObSpace.md,
                    ObSpace.md,
                    0,
                  ),
                  child: _ProgressHeader(
                    number: vm.stepNumber,
                    total: vm.stepTotal,
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Center(
                      child: _Constrained(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: ObSpace.md,
                            vertical: ObSpace.lg,
                          ),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _Constrained(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  ObSpace.md,
                  ObSpace.sm,
                  ObSpace.md,
                  ObSpace.md,
                ),
                child: centerActions ? _centered(context) : _bar(context, vm),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _centered(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (primaryLabel != null)
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: ObButton(
            label: primaryLabel!,
            onPressed: onPrimary,
            busy: primaryBusy,
            expand: true,
          ),
        ),
      if (secondaryLabel != null)
        ObTextButton(label: secondaryLabel!, onPressed: onSecondary),
    ],
  );

  Widget _bar(BuildContext context, OnboardingViewModel vm) {
    final back = (showBack ?? vm.canGoBack)
        ? ObTextButton(
            label: 'Back',
            icon: Icons.arrow_back,
            onPressed: vm.back,
          )
        : null;
    final secondary = secondaryLabel == null
        ? null
        : ObTextButton(label: secondaryLabel!, onPressed: onSecondary);
    return LayoutBuilder(
      builder: (context, c) {
        final narrow = c.maxWidth < 480;
        final primary = primaryLabel == null
            ? null
            : ObButton(
                label: primaryLabel!,
                onPressed: onPrimary,
                busy: primaryBusy,
                expand: narrow,
              );
        return Row(
          children: [
            if (back != null) back,
            if (narrow && primary != null) ...[
              const SizedBox(width: ObSpace.sm),
              Expanded(child: primary),
            ] else ...[
              const Spacer(),
              if (secondary != null) secondary,
              if (primary != null) primary,
            ],
            if (narrow && primary == null) ...[
              const Spacer(),
              if (secondary != null) secondary,
            ],
          ],
        );
      },
    );
  }
}

class _Constrained extends StatelessWidget {
  const _Constrained({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: obMaxWidth),
      child: child,
    ),
  );
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.number, required this.total});
  final int number;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    final value = total == 0 ? 0.0 : number / total;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('BUDGET AUDIT', style: ObType.caption(context)),
            Text(
              'STEP $number OF $total',
              style: ObType.caption(context).copyWith(color: p.brandText),
            ),
          ],
        ),
        const SizedBox(height: ObSpace.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: value),
            duration: obDuration(context, 400),
            curve: Curves.easeOut,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 4,
              backgroundColor: p.border,
              color: p.brandText,
              semanticsLabel: 'Step $number of $total',
            ),
          ),
        ),
      ],
    );
  }
}
