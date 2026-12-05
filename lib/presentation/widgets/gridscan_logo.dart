import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Logo oficial de GridScan: cubo isométrico azul pizarra con núcleo
/// hexagonal sobre fondo azul marino redondeado.
///
/// Misma geometría que el ícono de la app (`tool/generate_launcher_icons.py`).
class GridScanLogo extends StatelessWidget {
  const GridScanLogo({super.key, this.size = 40, this.showBackground = true});

  final double size;

  /// Sin fondo se pinta solo el cubo (sobre superficies oscuras).
  final bool showBackground;

  static const navy = Color(0xFF0A1426);
  static const topFace = Color(0xFF8AB4D8);
  static const leftFace = Color(0xFF4E7FA8);
  static const rightFace = Color(0xFF2C5278);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Logo de GridScan',
      child: CustomPaint(
        size: Size.square(size),
        painter: GridScanLogoPainter(showBackground: showBackground),
      ),
    );
  }
}

class GridScanLogoPainter extends CustomPainter {
  const GridScanLogoPainter({this.showBackground = true});

  final bool showBackground;

  /// Radio del cubo y del núcleo respecto al lado del lienzo.
  static const double cubeScale = 0.34;
  static const double coreRatio = 0.36;
  static const double cornerScale = 0.22;

  static List<Offset> _hexagon(Offset c, double r) => [
        for (var k = 0; k < 6; k++)
          c + Offset.fromDirection((-90 + 60 * k) * math.pi / 180, r),
      ];

  static Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final c = size.center(Offset.zero);
    final fill = Paint()..isAntiAlias = true;

    if (showBackground) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: side, height: side),
          Radius.circular(side * cornerScale),
        ),
        fill..color = GridScanLogo.navy,
      );
    }

    final [t, ur, lr, b, ll, ul] = _hexagon(c, side * cubeScale);
    canvas.drawPath(_poly([t, ur, c, ul]), fill..color = GridScanLogo.topFace);
    canvas.drawPath(_poly([ul, c, b, ll]), fill..color = GridScanLogo.leftFace);
    canvas.drawPath(_poly([c, ur, lr, b]), fill..color = GridScanLogo.rightFace);
    canvas.drawPath(_poly(_hexagon(c, side * cubeScale * coreRatio)), fill..color = GridScanLogo.navy);
  }

  @override
  bool shouldRepaint(GridScanLogoPainter old) => old.showBackground != showBackground;
}
