import 'dart:ui' show Tristate;

import 'package:budget_audit/v2/design/gallery/v2_component_gallery.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

double _contrastRatio(Color foreground, Color background) {
  final luminance = [
    foreground.computeLuminance(),
    background.computeLuminance(),
  ]..sort();
  return (luminance[1] + 0.05) / (luminance[0] + 0.05);
}
