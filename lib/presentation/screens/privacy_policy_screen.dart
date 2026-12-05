import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';

/// Cláusula de la política: título, párrafos y (opcional) lista de puntos.
class LegalClause {
  const LegalClause({required this.icon, required this.title, required this.paragraphs, this.bullets = const []});

  final IconData icon;
  final String title;
  final List<String> paragraphs;
  final List<String> bullets;
}

/// Fecha de la última revisión del texto legal.
const String legalLastUpdated = '27 de noviembre de 2026';

/// Texto de la Política de privacidad, Términos de uso y Avisos legales
/// (Ajustes → Acerca de → Política de privacidad y términos).
const List<LegalClause> legalClauses = [
  LegalClause(
    icon: Symbols.shield_lock,
    title: '1. Procesamiento 100 % local y privacidad',
    paragraphs: [
      'GridScan funciona exclusivamente en tu dispositivo. El escaneo, la edición, el reconocimiento de texto (OCR), '
          'la generación y el cifrado de PDF se realizan en el propio teléfono, sin conexión a internet.',
      'La aplicación no recopila telemetría ni estadísticas de uso, no envía imágenes, textos reconocidos por OCR ni '
          'documentos a servidores externos, y no requiere crear cuentas ni iniciar sesión en ningún servicio en la nube.',
      'Tus documentos solo salen del dispositivo cuando tú decides compartirlos, exportarlos o guardar un respaldo, '
          'y lo hacen a través de la aplicación o el destino que elijas. Los datos de "Mis datos para rellenar" y las '
          'firmas guardadas se almacenan únicamente en el almacenamiento privado de la app.',
      'El escáner de documentos y el motor de OCR utilizan componentes de Google ML Kit / Google Play Services que se '
          'ejecutan en el dispositivo. Dichos componentes del sistema pueden comunicarse con Google para descargar o '
          'actualizar modelos y enviar métricas técnicas de funcionamiento, conforme a las condiciones de Google; '
          'GridScan no tiene acceso a esa información ni la controla.',
    ],
  ),
  LegalClause(
    icon: Symbols.copyright,
    title: '2. Propiedad intelectual y derechos de autor',
    paragraphs: [
      'Eres el único responsable del contenido que escaneas, importas, editas, firmas o compartes mediante GridScan.',
      'Al usar la aplicación te comprometes a respetar la legislación vigente sobre propiedad intelectual y derechos '
          'de autor, en particular respecto de libros, apuntes, publicaciones y documentos de terceros. La aplicación '
          'es una herramienta técnica y no autoriza la reproducción ni la distribución de obras protegidas sin el '
          'permiso de sus titulares o fuera de los límites que la ley permita.',
    ],
  ),
  LegalClause(
    icon: Symbols.gavel,
    title: '3. Exención de responsabilidad y garantías',
    paragraphs: [
      'El software se entrega "tal cual" ("as is"), sin garantías de ningún tipo, explícitas o implícitas, incluidas, '
          'entre otras, las de comerciabilidad, idoneidad para un propósito particular y ausencia de errores.',
      'En la máxima medida permitida por la ley aplicable, el autor no será responsable de daños directos o indirectos '
          'derivados del uso o de la imposibilidad de uso de la aplicación, incluidos, entre otros:',
    ],
    bullets: [
      'La pérdida de datos por fallos, robo, extravío, restablecimiento o actualización del dispositivo.',
      'El olvido o extravío de contraseñas de PDF protegidos, del bloqueo de carpetas o de los respaldos .zip, '
          'que no pueden recuperarse porque nunca salen de tu dispositivo.',
      'Los resultados inexactos del OCR o de las acciones sugeridas a partir del texto reconocido.',
      'El uso indebido de las herramientas de edición, firma, relleno o censura. La censura es irreversible en la '
          'imagen resultante, pero eres responsable de verificar que oculta lo que pretendes antes de compartir.',
    ],
  ),
  LegalClause(
    icon: Symbols.code,
    title: '4. Licencias de código abierto',
    paragraphs: [
      'GridScan se construye sobre componentes de código abierto, a cuyos autores agradecemos su trabajo. Entre ellos:',
    ],
    bullets: [
      'Flutter y Dart — licencia BSD de 3 cláusulas.',
      'Plugins de Google ML Kit para Flutter (reconocimiento de texto y escáner de documentos) — licencia MIT. '
          'Los modelos de ML Kit los proporciona Google bajo sus propias condiciones.',
      'PDFium — licencias BSD de 3 cláusulas y Apache 2.0; integrado mediante pdfrx — licencia MIT.',
      'pdf y printing — licencia Apache 2.0.',
      'pointycastle (cifrado AES de PDF) — licencia MIT.',
      'archive, sqflite y el resto de paquetes de pub.dev — licencias MIT, BSD o Apache 2.0.',
    ],
  ),
];

/// Política de privacidad, Términos de uso y Avisos legales.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLowest,
        title: Text('Privacidad y términos', style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppSpacing.margin, AppSpacing.md, AppSpacing.margin, bottom + 32),
        children: [
          Text(
            'Política de privacidad, Términos de uso y Avisos legales de ${AppConstants.appName}. '
            'Al usar la aplicación aceptas estas condiciones.',
            style: AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Última actualización: $legalLastUpdated',
            style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final clause in legalClauses) _ClauseCard(clause: clause),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: AppConstants.appName,
              applicationVersion: AppConstants.appVersion,
            ),
            icon: const Icon(Symbols.description),
            label: const Text('Ver licencias completas'),
          ),
        ],
      ),
    );
  }
}

class _ClauseCard extends StatelessWidget {
  const _ClauseCard({required this.clause});

  final LegalClause clause;

  @override
  Widget build(BuildContext context) {
    final body = AppTypography.bodyMd.copyWith(color: AppColors.onSurface, height: 1.45);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.xlAll,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(clause.icon, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        clause.title,
                        style: AppTypography.bodyLg.copyWith(color: AppColors.onSurface, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
              for (final p in clause.paragraphs)
                Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(p, style: body)),
              for (final b in clause.bullets)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs, left: AppSpacing.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('•  ', style: body.copyWith(color: AppColors.primary)),
                      Expanded(child: Text(b, style: body)),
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
