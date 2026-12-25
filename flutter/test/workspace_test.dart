import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() {
  testWidgets('Remlay keeps its mark when the wordmark collapses',
      (tester) async {
    Widget brand(double width, double height) => MaterialApp(
          home: Center(
              child: WorkspaceBrand(
            layout: WorkspaceLayout(BoxConstraints.tight(Size(width, height))),
          )),
        );
    await tester.pumpWidget(brand(840, 560));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('Remlay'), findsOneWidget);
    expect(tester.getSize(find.byType(WorkspaceBrand)), const Size(220, 64));
    await tester.pumpWidget(brand(390, 360));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('Remlay'), findsNothing);
    expect(find.byTooltip('Remlay'), findsOneWidget);
    expect(tester.getSize(find.byType(WorkspaceBrand)), const Size(64, 48));
  });

  testWidgets('navigation stays usable as the sidebar collapses',
      (tester) async {
    var taps = 0;
    Widget rail(double width) {
      final layout = WorkspaceLayout(BoxConstraints.tightFor(width: width));
      return MaterialApp(
          home: Center(
              child: SizedBox(
        width: layout.railWidth,
        child: WorkspaceNavItem(
          label: 'Accessible devices',
          icon: Icons.devices_outlined,
          onTap: () => taps++,
        ),
      )));
    }

    await tester.pumpWidget(rail(1000));
    expect(find.text('Accessible devices'), findsOneWidget);
    await tester.pumpWidget(rail(390));
    expect(find.text('Accessible devices'), findsNothing);
    expect(find.byTooltip('Accessible devices'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.devices_outlined));
    expect(taps, 1);
  });

  Widget page(int number, {bool reduced = false}) => MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: WorkspaceTransition(
              selection: number, child: Text('Page $number')),
        ),
      );

  testWidgets(
      'quick switches show only the latest page and settle at full size',
      (tester) async {
    await tester.pumpWidget(page(1));
    await tester.pumpWidget(page(2));
    await tester.pump(const Duration(milliseconds: 50));
    final before = tester.getTopLeft(find.text('Page 2'));
    await tester.pumpWidget(page(3));
    expect(find.text('Page 2'), findsNothing);
    final current = find.text('Page 3');
    expect(tester.getTopLeft(current).dx, greaterThan(0));
    expect(tester.getTopLeft(current), before);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(current).dx, closeTo(0, 0.1));
    expect(tester.getTopLeft(current).dy, closeTo(0, 0.1));
  });

  testWidgets('reduced motion switches at full size immediately',
      (tester) async {
    await tester.pumpWidget(page(1, reduced: true));
    await tester.pumpWidget(page(2, reduced: true));
    expect(tester.getTopLeft(find.text('Page 2')), Offset.zero);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('ScalePopIn squashes in and respects reduced motion',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(child: ScalePopIn(child: SizedBox(width: 100, height: 40))),
    ));
    expect(find.byType(Transform), findsWidgets);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ScalePopIn(child: Text('Static')),
      ),
    ));
    expect(find.byType(FadeTransition), findsNothing);
    expect(find.text('Static'), findsOneWidget);
  });

  testWidgets('PressScale squashes on pointer down and rebounds on up',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Center(
        child: PressScale(
          pressedScaleX: 1.04,
          pressedScaleY: 0.9,
          child: SizedBox(width: 100, height: 40),
        ),
      ),
    ));
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(PressScale)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final squashed = tester.widget<Transform>(find.descendant(
      of: find.byType(PressScale),
      matching: find.byType(Transform),
    ));
    expect(squashed.transform.storage[0], closeTo(1.04, 0.01));
    expect(squashed.transform.storage[5], closeTo(0.9, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    final restored = tester.widget<Transform>(find.descendant(
      of: find.byType(PressScale),
      matching: find.byType(Transform),
    ));
    expect(restored.transform.storage[0], closeTo(1.0, 0.01));
    expect(restored.transform.storage[5], closeTo(1.0, 0.01));
  });

  testWidgets('WorkspaceSlidingPill springs to the newly selected slot',
      (tester) async {
    Widget rail(int selected) => MaterialApp(
          home: SizedBox(
            width: 240,
            child: WorkspaceSlidingPill(
              selectedIndex: selected,
              itemCount: 3,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(height: 44),
                  SizedBox(height: 44),
                  SizedBox(height: 44),
                ],
              ),
            ),
          ),
        );

    await tester.pumpWidget(rail(0));
    double pillDy() => tester
        .widget<Transform>(find.descendant(
          of: find.byType(WorkspaceSlidingPill),
          matching: find.byType(Transform),
        ))
        .transform
        .storage[13];
    expect(pillDy(), closeTo(0, 0.1));
    await tester.pumpWidget(rail(2));
    await tester.pump(const Duration(milliseconds: 80));
    expect(pillDy(), greaterThan(0));
    await tester.pumpAndSettle();
    expect(pillDy(), closeTo(88, 0.5));
  });
}
