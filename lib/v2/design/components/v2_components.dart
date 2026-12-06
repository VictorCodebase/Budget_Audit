import 'dart:math' as math;

import 'package:ba_core/ba_core.dart';
import 'package:flutter/material.dart';

import '../../app/v2_format.dart';
import '../tokens/v2_theme.dart';

class V2SectionCard extends StatelessWidget {
  const V2SectionCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.outline.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: palette.text.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class V2DisclosureCard extends StatefulWidget {
  const V2DisclosureCard({
    required this.title,
    required this.child,
    this.summary,
    this.initiallyExpanded = false,
    super.key,
  });

  final String title;
  final String? summary;
  final Widget child;
  final bool initiallyExpanded;

  @override
  State<V2DisclosureCard> createState() => _V2DisclosureCardState();
}

class _V2DisclosureCardState extends State<V2DisclosureCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return V2SectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Semantics(
            key: ValueKey('disclosure-${widget.title}'),
            button: true,
            expanded: _expanded,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (widget.summary != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              widget.summary!,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.textMuted),
                            ),
                          ],
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(Icons.expand_more, color: palette.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

class V2StatTile extends StatelessWidget {
  const V2StatTile({
    required this.label,
    required this.value,
    this.height,
    this.supportingText,
    this.progress,
    super.key,
  });

  final String label;
  final String value;
  final double? height;
  final String? supportingText;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return SizedBox(
      height: height,
      child: V2SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: palette.textMuted),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress!.clamp(0, 1).toDouble(),
                  minHeight: 5,
                  backgroundColor: palette.surfaceHigh,
                  color: palette.brand,
                ),
              ),
            ],
            if (supportingText != null) ...[
              const SizedBox(height: 4),
              Text(
                supportingText!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class V2CategoryBar extends StatelessWidget {
  const V2CategoryBar({
    required this.name,
    required this.spentMinor,
    required this.budgetMinor,
    required this.currencyCode,
    this.isFixed = false,
    this.onTap,
    super.key,
  });

  final String name;
  final int spentMinor;
  final int budgetMinor;
  final String currencyCode;
  final bool isFixed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final ratio = budgetMinor <= 0 ? 0.0 : spentMinor / budgetMinor;
    final fill = ratio.clamp(0.0, 1.0);
    final status = isFixed
        ? palette.neutralBar
        : ratio < 0.8
        ? palette.onTrack
        : ratio <= 1
        ? palette.close
        : palette.over;
    final overAmount = spentMinor - budgetMinor;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(name)),
                Flexible(
                  child: Text(
                    '${formatV2Money(spentMinor, currencyCode)}'
                    '${budgetMinor > 0 ? ' / ${formatV2Money(budgetMinor, currencyCode)}' : ''}',
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Tooltip(
              message: budgetMinor > 0
                  ? '$name: spent ${formatV2Money(spentMinor, currencyCode)} '
                        'of ${formatV2Money(budgetMinor, currencyCode)} '
                        '(${(ratio * 100).round()}% of this category budget).'
                  : '$name: ${formatV2Money(spentMinor, currencyCode)} spent; '
                        'no budget set.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (budgetMinor > 0)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final fillWidth = constraints.maxWidth * fill;
                        return SizedBox(
                          key: const ValueKey('category-bar-track'),
                          height: 8,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: palette.surfaceHigh,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  key: const ValueKey('category-bar-fill'),
                                  width: fillWidth,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: status,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                              ),
                              if (ratio > 1)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: SizedBox(
                                    width: 3,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: palette.text,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  Text(
                    budgetMinor > 0
                        ? '${(ratio * 100).round()}% of category budget'
                        : 'No budget set',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.textMuted),
                  ),
                ],
              ),
            ),
            if (ratio > 1)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Over by ${formatV2Money(overAmount, currencyCode)}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: status),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class V2InsightCard extends StatelessWidget {
  const V2InsightCard({
    required this.insight,
    required this.kind,
    required this.onPressed,
    super.key,
  });

  final FormattedInsight insight;
  final InsightKind kind;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final color = switch (kind) {
      InsightKind.pace => palette.over,
      InsightKind.biggestMover => palette.close,
      InsightKind.unbudgeted => palette.textMuted,
      InsightKind.win => palette.onTrack,
    };
    return V2SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            insight.headline,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            insight.supportingLine,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: palette.textMuted),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: onPressed,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: Text(insight.actionLabel),
            style: TextButton.styleFrom(foregroundColor: color),
          ),
        ],
      ),
    );
  }
}

