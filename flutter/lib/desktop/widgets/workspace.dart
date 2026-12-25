import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'home_colors.dart';

/// Shared geometry keeps the sidebar in place between Home and Settings.
class WorkspaceLayout {
  final BoxConstraints box;
  const WorkspaceLayout(this.box);

  bool get compact => box.maxWidth < 744;
  bool get short => box.maxHeight < 540;
  bool get dense => box.maxHeight < 410;
  double get headingTop => dense ? 6 : 12;
  double get headingHeight => (dense ? 42 : 52) + headingTop;
  double get railWidth => compact ? 64 : (box.maxWidth * .25).clamp(220, 256);
  double get inset => compact ? 14 : (box.maxWidth * .025).clamp(20, 32);
  double get top => dense ? 8 : (short ? 14 : inset);
}

/// Use the application mark even when there is no room for the wordmark.
class WorkspaceBrand extends StatelessWidget {
  const WorkspaceBrand({super.key, required this.layout});

  final WorkspaceLayout layout;

  @override
  Widget build(BuildContext context) {
    final size = layout.dense ? 24.0 : 28.0;
    final mark = SvgPicture.asset('assets/icon.svg', width: size, height: size);
    return SizedBox(
      width: layout.railWidth,
      height: layout.headingHeight,
      child: Padding(
        padding: EdgeInsets.only(top: layout.headingTop),
        child: layout.compact
            ? Tooltip(message: 'Remlay', child: Center(child: mark))
            : Padding(
                padding: const EdgeInsetsDirectional.only(start: 24, end: 12),
                child: Row(children: [
                  mark,
                  const SizedBox(width: 10),
                  Flexible(
                      child: Text('Remlay',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 20,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              color: HomeColors.of(context).text))),
                ]),
              ),
      ),
    );
  }
}

enum WorkspaceTransitionStyle {
  /// Sibling tabs arranged vertically: spring slide along Y + bloom + fade.
  verticalAxis,

  /// Hierarchical navigation (Home <-> Settings): spring depth scale + fade.
  depth,
}

/// Animate the incoming surface only. Retaining an outgoing peer list would
/// leave two sets of visibility callbacks and selection listeners active.
class WorkspaceTransition extends StatefulWidget {
  final Object selection;
  final int? order;
  final WorkspaceTransitionStyle style;
  final double offset;
  final Widget child;

  const WorkspaceTransition({
    super.key,
    required this.selection,
    this.order,
    this.style = WorkspaceTransitionStyle.verticalAxis,
    this.offset = 16.0,
    required this.child,
  });

  @override
  State<WorkspaceTransition> createState() => _WorkspaceTransitionState();
}

