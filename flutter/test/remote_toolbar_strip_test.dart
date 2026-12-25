import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar_strip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget toolbar(double width) => MaterialApp(
        home: Material(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: RemoteToolbarStrip(
                handle:
                    const SizedBox(width: 90, child: Icon(Icons.expand_more)),
                actions: [
                  for (var i = 0; i < 10; i++)
                    SizedBox(
                      width: 36,
                      height: 44,
                      child: Center(child: Text('Action $i')),
                    ),
                ],
                more: const SizedBox(width: 36, child: Icon(Icons.more_horiz)),
                close: const SizedBox(width: 36, child: Icon(Icons.close)),
              ),
            ),
          ),
        ),
      );

  testWidgets('expanded controls form a single compact row', (tester) async {
    await tester.pumpWidget(toolbar(800));
    final strip = tester.getRect(find.byType(RemoteToolbarStrip));
    expect(strip.height, 44);
    expect(strip.width, lessThan(800));
    for (final control in [
      find.byIcon(Icons.expand_more),
      find.text('Action 0'),
      find.text('Action 9'),
      find.byIcon(Icons.more_horiz),
      find.byIcon(Icons.close),
    ]) {
      expect(tester.getCenter(control).dy, strip.center.dy);
    }
  });

  testWidgets('mouse drag scrolls actions without moving either end',
      (tester) async {
    await tester.pumpWidget(toolbar(300));
    final handle = find.byIcon(Icons.expand_more);
    final close = find.byIcon(Icons.close);
    final start = tester.getCenter(handle);
    final end = tester.getCenter(close);
    final more = find.byIcon(Icons.more_horiz);
    final overflow = tester.getCenter(more);
    expect(find.text('Action 9').hitTestable(), findsNothing);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(-300, 0),
        kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Action 9').hitTestable(), findsOneWidget);
    expect(tester.getCenter(handle), start);
    expect(tester.getCenter(close), end);
    expect(tester.getCenter(more), overflow);
  });

  testWidgets('compact mode fits all four core actions at 320 px',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 400);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: RemoteToolbarStrip(
            handle: const SizedBox(width: 76, child: Icon(Icons.fullscreen)),
            actions: [
              for (var i = 0; i < 4; i++)
                SizedBox(width: 32, height: 48, child: Text('$i'))
            ],
            more: const SizedBox(width: 32, child: Icon(Icons.more_horiz)),
            close: const SizedBox(width: 38, child: Icon(Icons.close)),
          ),
        ),
      ),
    ));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.maxScrollExtent, 0);
    expect(find.byIcon(Icons.more_horiz).hitTestable(), findsOneWidget);
    expect(find.byIcon(Icons.close).hitTestable(), findsOneWidget);
  });
}
