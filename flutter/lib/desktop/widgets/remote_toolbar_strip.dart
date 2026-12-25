import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

/// Keep window controls, overflow and disconnect reachable even if the monitor
/// list is wider than the remote viewport. The surface never samples the video.
class RemoteToolbarStrip extends StatelessWidget {
  final Axis axis;
  final Widget handle;
  final List<Widget> actions;
  final Widget? more;
  final Widget close;

  const RemoteToolbarStrip({
    super.key,
    this.axis = Axis.horizontal,
    required this.handle,
    required this.actions,
    this.more,
    required this.close,
  });

  // Four core actions plus overflow and the window controls fit in 320 px.
  static bool compactOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 380;

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    final horizontal = axis == Axis.horizontal;
    final divider = SizedBox(
      width: horizontal ? 10 : 20,
      height: horizontal ? 20 : 10,
      child: Center(
        child: Container(
          width: horizontal ? 1 : 20,
          height: horizontal ? 20 : 1,
          color: Colors.white24,
        ),
      ),
    );
    return Material(
      color: const Color(0xFF262629),
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black54,
      elevation: 5,
      shape: const StadiumBorder(side: BorderSide(color: Colors.white12)),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: horizontal ? 8 : 0,
          vertical: horizontal ? 0 : 8,
        ),
        child: Flex(
          direction: axis,
          mainAxisSize: MainAxisSize.min,
          children: [
            handle,
            divider,
            Flexible(
              child: ScrollConfiguration(
                behavior: behavior.copyWith(
                  scrollbars: false,
                  dragDevices: {
                    ...behavior.dragDevices,
                    PointerDeviceKind.mouse
                  },
                ),
                child: SingleChildScrollView(
                  primary: false,
                  scrollDirection: axis,
                  child: Flex(
                    direction: axis,
                    mainAxisSize: MainAxisSize.min,
                    children: actions,
                  ),
                ),
              ),
            ),
            if (more != null) more!,
            if (!horizontal || !compactOf(context)) divider,
            close,
          ],
        ),
      ),
    );
  }
}
