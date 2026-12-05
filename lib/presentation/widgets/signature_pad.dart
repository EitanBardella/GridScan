import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Trazo de la firma: puntos en coordenadas lógicas del lienzo.
class SignatureStroke {
  SignatureStroke(this.color, this.width);

  final Color color;
  final double width;
  final List<Offset> points = [];
}

/// Estado del lienzo de firma (trazos, color de tinta y exportación).
class SignatureController extends ChangeNotifier {
  SignatureController({Color color = const Color(0xFF111827), this.strokeWidth = 3.2}) : _color = color;

  final List<SignatureStroke> _strokes = [];
  Color _color;
  final double strokeWidth;

  List<SignatureStroke> get strokes => List.unmodifiable(_strokes);
  Color get color => _color;
  bool get isEmpty => _strokes.every((s) => s.points.isEmpty);

  /// Cambia la tinta de toda la firma (es una sola rúbrica).
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    final old = [..._strokes];
    _strokes
      ..clear()
      ..addAll(old.map((s) => SignatureStroke(value, s.width)..points.addAll(s.points)));
    notifyListeners();
  }

  void begin(Offset p) {
    _strokes.add(SignatureStroke(_color, strokeWidth)..points.add(p));
    notifyListeners();
  }

  void extend(Offset p) {
    if (_strokes.isEmpty) return begin(p);
    final pts = _strokes.last.points;
    // Ignora micro-movimientos para que la curva quede suave.
    if (pts.isNotEmpty && (pts.last - p).distance < 1.2) return;
    pts.add(p);
    notifyListeners();
  }

  void undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    notifyListeners();
  }

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  /// Exporta un PNG con fondo transparente recortado al contorno de la firma
  /// (más un margen) a [pixelRatio]× la resolución lógica.
  Future<Uint8List?> toPng({double pixelRatio = 3}) async {
    if (isEmpty) return null;
    var bounds = Rect.zero;
    var first = true;
    for (final s in _strokes) {
      for (final p in s.points) {
        final r = Rect.fromCircle(center: p, radius: s.width);
        bounds = first ? r : bounds.expandToInclude(r);
        first = false;
      }
    }
    bounds = bounds.inflate(8);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(pixelRatio)
      ..translate(-bounds.left, -bounds.top);
    SignaturePainter.paintStrokes(canvas, _strokes);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, (bounds.width * pixelRatio).ceil()),
      math.max(1, (bounds.height * pixelRatio).ceil()),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data?.buffer.asUint8List();
  }
}

/// Lienzo táctil de firma.
class SignaturePad extends StatelessWidget {
  const SignaturePad({super.key, required this.controller});

  final SignatureController controller;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Lienzo de firma',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) => controller.begin(d.localPosition),
        onPanUpdate: (d) => controller.extend(d.localPosition),
        child: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => CustomPaint(
            painter: SignaturePainter(controller.strokes),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class SignaturePainter extends CustomPainter {
  SignaturePainter(this.strokes);

  final List<SignatureStroke> strokes;

  /// Curvas cuadráticas por los puntos medios: trazo continuo y suave.
  static void paintStrokes(Canvas canvas, List<SignatureStroke> strokes) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;
      final pts = s.points;
      if (pts.isEmpty) continue;
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, s.width / 2, paint..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length - 1; i++) {
        final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
        path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(pts.last.dx, pts.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) => paintStrokes(canvas, strokes);

  @override
  bool shouldRepaint(SignaturePainter old) => true;
}
