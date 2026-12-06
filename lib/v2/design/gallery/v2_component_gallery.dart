import 'package:ba_core/ba_core.dart';
import 'package:flutter/material.dart';

import '../components/v2_components.dart';
import '../tokens/v2_theme.dart';

class V2ComponentGalleryPage extends StatelessWidget {
  const V2ComponentGalleryPage({super.key});

  static const _insight = FormattedInsight(
    headline: 'Eating out is running warm',
    supportingLine: 'Spending is KES 2,000 over this month’s budget.',
    actionLabel: 'See transactions',
    target: InsightTarget(
      kind: InsightTargetKind.categoryTransactions,
      categoryId: 'gallery-category',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = V2Palette.of(context);
    return V2PageFrame(
      title: 'V2 component gallery',
      action: TextButton(
        onPressed: () => V2ResponsiveModal.show<void>(
          context,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Responsive modal',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              const Text('The surface follows the current theme.'),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
        child: const Text('Show modal'),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const V2SectionCard(
              child: Text('SectionCard: a static titled surface.'),
            ),
            const SizedBox(height: 12),
            const V2DisclosureCard(
              title: 'DisclosureCard (collapsed)',
              summary: 'Tap the whole header to expand.',
              child: Text('Collapsed example details.'),
            ),
            const SizedBox(height: 12),
            const V2DisclosureCard(
              title: 'DisclosureCard (expanded)',
              summary: 'This example starts open.',
              initiallyExpanded: true,
              child: Text('Expanded example details.'),
            ),
            const SizedBox(height: 12),
            const V2StatTile(
              label: 'Spent',
              value: 'KES 68,100',
              supportingText: 'of KES 75,000 budget',
              progress: 0.91,
            ),
            const SizedBox(height: 12),
            const V2SectionCard(
              child: V2CategoryBar(
                name: 'Eating out',
                spentMinor: 1200000,
                budgetMinor: 1000000,
                currencyCode: 'KES',
              ),
            ),
            const SizedBox(height: 12),
            V2InsightCard(
              insight: _insight,
              kind: InsightKind.pace,
              onPressed: () {},
            ),
            const SizedBox(height: 12),
            V2EmptyState(
              title: 'Nothing here yet',
              message: 'Add a statement to see where your money went.',
              actionLabel: 'Add statement',
              onAction: () {},
            ),
            const SizedBox(height: 12),
            V2ErrorState(
              message: 'Check your connection and try again.',
              onRetry: () {},
            ),
            const SizedBox(height: 12),
            const V2SectionCard(
              child: Wrap(
                alignment: WrapAlignment.spaceAround,
                spacing: 12,
                runSpacing: 12,
                children: [
                  V2MascotSlot(mood: MascotMood.happy),
                  V2MascotSlot(mood: MascotMood.thinking),
                  V2MascotSlot(mood: MascotMood.worried),
                  V2MascotSlot(mood: MascotMood.sleepy),
                  V2MascotSlot(mood: MascotMood.working),
                  V2MascotSlot(mood: MascotMood.proud),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                V2StatusChip(label: 'On track', color: palette.onTrack),
                V2StatusChip(label: 'Getting close', color: palette.close),
                V2StatusChip(label: 'Over budget', color: palette.over),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 360,
              child: V2SectionCard(
                child: V2StepScaffold(
                  title: 'StepScaffold',
                  stepNumber: 2,
                  stepCount: 4,
                  canGoBack: true,
                  onBack: () {},
                  actions: [
                    OutlinedButton(onPressed: () {}, child: const Text('Back')),
                    FilledButton(
                      onPressed: () {},
                      child: const Text('Continue'),
                    ),
                  ],
                  child: const Center(child: Text('Step content')),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
