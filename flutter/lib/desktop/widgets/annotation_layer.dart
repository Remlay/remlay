import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Local-only screen annotation for a remote session.
///
/// Strokes are drawn on a transparent layer above the remote image and are
/// never sent to the peer. They are meant for presentations, tutorials and
/// pointing at things during screen sharing / recording.
enum AnnotationTool { pen, highlighter, arrow, rectangle, laser }

class AnnotationStroke {
  final AnnotationTool tool;
  final Color color;
  final double width;
  final List<Offset> points;
  final DateTime createdAt = DateTime.now();
  DateTime lastUpdate = DateTime.now();

  AnnotationStroke({
    required this.tool,
    required this.color,
    required this.width,
    required Offset start,
  }) : points = [start];
}

class AnnotationModel extends ChangeNotifier {
  static final Map<String, AnnotationModel> _models = {};

  static AnnotationModel of(String id) =>
      _models.putIfAbsent(id, () => AnnotationModel());

  static void remove(String id) => _models.remove(id)?.dispose();

  static const List<Color> palette = [
    Color(0xFFFF3B30),
    Color(0xFFFFCC00),
    Color(0xFF34C759),
    Color(0xFF0A84FF),
    Color(0xFFFFFFFF),
    Color(0xFF000000),
  ];
  static const List<double> widths = [2, 4, 8];
  static const Duration laserLifetime = Duration(milliseconds: 1500);

  bool enabled = false;
  AnnotationTool tool = AnnotationTool.pen;
  Color color = palette.first;
  double width = widths[1];

  final List<AnnotationStroke> strokes = [];
  final List<AnnotationStroke> _undone = [];
  AnnotationStroke? _current;
  Timer? _laserTimer;
  bool _disposed = false;

  bool get canUndo => strokes.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  void toggle() {
    enabled = !enabled;
    notifyListeners();
  }

  void setTool(AnnotationTool t) {
    tool = t;
    notifyListeners();
  }

  void setColor(Color c) {
    color = c;
    notifyListeners();
  }

  void setWidth(double w) {
    width = w;
    notifyListeners();
  }

  void start(Offset p) {
    final s = AnnotationStroke(
      tool: tool,
      color: color,
      width: width,
      start: p,
    );
    _current = s;
    strokes.add(s);
    _undone.clear();
    notifyListeners();
  }

  void update(Offset p) {
    final s = _current;
    if (s == null) return;
    if (s.tool == AnnotationTool.arrow || s.tool == AnnotationTool.rectangle) {
      // Only the start and the current end point matter.
      if (s.points.length == 1) {
        s.points.add(p);
      } else {
        s.points[1] = p;
      }
    } else {
      s.points.add(p);
    }
    s.lastUpdate = DateTime.now();
    notifyListeners();
  }

  void end() {
    final s = _current;
    _current = null;
    if (s != null) {
      s.lastUpdate = DateTime.now();
      if (s.tool == AnnotationTool.laser) _ensureLaserTimer();
    }
    notifyListeners();
  }

  void undo() {
    if (strokes.isEmpty) return;
    _undone.add(strokes.removeLast());
    notifyListeners();
  }

  void redo() {
    if (_undone.isEmpty) return;
    strokes.add(_undone.removeLast());
    notifyListeners();
  }

  void clear() {
    strokes.clear();
    _undone.clear();
    _current = null;
    notifyListeners();
  }

  /// Opacity of a stroke, laser strokes fade out after they are released.
  double opacityOf(AnnotationStroke s) {
    if (s.tool != AnnotationTool.laser || identical(s, _current)) return 1.0;
    final age = DateTime.now().difference(s.lastUpdate);
    final t = age.inMilliseconds / laserLifetime.inMilliseconds;
    return (1.0 - t).clamp(0.0, 1.0);
  }

