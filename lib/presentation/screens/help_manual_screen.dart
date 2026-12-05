import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Sección del manual: título, resumen y pasos.
class HelpSection {
  const HelpSection({required this.icon, required this.title, required this.summary, required this.items});

  final IconData icon;
  final String title;
  final String summary;

  /// (subtítulo, explicación)
  final List<(String, String)> items;
}

/// Contenido del manual de uso (Ajustes → Ayuda y Manual de Uso).
const List<HelpSection> helpSections = [
  HelpSection(
    icon: Symbols.document_scanner,
    title: 'Escaneo y modos',
    summary: 'Digitaliza papeles con detección automática de bordes.',
    items: [
      (
        'Empezar',
        'Pulsa el botón de cámara en Inicio. GridScan abre el escáner del sistema, que detecta los bordes y endereza la hoja.',
      ),
      ('Documento', 'Hasta 20 páginas seguidas en un mismo documento. Ideal para contratos, facturas o formularios.'),
      ('DNI / Tarjeta', 'Escanea anverso y reverso: ambas caras quedan en una sola hoja A4, lista para trámites.'),
      ('Libro', 'Hasta 40 páginas para apuntes y libros; pasa las hojas y sigue capturando.'),
      ('Lote', 'Hasta 50 páginas de una vez para digitalizar montones de papeles.'),
      (
        'Importar',
        'Desde la cámara también puedes importar fotos de la galería; cada imagen se convierte en una página.',
      ),
    ],
  ),
  HelpSection(
    icon: Symbols.tune,
    title: 'Edición, censura y relleno rápido',
    summary: 'Mejora cada página sin perder nunca el original.',
    items: [
      (
        'Filtros',
        'En el editor de página elige Original, Magic Color, Mejorado HD, Escala de grises o Blanco y negro. El original se conserva siempre.',
      ),
      (
        'Recortar y girar',
        'Ajusta las esquinas manualmente o gira la página; puedes restablecer el recorte cuando quieras.',
      ),
      ('Brillo y contraste', 'Dos deslizadores con vista previa en vivo para rescatar fotos oscuras o lavadas.'),
      (
        'Censurar',
        'Dibuja rectángulos negros sobre datos sensibles (DNI, cuentas, firmas). La censura es irreversible: el dato desaparece de la imagen.',
      ),
      (
        'Relleno rápido',
        'Guarda tus datos en Ajustes → "Mis datos para rellenar" y, con "Rellenar" en el editor, estámpalos sobre formularios escaneados con un toque.',
      ),
      ('Firmar', 'Dibuja tu firma (o reutiliza una guardada), colócala arrastrando y ajusta su tamaño.'),
    ],
  ),
  HelpSection(
    icon: Symbols.text_fields,
    title: 'OCR y Smart Actions',
    summary: 'Convierte la imagen en texto que puedes copiar y buscar.',
    items: [
      (
        'Extraer texto',
        'Usa "OCR" en una página o la herramienta "Extraer Texto (OCR)". El reconocimiento se hace en el teléfono, sin internet.',
      ),
      (
        'PDF buscable',
        'Las páginas con OCR se exportan con una capa de texto invisible: en cualquier lector podrás seleccionar y buscar palabras.',
      ),
      (
        'Smart Actions',
        'GridScan detecta emails, teléfonos, enlaces, CBU/alias y fechas de vencimiento en el texto y ofrece acciones directas: escribir, abrir WhatsApp, copiar o abrir la web.',
      ),
      ('Buscar', 'El buscador de Archivos también encuentra documentos por el texto reconocido.'),
    ],
  ),
  HelpSection(
    icon: Symbols.chrome_reader_mode,
    title: 'Lector PDF, Modo Lectura y Markdown',
    summary: 'Lee cualquier PDF cómodamente en el móvil.',
    items: [
      (
        'Lectura vertical u horizontal',
        'Por defecto las páginas se desplazan en vertical; el botón de la barra superior alterna con la lectura horizontal (una página por pantalla). El indicador X / N muestra dónde estás: tócalo para ir a una página.',
      ),
      (
        'Zoom y miniaturas',
        'Pellizca o toca dos veces para ampliar. El botón ☰ abre las miniaturas de todas las páginas.',
      ),
      (
        'Modo Lectura (Reflow)',
        'El botón de libro abierto extrae el texto de la página y lo adapta al ancho de la pantalla, sin scroll horizontal. Usa A- y A+ para cambiar el tamaño de letra y las flechas para pasar de página.',
      ),
      ('PDF escaneado', 'Si la página es una imagen sin texto, el Modo Lectura ofrece "Extraer texto con OCR".'),
      (
        'Subrayar',
        'En el Modo Lectura mantén pulsado para seleccionar texto y elige "Subrayar" o "Subrayar con nota". Los subrayados se guardan en el teléfono y aparecen bajo el texto de cada página.',
      ),
      (
        'Exportar a Markdown',
        'Menú ⋮ → "Exportar subrayados (.md)" genera un archivo Markdown con el título del PDF y un apartado por página, listo para Obsidian, Notion o cualquier editor.',
      ),
    ],
  ),
  HelpSection(
    icon: Symbols.picture_as_pdf,
    title: 'Herramientas PDF',
    summary: 'Todo lo necesario para trabajar con PDFs, sin conexión.',
    items: [
      ('Unir y dividir', 'Combina varios PDFs en uno o extrae páginas e intervalos (por ejemplo 1-3, 5).'),
      ('Reordenar', 'Mueve, gira o elimina páginas de un PDF.'),
      ('Comprimir', 'Elige un nivel de calidad o un peso máximo en MB para enviar por email o subir a trámites.'),
      (
        'Proteger',
        'Cifra el PDF con contraseña (AES-256). Las páginas se reconstruyen como imágenes nítidas conservando el texto buscable.',
      ),
      ('Firmar', 'Estampa tu firma en cualquier página de un PDF existente.'),
      ('Convertir', 'PDF a JPG (una imagen por página) e Imagen a PDF desde la galería.'),
    ],
  ),
  HelpSection(
    icon: Symbols.fingerprint,
    title: 'Carpetas biométricas y respaldo ZIP',
    summary: 'Tus documentos, privados y a salvo.',
    items: [
      (
        'Proteger una carpeta',
        'En Archivos, abre el menú (⋮) de una carpeta y elige protegerla. Para abrirla se pide tu huella, rostro o el bloqueo del teléfono.',
      ),
      (
        'Privacidad',
        'Los documentos de carpetas protegidas no aparecen en Recientes ni en las búsquedas mientras estén bloqueadas.',
      ),
      (
        'Respaldo (.zip)',
        'Ajustes → "Exportar respaldo (.zip)" guarda la base de datos, las páginas y tus firmas en un único archivo.',
      ),
      (
        'Restaurar',
        'Ajustes → "Restaurar respaldo (.zip)" sustituye la biblioteca actual por la del respaldo (por ejemplo, al cambiar de teléfono).',
      ),
      ('Sin nube', 'GridScan funciona 100 % sin conexión: nada sale del dispositivo salvo lo que tú compartas.'),
    ],
  ),
];

/// Ajustes → Acerca de → "Ayuda y Manual de Uso".
class HelpManualScreen extends StatelessWidget {
  const HelpManualScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLowest,
        title: Text('Ayuda y Manual de Uso', style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppSpacing.margin, AppSpacing.md, AppSpacing.margin, bottom + 32),
        children: [
          Text(
            'Guía rápida de cada herramienta. Toca una sección para desplegarla.',
            style: AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final section in helpSections) _SectionCard(section: section),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.section});

  final HelpSection section;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.xlAll,
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: Icon(section.icon, color: AppColors.primary),
            title: Text(
              section.title,
              style: AppTypography.bodyLg.copyWith(color: AppColors.onSurface, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(section.summary, style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant)),
            childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (title, body) in section.items)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTypography.labelLg.copyWith(color: AppColors.primary)),
                      const SizedBox(height: 2),
                      Text(body, style: AppTypography.bodyMd.copyWith(color: AppColors.onSurface, height: 1.45)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
