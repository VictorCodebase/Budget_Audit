import 'package:budget_audit/v2/app/v2_shell.dart';
import 'package:budget_audit/v2/design/tokens/v2_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('wide sidebar keeps labels visible and settings at the bottom', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: const V2Shell(
          location: '/home',
          child: Center(child: Text('Page content')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Budget Audit'), findsOneWidget);
    expect(find.text('(c) VictorCodebase'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('sidebar-icon-/home'))).right,
      lessThan(
        tester.getRect(find.byKey(const ValueKey('sidebar-label-/home'))).left,
      ),
    );
    expect(
      tester.getRect(find.text('Settings')).bottom,
      lessThan(tester.getRect(find.text('(c) VictorCodebase')).top),
    );
    expect(
      tester.widget<Text>(find.text('Budget Audit')).style?.color,
      V2Palette.light.textMuted,
    );
  });

  testWidgets('collapsed sidebar has click and hover expansion affordances', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: V2Theme.light(),
        home: const V2Shell(
          location: '/home',
          child: Center(child: Text('Page content')),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('sidebar-collapse')));
    await tester.pumpAndSettle();

    expect(find.text('Budget Audit'), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-expand-hint')), findsOneWidget);
    final logo = find.byKey(const ValueKey('sidebar-logo-expand'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(logo));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('sidebar-logo-expand-overlay')),
          )
          .opacity,
      1,
    );

    await tester.tap(find.byKey(const ValueKey('sidebar-expand-hint')));
    await tester.pumpAndSettle();
    expect(find.text('Budget Audit'), findsOneWidget);
  });
}