  void _ensureLaserTimer() {
    _laserTimer ??= Timer.periodic(const Duration(milliseconds: 40), (_) {
      if (_disposed) return;
      final now = DateTime.now();
      strokes.removeWhere((s) =>
          s.tool == AnnotationTool.laser &&
          !identical(s, _current) &&
          now.difference(s.lastUpdate) > laserLifetime);
      final hasLaser = strokes.any((s) => s.tool == AnnotationTool.laser);
      if (!hasLaser) {
        _laserTimer?.cancel();
        _laserTimer = null;
      }
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _laserTimer?.cancel();
    _laserTimer = null;
    super.dispose();
  }
}

class _AnnotationPainter extends CustomPainter {
  final AnnotationModel model;

  _AnnotationPainter(this.model) : super(repaint: model);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in model.strokes) {
      final opacity = model.opacityOf(s);
      if (opacity <= 0 || s.points.isEmpty) continue;
      final paint = Paint()
        ..color = s.color.withOpacity(
            (s.tool == AnnotationTool.highlighter ? 0.35 : 1.0) * opacity)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth =
            s.tool == AnnotationTool.highlighter ? s.width * 4 : s.width;
      if (s.tool == AnnotationTool.laser) {
        paint.strokeWidth = math.max(s.width, 4);
        paint.maskFilter = const MaskFilter.blur(BlurStyle.solid, 2);
      }
      switch (s.tool) {
        case AnnotationTool.pen:
        case AnnotationTool.highlighter:
        case AnnotationTool.laser:
          _drawFreehand(canvas, s, paint);
          break;
        case AnnotationTool.rectangle:
          if (s.points.length > 1) {
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromPoints(s.points.first, s.points.last),
                    const Radius.circular(4)),
                paint);
          }
          break;
        case AnnotationTool.arrow:
          if (s.points.length > 1) {
            _drawArrow(canvas, s.points.first, s.points.last, paint, s.width);
          }
          break;
      }
    }
  }

  void _drawFreehand(Canvas canvas, AnnotationStroke s, Paint paint) {
    if (s.points.length == 1) {
      canvas.drawCircle(
          s.points.first,
          paint.strokeWidth / 2,
          Paint()
            ..color = paint.color
            ..style = PaintingStyle.fill);
      return;
    }
    final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
    for (var i = 1; i < s.points.length - 1; i++) {
      final mid = (s.points[i] + s.points[i + 1]) / 2;
      path.quadraticBezierTo(
          s.points[i].dx, s.points[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(s.points.last.dx, s.points.last.dy);
    canvas.drawPath(path, paint);
  }

  void _drawArrow(
      Canvas canvas, Offset from, Offset to, Paint paint, double width) {
    canvas.drawLine(from, to, paint);
    final delta = to - from;
    if (delta.distance < 1) return;
    final angle = math.atan2(delta.dy, delta.dx);
    final head = 10.0 + width * 2;
    for (final side in [-1, 1]) {
      final a = angle + math.pi - side * math.pi / 7;
      canvas.drawLine(
          to, to + Offset(math.cos(a), math.sin(a)) * head, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AnnotationPainter oldDelegate) => true;
}

/// Overlay to place above the remote image (and below the session toolbar).
/// Must be a direct child of a [Stack].
class AnnotationLayer extends StatelessWidget {
  final AnnotationModel model;
  const AnnotationLayer({Key? key, required this.model}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: model,
        builder: (context, _) {
          if (!model.enabled && model.strokes.isEmpty) {
            return const SizedBox.shrink();
          }
          final canvas = CustomPaint(
            painter: _AnnotationPainter(model),
            size: Size.infinite,
          );
          return Stack(
            children: [
              Positioned.fill(
                child: model.enabled
                    ? MouseRegion(
                        cursor: SystemMouseCursors.precise,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (d) => model.start(d.localPosition),
                          onPanUpdate: (d) => model.update(d.localPosition),
                          onPanEnd: (_) => model.end(),
                          onPanCancel: () => model.end(),
                          child: canvas,
                        ),
                      )
                    : IgnorePointer(child: canvas),
              ),
              if (model.enabled)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    // Keep drawing tools above the single-row session bar.
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 66),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: _AnnotationPalette(model: model),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AnnotationPalette extends StatelessWidget {
  final AnnotationModel model;
  const _AnnotationPalette({Key? key, required this.model}) : super(key: key);

  static const _tools = <AnnotationTool, (IconData, String)>{
    AnnotationTool.pen: (Icons.edit, 'Pen'),
    AnnotationTool.highlighter: (Icons.border_color, 'Highlighter'),
    AnnotationTool.arrow: (Icons.north_east, 'Arrow'),
    AnnotationTool.rectangle: (Icons.crop_square, 'Rectangle'),
    AnnotationTool.laser: (Icons.adjust, 'Laser pointer'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : Colors.black;
    final bg = isDark ? const Color(0xFF111111) : Colors.white;
    final border = isDark ? Colors.white24 : Colors.black26;

    Widget divider() => Container(
          width: 1,
          height: 22,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          color: border,
        );

    Widget iconBtn(IconData icon, String tip, VoidCallback? onTap,
        {bool selected = false}) {
      final enabled = onTap != null;
      return Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: selected ? fg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon,
                size: 18,
                color: selected
                    ? bg
                    : fg.withOpacity(enabled ? 0.85 : 0.25)),
          ),
        ),
      );
    }

    Widget colorDot(Color c) {
      final selected = model.color == c;
      return Tooltip(
        message: '',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => model.setColor(c),
          child: Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: c,
              shape: BoxShape.circle,
              border: Border.all(
                  color: selected ? fg : border, width: selected ? 2 : 1),
            ),
          ),
        ),
      );
    }

    Widget widthDot(double w) {
      final selected = model.width == w;
      return InkWell(
        customBorder: const CircleBorder(),
        onTap: () => model.setWidth(w),
        child: Container(
          width: 26,
          height: 32,
          alignment: Alignment.center,
          child: Container(
            width: w + 4,
            height: w + 4,
            decoration: BoxDecoration(
              color: selected ? fg : fg.withOpacity(0.35),
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }

    return Material(
      color: bg,
      elevation: 8,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in _tools.entries)
              iconBtn(e.value.$1, e.value.$2, () => model.setTool(e.key),
                  selected: model.tool == e.key),
            divider(),
            for (final c in AnnotationModel.palette) colorDot(c),
            divider(),
            for (final w in AnnotationModel.widths) widthDot(w),
            divider(),
            iconBtn(Icons.undo, 'Undo', model.canUndo ? model.undo : null),
            iconBtn(Icons.redo, 'Redo', model.canRedo ? model.redo : null),
            iconBtn(Icons.delete_outline, 'Clear all',
                model.canUndo ? model.clear : null),
            divider(),
            iconBtn(Icons.close, 'Exit annotation', model.toggle),
          ],
        ),
      ),
    );
  }
}
