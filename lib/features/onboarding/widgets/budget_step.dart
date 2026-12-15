import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../amount_format.dart';
import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

class BudgetStep extends StatelessWidget {
  const BudgetStep({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final p = context.ob;
    final rows = vm.selectedCategories;
    return ObStepFrame(
      primaryLabel: 'Save my budget',
      onPrimary: vm.canSaveBudget ? vm.saveBudget : null,
      primaryBusy: vm.busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: thoughtful
          const ObStepHeader(
            compact: true,
            title: 'How much for each?',
            body: 'A rough number is fine. You can change it any time.',
          ),
          const SizedBox(height: ObSpace.lg),
          LayoutBuilder(
            builder: (context, c) {
              final fill = _ModeCard(
                title: 'Fill in myself',
                subtitle: 'Your own amount for every category.',
                selected: vm.budgetMode == BudgetMode.manual,
                onTap: () => vm.setBudgetMode(BudgetMode.manual),
              );
              final split = _ModeCard(
                title: 'Split a monthly total',
                subtitle: 'A 50/30/20 starting point you can adjust.',
                selected: vm.budgetMode == BudgetMode.split,
                onTap: () => vm.setBudgetMode(BudgetMode.split),
                footer: vm.budgetMode == BudgetMode.split
                    ? Row(
                        children: [
                          Text('Total', style: ObType.label(context)),
                          const SizedBox(width: ObSpace.sm),
                          Expanded(
                            child: _AmountField(
                              semanticsLabel: 'Monthly total',
                              value: vm.baseTotal,
                              onChanged: vm.updateBaseTotal,
                            ),
                          ),
                        ],
                      )
                    : null,
              );
              if (c.maxWidth < 480) {
                return Column(
                  children: [
                    fill,
                    const SizedBox(height: ObSpace.sm),
                    split,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: fill),
                  const SizedBox(width: ObSpace.sm),
                  Expanded(child: split),
                ],
              );
            },
          ),
          const SizedBox(height: ObSpace.lg),
          ObCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ObSpace.md,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(ObRadius.lg),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('CATEGORY', style: ObType.caption(context)),
                      Text('EACH MONTH', style: ObType.caption(context)),
                    ],
                  ),
                ),
                for (final c in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ObSpace.md,
                      vertical: ObSpace.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: ObSpace.sm,
                            runSpacing: ObSpace.xs,
                            children: [
                              Text(
                                c.name,
                                style: ObType.label(
                                  context,
                                ).copyWith(fontSize: 14),
                              ),
                              if (c.isSaving) const _SetAsideBadge(),
                            ],
                          ),
                        ),
                        const SizedBox(width: ObSpace.sm),
                        SizedBox(
                          width: 148,
                          child: _AmountField(
                            key: ValueKey(c.id),
                            semanticsLabel: 'Monthly amount for ${c.name}',
                            value: vm.amountFor(c.id),
                            onChanged: (v) => vm.updateAmount(c.id, v),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: ObSpace.xs),
              ],
            ),
          ),
          const SizedBox(height: ObSpace.md),
          ObCard(
            tinted: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text('TOTAL EACH MONTH', style: ObType.caption(context)),
                Text(
                  'KES ${formatAmount(vm.totalAmount)}',
                  style: ObType.figure(context, size: 24),
                ),
              ],
            ),
          ),
          if (!vm.canSaveBudget) ...[
            const SizedBox(height: ObSpace.sm),
            Text(
              'Add an amount to at least one category to save.',
              style: ObType.bodyMd(context),
            ),
          ],
          if (vm.error != null) ...[
            const SizedBox(height: ObSpace.md),
            ObBanner(vm.error!),
          ],
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.footer,
  });
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '$title. $subtitle',
      child: Material(
        color: selected ? p.surfaceAlt : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ObRadius.lg),
          side: BorderSide(
            color: selected ? p.brand : p.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(ObSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ObType.headline(context).copyWith(fontSize: 17),
                ),
                const SizedBox(height: ObSpace.xs),
                Text(subtitle, style: ObType.bodyMd(context)),
                if (footer != null) ...[
                  const SizedBox(height: ObSpace.md),
                  footer!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetAsideBadge extends StatelessWidget {
  const _SetAsideBadge();

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.brand.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ObRadius.md),
      ),
      child: Text(
        'Set aside',
        style: ObType.caption(
          context,
        ).copyWith(color: p.brandText, letterSpacing: 0),
      ),
    );
  }
}

/// KES-prefixed whole-amount field. Follows the view model's value so a split
/// can refill it, without fighting the cursor while the user types.
class _AmountField extends StatefulWidget {
  const _AmountField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticsLabel,
  });
  final int value;
  final ValueChanged<int> onChanged;
  final String semanticsLabel;

  @override
  State<_AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<_AmountField> {
  late final TextEditingController _c = TextEditingController(
    text: _text(widget.value),
  );

  static String _text(int v) => v > 0 ? formatAmount(v) : '';

  @override
  void didUpdateWidget(covariant _AmountField old) {
    super.didUpdateWidget(old);
    if (parseAmount(_c.text) != widget.value) _c.text = _text(widget.value);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(ObRadius.md),
      borderSide: BorderSide(color: c, width: w),
    );
    return Semantics(
      label: widget.semanticsLabel,
      child: TextField(
        controller: _c,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.end,
        inputFormatters: [ThousandsInputFormatter()],
        onChanged: (t) => widget.onChanged(parseAmount(t)),
        cursorColor: p.brand,
        style: ObType.figure(context, size: 15),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: p.surfaceAlt,
          hintText: '0',
          hintStyle: ObType.figure(
            context,
            size: 15,
          ).copyWith(color: p.inkMuted),
          prefixText: 'KES  ',
          prefixStyle: ObType.bodyMd(context).copyWith(fontSize: 13),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: border(p.border, 1),
          enabledBorder: border(p.border, 1),
          focusedBorder: border(p.brand, 1.5),
        ),
      ),
    );
  }
}
