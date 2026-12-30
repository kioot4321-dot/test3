import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

class SignaturePadController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];

  bool get hasStroke => _strokes.any((s) => s.isNotEmpty);
  List<List<Offset>> get strokes => _strokes;

  void startStroke(Offset pt) {
    _strokes.add([pt]);
    notifyListeners();
  }

  void appendPoint(Offset pt) {
    if (_strokes.isEmpty) {
      _strokes.add([pt]);
    } else {
      _strokes.last.add(pt);
    }
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  /// Exports signature strokes as "data:image/png;base64,..." (560x220 PNG)
  Future<String> toPngDataUrl({
    required Size canvasSize,
    int outWidth = 560,
    int outHeight = 220,
  }) async {
    if (!hasStroke || canvasSize.width <= 0 || canvasSize.height <= 0) {
      return '';
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, outWidth.toDouble(), outHeight.toDouble()),
    );

    final scaleX = outWidth / canvasSize.width;
    final scaleY = outHeight / canvasSize.height;

    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 3.2 * ((scaleX + scaleY) / 2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    for (final stroke in _strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        final p = Offset(stroke.first.dx * scaleX, stroke.first.dy * scaleY);
        canvas.drawCircle(p, paint.strokeWidth / 2, dotPaint);
      } else {
        final path = Path()
          ..moveTo(stroke.first.dx * scaleX, stroke.first.dy * scaleY);
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx * scaleX, stroke[i].dy * scaleY);
        }
        canvas.drawPath(path, paint);
      }
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(outWidth, outHeight);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) return '';

    final encoded = base64Encode(byteData.buffer.asUint8List());
    return 'data:image/png;base64,$encoded';
  }
}

class SignaturePadWidget extends StatefulWidget {
  final SignaturePadController controller;
  final double height;
  final ValueChanged<Size>? onSizeMeasured;

  const SignaturePadWidget({
    super.key,
    required this.controller,
    this.height = 168,
    this.onSizeMeasured,
  });

  @override
  State<SignaturePadWidget> createState() => _SignaturePadWidgetState();
}

class _SignaturePadWidgetState extends State<SignaturePadWidget> {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, widget.height);
        widget.onSizeMeasured?.call(size);

        return Container(
          width: double.infinity,
          height: widget.height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              return Stack(
                children: [
                  if (!widget.controller.hasStroke)
                    const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.draw_outlined,
                            color: Color(0xFF94A3B8),
                            size: 26,
                          ),
                          SizedBox(height: 6),
                          Text(
                            '이곳에 손가락 또는 펜으로 서명하세요',
                            style: TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  GestureDetector(
                    onPanStart: (details) {
                      widget.controller.startStroke(details.localPosition);
                    },
                    onPanUpdate: (details) {
                      final box = context.findRenderObject() as RenderBox?;
                      if (box == null) return;
                      final pt = details.localPosition;
                      if (pt.dx >= 0 &&
                          pt.dy >= 0 &&
                          pt.dx <= box.size.width &&
                          pt.dy <= box.size.height) {
                        widget.controller.appendPoint(pt);
                      }
                    },
                    child: CustomPaint(
                      size: size,
                      painter: _SignaturePainter(widget.controller.strokes),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.8, dotPaint);
      } else {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