class V2EmptyState extends StatelessWidget {
  const V2EmptyState({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.illustration = 'empty',
    this.centerIllustration = false,
    this.illustrationScale = 1,
    super.key,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String illustration;
  final bool centerIllustration;
  final double illustrationScale;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 560.0;
        final desiredIllustrationWidth =
            (availableWidth * 0.43).clamp(0.0, 220.0).toDouble() *
            illustrationScale;
        final desiredIllustrationHeight = desiredIllustrationWidth * 1.46;
        final illustrationHeight = constraints.maxHeight.isFinite
            ? math.min(desiredIllustrationHeight, constraints.maxHeight * 0.38)
            : desiredIllustrationHeight;
        final illustrationWidth = illustrationHeight / 1.46;
        final desiredHeight = illustrationHeight + 200;
        final minimumHeight = constraints.maxHeight.isFinite
            ? math.min(desiredHeight, constraints.maxHeight)
            : desiredHeight;
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: minimumHeight),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  24,
                  24,
                  illustrationHeight + 12,
                ),
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Text(message, textAlign: TextAlign.center),
                        ),
                        if (actionLabel != null && onAction != null) ...[
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: onAction,
                            child: Text(actionLabel!),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: centerIllustration
                    ? (availableWidth - illustrationWidth) / 2
                    : -12,
                bottom: -10,
                width: illustrationWidth,
                height: illustrationHeight,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: V2Illustration(name: illustration),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class V2ErrorState extends StatelessWidget {
  const V2ErrorState({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return V2EmptyState(
      title: 'That did not load',
      message: message,
      actionLabel: 'Try again',
      onAction: onRetry,
      illustration: 'error',
    );
  }
}

class V2Illustration extends StatelessWidget {
  const V2Illustration({required this.name, super.key});

  final String name;

  @override
  Widget build(BuildContext context) {
    final mode = Theme.of(context).brightness == Brightness.dark
        ? 'dark'
        : 'light';
    return Image.asset(
      'assets/images/$name-$mode.png',
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
    );
  }
}

class V2MascotSlot extends StatelessWidget {
  const V2MascotSlot({this.size = 56, this.mood = MascotMood.happy, super.key});

  final double size;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: palette.surfaceLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Image.asset(
        'assets/images/300x300.png',
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.auto_stories_outlined, color: palette.brand),
      ),
    );
  }
}

class V2ResponsiveModal extends StatelessWidget {
  const V2ResponsiveModal({required this.child, super.key});

  final Widget child;

  static Future<T?> show<T>(BuildContext context, {required Widget child}) {
    final palette = V2Palette.of(context);
    if (MediaQuery.sizeOf(context).width >= 840) {
      return showDialog<T>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: V2ResponsiveModal(child: child),
        ),
      );
    }
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.surface,
      builder: (context) => V2ResponsiveModal(child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = (MediaQuery.sizeOf(context).height - keyboardInset - 48)
        .clamp(0.0, double.infinity)
        .toDouble();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 24, 20, keyboardInset + 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
          child: child,
        ),
      ),
    );
  }
}

enum MascotMood { happy, thinking, worried, sleepy, working, proud }

class V2StatusChip extends StatelessWidget {
  const V2StatusChip({required this.label, this.color, super.key});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final value = color ?? palette.brand;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: value.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: value,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class V2StepScaffold extends StatelessWidget {
  const V2StepScaffold({
    required this.title,
    required this.stepNumber,
    required this.stepCount,
    required this.child,
    required this.actions,
    this.canGoBack = false,
    this.onBack,
    super.key,
  });

  final String title;
  final int stepNumber;
  final int stepCount;
  final Widget child;
  final List<Widget> actions;
  final bool canGoBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final progress = stepCount <= 0 ? 0.0 : stepNumber / stepCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (canGoBack)
              IconButton(
                tooltip: 'Go back',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back),
              ),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            if (stepCount > 1)
              Text(
                'Step $stepNumber of $stepCount',
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: palette.brand),
              ),
          ],
        ),
        if (stepCount > 1) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: palette.surfaceHigh,
              color: palette.brand,
            ),
          ),
        ],
        const SizedBox(height: 24),
        Expanded(child: child),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 12,
            children: actions,
          ),
        ],
      ],
    );
  }
}

class V2PageFrame extends StatelessWidget {
  const V2PageFrame({
    required this.title,
    required this.child,
    this.action,
    this.header,
    this.maxWidth = 1200,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? action;
  final Widget? header;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 840 ? 16.0 : 24.0;
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header ??
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.headlineLarge,
                          ),
                        ),
                        if (action != null) action!,
                      ],
                    ),
                const SizedBox(height: 24),
                Expanded(
                  child: Material(color: palette.background, child: child),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
