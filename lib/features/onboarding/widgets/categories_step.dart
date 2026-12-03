import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../onboarding_tokens.dart';
import '../onboarding_viewmodel.dart';
import 'ob_kit.dart';
import 'ob_step_frame.dart';

class CategoriesStep extends StatefulWidget {
  const CategoriesStep({super.key});

  @override
  State<CategoriesStep> createState() => _CategoriesStepState();
}

class _CategoriesStepState extends State<CategoriesStep> {
  final TextEditingController _newName = TextEditingController();
  String? _addingIn;
  String? _addError;

  @override
  void dispose() {
    _newName.dispose();
    super.dispose();
  }

  void _openAdd(String sectionKey) => setState(() {
    _addingIn = sectionKey;
    _addError = null;
    _newName.clear();
  });

  void _closeAdd() => setState(() {
    _addingIn = null;
    _addError = null;
  });

  void _submitAdd(OnboardingViewModel vm) {
    final key = _addingIn;
    if (key == null) return;
    final problem = vm.addCategory(key, _newName.text);
    if (problem == null) {
      _closeAdd();
    } else {
      setState(() => _addError = problem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OnboardingViewModel>();
    final p = context.ob;
    final count = vm.selectedCount;
    return ObStepFrame(
      primaryLabel: 'Continue',
      onPrimary: vm.canContinueCategories ? vm.continueFromCategories : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // emotion: encouraging
          const ObStepHeader(
            compact: true,
            title: 'What do you spend on?',
            body: 'Pick what fits. You can change all of this later.',
          ),
          const SizedBox(height: ObSpace.lg),
          for (final section in vm.sections) ...[
            _Section(
              name: section.name,
              blurb: section.blurb,
              tinted: section.isSetAside,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: ObSpace.sm,
                    runSpacing: ObSpace.sm,
                    children: [
                      for (final c in vm.categoriesIn(section.key))
                        _CategoryChip(
                          label: c.name,
                          selected: c.selected,
                          onTap: () => vm.toggleCategory(c.id),
                        ),
                      if (_addingIn != section.key)
                        _AddChip(onTap: () => _openAdd(section.key)),
                    ],
                  ),
                  if (_addingIn == section.key) ...[
                    const SizedBox(height: ObSpace.md),
                    ObField(
                      label: 'Add your own',
                      controller: _newName,
                      hint: section.isSetAside
                          ? 'e.g. School fees'
                          : 'e.g. Gym',
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      errorText: _addError,
                      onSubmitted: (_) => _submitAdd(vm),
                    ),
                    const SizedBox(height: ObSpace.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ObTextButton(label: 'Cancel', onPressed: _closeAdd),
                        const SizedBox(width: ObSpace.sm),
                        ObButton(label: 'Add', onPressed: () => _submitAdd(vm)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: ObSpace.md),
          ],
          Semantics(
            liveRegion: true,
            child: Text(
              count == 0
                  ? 'Pick at least one category to continue.'
                  : count == 1
                  ? '1 category selected'
                  : '$count categories selected',
              style: ObType.label(
                context,
              ).copyWith(color: count == 0 ? p.over : p.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.name,
    required this.child,
    this.blurb,
    this.tinted = false,
  });
  final String name;
  final String? blurb;
  final bool tinted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(name.toUpperCase(), style: ObType.caption(context)),
        ),
        if (blurb != null) ...[
          const SizedBox(height: ObSpace.xs),
          Text(blurb!, style: ObType.bodyMd(context)),
        ],
        const SizedBox(height: ObSpace.sm),
        child,
      ],
    );
    return tinted
        ? ObCard(tinted: true, child: body)
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: body,
          );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? p.surfaceAlt : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ObRadius.md),
          side: BorderSide(color: selected ? p.brand : p.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check, size: 16, color: p.brandText),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: ObType.label(
                      context,
                    ).copyWith(color: selected ? p.brandText : p.ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddChip extends StatelessWidget {
  const _AddChip({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.ob;
    return Semantics(
      button: true,
      label: 'Add your own',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ObRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 16, color: p.inkMuted),
                const SizedBox(width: 6),
                Text(
                  'Add your own',
                  style: ObType.label(context).copyWith(color: p.inkMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
