import 'dart:ui' show Tristate;

import 'package:budget_audit/v2/design/components/v2_components.dart';
import 'package:budget_audit/v2/design/gallery/v2_component_gallery.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('V2 headings use Inter', () {
    final theme = V2Theme.light();

    expect(theme.textTheme.headlineLarge?.fontFamily, 'Inter');
    expect(theme.textTheme.headlineMedium?.fontFamily, 'Inter');
  });

  test('text tokens meet WCAG AA contrast on theme surfaces', () {
    for (final palette in [V2Palette.light, V2Palette.dark]) {
      for (final foreground in [palette.text, palette.textMuted]) {
        for (final background in [
          palette.background,
          palette.surface,
          palette.surfaceLow,
        ]) {
          expect(
            _contrastRatio(foreground, background),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    }
  });

  for (final (themeName, isDark) in [('light', false), ('dark', true)]) {
    for (final width in [360.0, 840.0, 1280.0]) {
      testWidgets(
        'component gallery renders at $width dp in $themeName theme',
        (tester) async {
          tester.view
            ..physicalSize = Size(width, 900)
            ..devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            MaterialApp(
              theme: isDark ? V2Theme.dark() : V2Theme.light(),
              home: const Scaffold(body: V2ComponentGalleryPage()),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('SectionCard: a static titled surface.'),
            findsOneWidget,
          );
          expect(find.text('Over by KES 2,000'), findsOneWidget);
          expect(find.text('Try again'), findsOneWidget);
          expect(tester.takeException(), isNull);

          final track = tester.getSize(
            find.byKey(const ValueKey('category-bar-track')),
          );
          final fill = tester.getSize(
            find.byKey(const ValueKey('category-bar-fill')),
          );
          expect(fill.width, lessThanOrEqualTo(track.width));
        },
      );
    }
  }

  for (final (themeName, isDark, suffix) in [
    ('light', false, 'light'),
    ('dark', true, 'dark'),
  ]) {
    testWidgets('state illustrations follow the $themeName theme', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: isDark ? V2Theme.dark() : V2Theme.light(),
          home: Scaffold(
            body: ListView(
              children: const [
                SizedBox(
                  height: 420,
                  child: V2EmptyState(
                    title: 'Nothing here yet',
                    message: 'Your activity will appear here.',
                  ),
                ),
                SizedBox(
                  height: 420,
                  child: V2ErrorState(message: 'Try again.', onRetry: _noop),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final assets = tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => (image.image as AssetImage).assetName)
          .toList();
      expect(assets, contains('assets/images/empty-$suffix.png'));
      expect(assets, contains('assets/images/error-$suffix.png'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty state can center and enlarge its illustration', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 800,
              child: V2EmptyState(
                title: 'No spending',
                message: 'Add transactions to see your spending.',
                centerIllustration: true,
                illustrationScale: 1.7,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final illustration = tester.getRect(find.byType(Image).first);
    expect(illustration.width, greaterThan(220));
    expect(illustration.center.dx, closeTo(400, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('category bars explain budget progress and missing budgets', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: Scaffold(
          body: ListView(
            children: const [
              V2CategoryBar(
                name: 'Health',
                spentMinor: 7500,
                budgetMinor: 10000,
                currencyCode: 'KES',
              ),
              V2CategoryBar(
                name: 'Food',
                spentMinor: 2500,
                budgetMinor: 0,
                currencyCode: 'KES',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('75% of category budget'), findsOneWidget);
    expect(find.text('No budget set'), findsOneWidget);
    expect(
      find.byTooltip(
        'Health: spent KES 75 of KES 100 (75% of this category budget).',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('category-bar-track')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disclosure card expands and collapses', (tester) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: const Scaffold(body: V2ComponentGalleryPage()),
      ),
    );

    final disclosure = find.byKey(
      const ValueKey('disclosure-DisclosureCard (collapsed)'),
    );
    expect(
      tester.getSemantics(disclosure).flagsCollection.isExpanded,
      Tristate.isFalse,
    );
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(disclosure).flagsCollection.isExpanded,
      Tristate.isTrue,
    );
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(disclosure).flagsCollection.isExpanded,
      Tristate.isFalse,
    );
    semantics.dispose();
  });

  testWidgets('single-step setup does not show redundant step count', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: V2StepScaffold(
              title: 'Add a statement',
              stepNumber: 1,
              stepCount: 1,
              actions: [],
              child: Text('Choose a file'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Step 1 of 1'), findsNothing);
  });

  for (final width in [360.0, 840.0]) {
    testWidgets('responsive modal uses the matching surface at $width dp', (
      tester,
    ) async {
      tester.view
        ..physicalSize = Size(width, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: V2Theme.dark(),
          home: const Scaffold(body: V2ComponentGalleryPage()),
        ),
      );
      await tester.tap(find.text('Show modal'));
      await tester.pumpAndSettle();

      expect(find.text('Responsive modal'), findsOneWidget);
      expect(
        find.byType(BottomSheet),
        width < 840 ? findsOneWidget : findsNothing,
      );
      expect(find.byType(Dialog), width >= 840 ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}

void _noop() {}

double _contrastRatio(Color foreground, Color background) {
  final luminance = [
    foreground.computeLuminance(),
    background.computeLuminance(),
  ]..sort();
  return (luminance[1] + 0.05) / (luminance[0] + 0.05);
}
