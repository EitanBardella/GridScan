import 'package:material_ui/material_ui.dart';

/// Espaciados sobre el ritmo base de 4 px (DESIGN.md → "Layout & Spacing").
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  /// Margen exterior y gutter en ventanas compactas (< 600 dp).
  static const double margin = 16;
  static const double gutter = 16;

  /// Margen exterior en ventanas medianas / expandidas (>= 600 dp).
  static const double marginMedium = 24;

  static const double minTouchTarget = 48;
  static const double appBarHeight = 64;
  static const double bottomNavHeight = 64;
  static const double fabSize = 56;

  /// Miniatura de documento en listas (48 × 64).
  static const Size listThumbnail = Size(48, 64);
}

/// Radios de esquina (DESIGN.md → "Shapes").
abstract final class AppRadius {
  /// Miniaturas de página y badges.
  static const double sm = 4;

  /// Botones, inputs y chips.
  static const double md = 8;

  /// Contenedores de icono y botón del hero (rounded-xl en los HTML).
  static const double lg = 12;

  /// Tarjetas de documento, bottom sheets y FAB squircle.
  static const double xl = 16;

  static const double xxl = 24;
  static const double full = 9999;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius xxlAll = BorderRadius.all(Radius.circular(xxl));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(full));
}

/// Sombras ambientales tintadas en slate (DESIGN.md → "Elevation & Depth").
abstract final class AppShadows {
  /// Tarjetas elevadas y FAB: rgba(15,23,42,0.06), blur 12, y 4.
  static const List<BoxShadow> ambient = [
    BoxShadow(color: Color(0x0F0F172A), blurRadius: 12, offset: Offset(0, 4)),
  ];

  /// Tarjetas de documento en listas: rgba(15,23,42,0.05), blur 16, y 4.
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 4)),
  ];

  /// Barra de navegación inferior flotante: rgba(15,23,42,0.08), blur 20, y 4.
  static const List<BoxShadow> bottomNav = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 20, offset: Offset(0, 4)),
  ];

  /// Cabecera fija translúcida: rgba(0,0,0,0.04), blur 8, y 1.
  static const List<BoxShadow> header = [
    BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 1)),
  ];

  /// Resplandor azul de elementos primarios activos: rgba(37,99,235,0.35).
  static const List<BoxShadow> primaryGlow = [
    BoxShadow(color: Color(0x592563EB), blurRadius: 18, offset: Offset(0, 8)),
  ];

  /// Tarjeta hero: rgba(37,99,235,0.22), blur 36, y 12.
  static const List<BoxShadow> hero = [
    BoxShadow(color: Color(0x382563EB), blurRadius: 36, offset: Offset(0, 12)),
  ];
}

/// Duraciones de las micro-interacciones de los prototipos.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
}

/// Breakpoints de ventana adaptativa de Android.
abstract final class AppBreakpoints {
  static const double medium = 600;
  static const double expanded = 840;
}