class _WorkspaceTransitionState extends State<WorkspaceTransition>
    with SingleTickerProviderStateMixin {
  static final _verticalSpring = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 380.0,
    ratio: 0.86,
  );
  static final _depthEnterSpring = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 350.0,
    ratio: 0.88,
  );
  static final _depthExitSpring = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 360.0,
    ratio: 0.88,
  );
  static const _springTolerance = Tolerance(distance: 0.005, velocity: 0.02);

  late final _controller = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );
  int _direction = 1;

  int _resolveDirection(WorkspaceTransition oldWidget) {
    final prev = oldWidget.order;
    final next = widget.order;
    if (prev != null && next != null && prev != next) {
      return next > prev ? 1 : -1;
    }
    if (oldWidget.selection is int && widget.selection is int) {
      final prevInt = oldWidget.selection as int;
      final nextInt = widget.selection as int;
      if (prevInt != nextInt) return nextInt > prevInt ? 1 : -1;
    }
    return 1;
  }

  @override
  void didUpdateWidget(WorkspaceTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selection != oldWidget.selection) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else if (!_controller.isAnimating) {
        // A fast second selection inherits the current in-flight spring
        // instead of snapping the surface back to its starting offset.
        _direction = _resolveDirection(oldWidget);
        final spring = widget.style == WorkspaceTransitionStyle.depth
            ? (_direction >= 0 ? _depthEnterSpring : _depthExitSpring)
            : _verticalSpring;
        _controller.animateWith(SpringSimulation(
          spring,
          0.0,
          1.0,
          0.0,
          tolerance: _springTolerance,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = RepaintBoundary(child: widget.child);
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, inner) {
        final t = _controller.value;
        final double scale;
        final double dy;
        final Alignment alignment;
        if (widget.style == WorkspaceTransitionStyle.depth) {
          final startScale = _direction >= 0 ? 0.97 : 1.025;
          scale = startScale + (1.0 - startScale) * t;
          dy = 0.0;
          alignment = Alignment.center;
        } else {
          scale = 0.988 + 0.012 * t;
          dy = _direction * widget.offset * (1.0 - t);
          alignment = Alignment.topCenter;
        }
        final matrix = Matrix4.identity()
          ..translate(0.0, dy)
          ..scale(scale, scale, 1.0);
        return Transform(
          alignment: alignment,
          transform: matrix,
          child: inner,
        );
      },
      child: child,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// Scales and fades a floating surface (dropdowns, menus, popovers) in on mount
/// with a subtle squash-and-stretch unfold.
class ScalePopIn extends StatefulWidget {
  final Widget child;
  final Alignment alignment;
  final double beginScaleX;
  final double beginScaleY;
  final Duration duration;

  const ScalePopIn({
    super.key,
    required this.child,
    this.alignment = Alignment.topLeft,
    this.beginScaleX = 0.95,
    this.beginScaleY = 0.86,
    this.duration = const Duration(milliseconds: 180),
  });

  @override
  State<ScalePopIn> createState() => _ScalePopInState();
}

class _ScalePopInState extends State<ScalePopIn>
    with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(vsync: this, duration: widget.duration);
  late final _fade =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final _spring =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack);
  late final _scaleX =
      Tween<double>(begin: widget.beginScaleX, end: 1.0).animate(_spring);
  late final _scaleY =
      Tween<double>(begin: widget.beginScaleY, end: 1.0).animate(_spring);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    _spring.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return FadeTransition(
      opacity: _fade,
      child: AnimatedBuilder(
        animation: _spring,
        builder: (context, child) => Transform(
          alignment: widget.alignment,
          transform:
              Matrix4.diagonal3Values(_scaleX.value, _scaleY.value, 1.0),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Tactile hover and squash-on-press feedback that does not intercept gestures.
class PressScale extends StatefulWidget {
  final Widget child;
  final double hoverScale;
  final double pressedScaleX;
  final double pressedScaleY;
  final Duration pressDuration;
  final Duration releaseDuration;
  final bool enabled;

  const PressScale({
    super.key,
    required this.child,
    this.hoverScale = 1.0,
    this.pressedScaleX = 1.025,
    this.pressedScaleY = 0.93,
    this.pressDuration = const Duration(milliseconds: 90),
    this.releaseDuration = const Duration(milliseconds: 240),
    this.enabled = true,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.pressDuration,
    value: 1,
  );
  late final _curved =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  Tween<double> _xTween = Tween<double>(begin: 1.0, end: 1.0);
  Tween<double> _yTween = Tween<double>(begin: 1.0, end: 1.0);

  double get _currentX => _xTween.evaluate(_curved);
  double get _currentY => _yTween.evaluate(_curved);

  void _updateTarget({required bool pressing}) {
    final tx = _pressed
        ? widget.pressedScaleX
        : (_hovered ? widget.hoverScale : 1.0);
    final ty = _pressed
        ? widget.pressedScaleY
        : (_hovered ? widget.hoverScale : 1.0);
    _xTween = Tween<double>(begin: _currentX, end: tx);
    _yTween = Tween<double>(begin: _currentY, end: ty);
    _controller.duration =
        pressing ? widget.pressDuration : widget.releaseDuration;
    _curved.curve = pressing ? Curves.easeOutCubic : Curves.easeOutBack;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return MouseRegion(
      opaque: false,
      onEnter: (_) {
        _hovered = true;
        if (!_pressed) _updateTarget(pressing: false);
      },
      onExit: (_) {
        final wasPressed = _pressed;
        _hovered = false;
        _pressed = false;
        _updateTarget(pressing: false);
        if (wasPressed) return;
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          _pressed = true;
          _updateTarget(pressing: true);
        },
        onPointerUp: (_) {
          _pressed = false;
          _updateTarget(pressing: false);
        },
        onPointerCancel: (_) {
          _pressed = false;
          _updateTarget(pressing: false);
        },
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(_currentX, _currentY, 1.0),
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// macOS/iOS-style spring-driven selection pill that slides behind vertical
/// [WorkspaceNavItem] slots and preserves velocity across rapid taps.
class WorkspaceSlidingPill extends StatefulWidget {
  final int selectedIndex;
  final int itemCount;
  final Widget child;

  const WorkspaceSlidingPill({
    super.key,
    required this.selectedIndex,
    required this.itemCount,
    required this.child,
  });

  @override
  State<WorkspaceSlidingPill> createState() => _WorkspaceSlidingPillState();
}

class _WorkspaceSlidingPillState extends State<WorkspaceSlidingPill>
    with SingleTickerProviderStateMixin {
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 420.0,
    ratio: 0.82,
  );
  static const _tolerance = Tolerance(distance: 0.004, velocity: 0.02);

  late final _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );

  @override
  void didUpdateWidget(WorkspaceSlidingPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      final target = widget.selectedIndex.toDouble();
      if (widget.selectedIndex < 0 ||
          oldWidget.selectedIndex < 0 ||
          MediaQuery.disableAnimationsOf(context)) {
        _controller.value = target;
      } else {
        _controller.animateWith(
          SpringSimulation(
            _spring,
            _controller.value,
            target,
            _controller.velocity,
            tolerance: _tolerance,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid =
        widget.selectedIndex >= 0 && widget.selectedIndex < widget.itemCount;
    final colors = HomeColors.of(context);
    final itemH = WorkspaceNavItem.itemHeight(context);
    final slotH = WorkspaceNavItem.slotHeight(context);
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth < 100;
      final horizontal = compact ? 8.0 : 12.0;
      final pill = RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: colors.selection,
          ),
        ),
      );
      return Stack(
        children: [
          if (valid)
            Positioned(
              top: WorkspaceNavItem.itemVerticalMargin,
              left: horizontal,
              right: horizontal,
              height: itemH,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final dy = _controller.value * slotH;
                    final stretch = 1.0 +
                        (_controller.velocity.abs() * 0.006).clamp(0.0, 0.05);
                    final sx = 1.0 / (1.0 + (stretch - 1.0) * 0.4);
                    final matrix = Matrix4.identity()
                      ..translate(0.0, dy)
                      ..scale(sx, stretch, 1.0);
                    return Transform(
                      alignment: Alignment.center,
                      transform: matrix,
                      child: child,
                    );
                  },
                  child: pill,
                ),
              ),
            ),
          widget.child,
        ],
      );
    });
  }
}

class WorkspaceNavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool drawSelectionBackground;
  final VoidCallback? onTap;

  static const double itemVerticalMargin = 2.0;
  static double itemHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 440 ? 34 : 40;
  static double slotHeight(BuildContext context) =>
      itemHeight(context) + itemVerticalMargin * 2;

  const WorkspaceNavItem({
    super.key,
    required this.label,
    required this.icon,
    this.selected = false,
    this.drawSelectionBackground = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = HomeColors.of(context);
    final foreground = selected ? colors.text : colors.muted;
    final radius = BorderRadius.circular(24);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth < 100;
      return Semantics(
        selected: selected,
        child: Tooltip(
          message: label,
          waitDuration: Duration(milliseconds: compact ? 250 : 800),
          child: PressScale(
            enabled: onTap != null,
            hoverScale: 1.015,
            pressedScaleX: 1.025,
            pressedScaleY: 0.93,
            child: Container(
              margin: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 12, vertical: itemVerticalMargin),
              height: itemHeight(context),
              child: drawSelectionBackground
                  ? AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        color: selected ? colors.selection : colors.sidebar,
                      ),
                      child: _buildItemContent(
                          compact, radius, duration, colors, foreground),
                    )
                  : _buildItemContent(
                      compact, radius, duration, colors, foreground),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildItemContent(bool compact, BorderRadius radius, Duration duration,
      HomeColors colors, Color foreground) {
    return Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          hoverColor: colors.pill,
          onTap: onTap,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (!compact) const SizedBox(width: 12),
            AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: duration,
              curve: Curves.easeOutCubic,
              child: Icon(icon, size: 19, color: foreground),
            ),
            if (!compact) ...[
              const SizedBox(width: 11),
              Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: foreground,
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500))),
              const SizedBox(width: 10),
            ],
          ]),
        ));
  }
}
