import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../domain/domain.dart';
import '../providers/core_providers.dart';
import '../providers/document_providers.dart';
import '../providers/settings_provider.dart';
import '../widgets/app_bars.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/edit_tools.dart';
import '../widgets/backup_flows.dart';
import '../widgets/feedback.dart';
import '../widgets/modal_routes.dart';
import 'help_manual_screen.dart';
import 'privacy_policy_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final showDev = kDebugMode || ref.watch(seedDemoDataProvider);

    return Scaffold(
      appBar: const GridScanTopBar(),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.margin,
          AppSpacing.sm,
          AppSpacing.margin,
          bottomInset + 40,
        ),
        children: [
          Text(
            'Ajustes',
            style: AppTypography.headlineLg.copyWith(color: AppColors.onSurface),
          ),
          const SizedBox(height: AppSpacing.md),
          const _OfflineCard(),
          const SizedBox(height: AppSpacing.lg),
          _Group(
            icon: Symbols.document_scanner,
            title: 'Escaneo',
            children: [
              _Tile(
                icon: Symbols.auto_fix_high,
                title: 'Filtro inicial',
                subtitle: 'Para fotos importadas de la galería',
                trailing: _Chevron(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: AppRadius.pill,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.bottomLeft,
                              end: Alignment.topRight,
                              colors: [
                                AppColors.secondaryContainer,
                                AppColors.primaryContainer,
                                AppColors.secondary,
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.defaultFilter.label,
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                onTap: () async {
                  final f = await showActionSheet<ScanFilterType>(
                    context,
                    title: 'Filtro predeterminado',
                    children: (sheet) => [
                      for (final f in ScanFilterType.values)
                        SheetAction(
                          icon: Symbols.auto_fix_high,
                          label: f.label,
                          trailing: f == s.defaultFilter
                              ? const Icon(
                                  Symbols.check_circle,
                                  color: AppColors.primary,
                                  fill: 1,
                                )
                              : null,
                          onTap: () => Navigator.pop(sheet, f),
                        ),
                    ],
                  );
                  if (f != null) {
                    ctrl.update((x) => x.copyWith(defaultFilter: f));
                  }
                },
              ),
              _Tile(
                icon: Symbols.badge,
                title: 'Mis datos para rellenar',
                subtitle: 'Nombre, DNI, CUIL, domicilio y email',
                trailing: const Icon(Symbols.chevron_right, size: 18, color: AppColors.outline),
                onTap: () => editFillProfile(context),
              ),
            ],
          ),
          _Group(
            icon: Symbols.picture_as_pdf,
            title: 'PDF y Exportación',
            children: [
              _Tile(
                icon: Symbols.aspect_ratio,
                title: 'Tamaño de página',
                subtitle: switch (s.defaultPageSize) {
                  PdfPageSize.auto => 'Cada hoja toma la proporción del escaneo',
                  PdfPageSize.a4 => 'A4 • 210 × 297 mm',
                  PdfPageSize.letter => 'Carta • 216 × 279 mm',
                },
                trailing: _Chevron(child: _ValuePill(_pageSizeLabel(s.defaultPageSize))),
                onTap: () async {
                  final size = await showActionSheet<PdfPageSize>(
                    context,
                    title: 'Tamaño de página predeterminado',
                    subtitle: 'Valor inicial al exportar a PDF',
                    children: (sheet) => [
                      for (final v in PdfPageSize.values)
                        SheetAction(
                          icon: switch (v) {
                            PdfPageSize.auto => Symbols.fit_screen,
                            PdfPageSize.a4 => Symbols.description,
                            PdfPageSize.letter => Symbols.article,
                          },
                          label: _pageSizeLabel(v),
                          trailing: v == s.defaultPageSize
                              ? const Icon(Symbols.check_circle, color: AppColors.primary, fill: 1)
                              : null,
                          onTap: () => Navigator.pop(sheet, v),
                        ),
                    ],
                  );
                  if (size != null) ctrl.update((x) => x.copyWith(defaultPageSize: size));
                },
              ),
              _Tile(
                icon: Symbols.drive_file_rename_outline,
                title: 'Nombre automático',
                subtitleWidget: Text(
                  '${AppSettings.sanitizePrefix(s.fileNamePrefix)}AAAA-MM-DD_HHmm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelSm.copyWith(
                    color: AppColors.primary,
                    fontFamily: 'monospace',
                  ),
                ),
                trailing: const Icon(Symbols.edit, size: 18, color: AppColors.outline),
                onTap: () async {
                  final prefix = await showSettledDialog<String>(
                    context: context,
                    builder: (_) => _PrefixDialog(initial: s.fileNamePrefix),
                  );
                  if (prefix != null) ctrl.update((x) => x.copyWith(fileNamePrefix: prefix));
                },
              ),
            ],
          ),
          _Group(
            icon: Symbols.lock,
            title: 'Almacenamiento',
            children: [
              _Tile(
                icon: Symbols.cleaning_services,
                title: 'Limpiar caché temporal',
                subtitle: 'Archivos huérfanos e intermedios',
                trailing: _SmallButton(label: 'Liberar', onPressed: () => _cleanCache(context, ref)),
              ),
              _Tile(
                icon: Symbols.archive,
                title: 'Exportar respaldo (.zip)',
                subtitle: 'Base de datos, páginas y firmas',
                trailing: const Icon(Symbols.chevron_right, size: 18, color: AppColors.outline),
                onTap: () => exportBackup(context, ref),
              ),
              _Tile(
                icon: Symbols.settings_backup_restore,
                title: 'Restaurar respaldo (.zip)',
                subtitle: 'Sustituye la biblioteca actual',
                trailing: const Icon(Symbols.chevron_right, size: 18, color: AppColors.outline),
                onTap: () => restoreBackup(context, ref),
              ),
            ],
          ),
          if (showDev)
            _Group(
              icon: Symbols.science,
              title: 'Desarrollo',
              children: [
                _Tile(
                  icon: Symbols.database,
                  title: 'Cargar datos de ejemplo',
                  subtitle: '7 documentos y 4 carpetas de prueba',
                  trailing: FilledButton(
                    onPressed: () => _seed(context, ref),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Cargar'),
                  ),
                ),
              ],
            ),
          _Group(
            icon: Symbols.info,
            title: 'Acerca de',
            children: [
              _Tile(
                icon: Symbols.help,
                title: 'Ayuda y Manual de Uso',
                subtitle: 'Guía de cada herramienta de la app',
                trailing: const Icon(Symbols.arrow_forward, size: 18, color: AppColors.outline),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HelpManualScreen()),
                ),
              ),
              const _Tile(
                icon: Symbols.terminal,
                title: 'Versión de la app',
                subtitle: 'Canal de desarrollo',
                trailing: CountPill(
                  'v${AppConstants.appVersion}',
                  background: AppColors.surfaceContainer,
                  foreground: AppColors.onSurfaceVariant,
                ),
              ),
              _Tile(
                icon: Symbols.policy,
                title: 'Política de privacidad y términos',
                subtitle: 'Privacidad, avisos legales y licencias Open Source',
                trailing: const Icon(
                  Symbols.arrow_forward,
                  size: 18,
                  color: AppColors.outline,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PrivacyPolicyScreen()),
                ),
              ),
            ],
          ),
          Column(
            children: [
              const IconBox(
                icon: Symbols.verified_user,
                background: AppColors.surfaceContainer,
                foreground: AppColors.primary,
                size: 32,
                iconSize: 18,
                radius: AppRadius.full,
              ),
              const SizedBox(height: 8),
              Text(
                'Diseñado para la privacidad y el flujo de trabajo moderno',
                textAlign: TextAlign.center,
                style: AppTypography.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${AppConstants.appName} • v${AppConstants.appVersion}',
                style: AppTypography.labelSm.copyWith(color: AppColors.outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _seed(BuildContext context, WidgetRef ref) async {
    try {
      final seeded = await ref.read(documentActionsProvider).seedDemoData();
      if (!context.mounted) return;
      showAppSnack(
        context,
        seeded
            ? 'Cargados 7 documentos y 4 carpetas de ejemplo'
            : 'Ya hay documentos: los datos de ejemplo solo se cargan en una base vacía',
        icon: seeded ? Symbols.database : Symbols.info,
      );
    } catch (e) {
      if (context.mounted) showAppSnack(context, errorMessage(e), error: true);
    }
  }

  Future<void> _cleanCache(BuildContext context, WidgetRef ref) async {
    final r = await ref.read(documentActionsProvider).cleanOrphanFiles();
    if (!context.mounted) return;
    if (r.valueOrNull case final res?) {
      showAppSnack(
        context,
        res.deletedFiles == 0
            ? 'La caché ya estaba limpia'
            : 'Liberados ${Formatters.fileSize(res.freedBytes)} (${res.deletedFiles} archivos)',
        icon: Symbols.cleaning_services,
      );
    } else {
      showResult(context, r);
    }
  }
}

class _OfflineCard extends StatelessWidget {
  const _OfflineCard();

  @override
  Widget build(BuildContext context) {
    final glass = AppColors.surfaceContainerLowest.withValues(alpha: 0.18);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        borderRadius: AppRadius.xlAll,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            AppColors.primaryContainer,
            AppColors.secondaryContainer,
          ],
        ),
        boxShadow: AppShadows.hero,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: glass,
                  borderRadius: AppRadius.pill,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.secondaryFixedDim,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'MODO OFFLINE',
                      style: AppTypography.labelSm.copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const Icon(
                Symbols.security,
                size: 15,
                color: AppColors.onPrimaryContainer,
              ),
              const SizedBox(width: 4),
              Text(
                '100% Privado',
                style: AppTypography.labelSm.copyWith(
                  color: AppColors.onPrimaryContainer,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              const Icon(
                Symbols.shield_lock,
                size: 24,
                color: AppColors.secondaryFixed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Procesamiento local activo',
                  style: AppTypography.headlineSm.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Tus documentos no salen del dispositivo: imágenes, texto y PDFs se guardan y procesan localmente.',
            style: AppTypography.bodySm.copyWith(
              color: AppColors.onPrimary.withValues(alpha: 0.9),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 6),
                Text(
                  title.toUpperCase(),
                  style: AppTypography.labelLg.copyWith(
                    color: AppColors.onSurfaceVariant,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs + 4),
          Container(
            decoration: const BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: AppRadius.xlAll,
              boxShadow: [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 20,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, c) in children.indexed) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: AppSpacing.md,
                      endIndent: AppSpacing.md,
                      color: AppColors.surfaceContainer,
                    ),
                  c,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            IconBox(
              icon: icon,
              background: AppColors.surfaceContainerLow,
              foreground: AppColors.primary,
              iconSize: 20,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLg.copyWith(
                      color: AppColors.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitleWidget ??
                      Text(
                        subtitle ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      child,
      const SizedBox(width: 6),
      const Icon(Symbols.chevron_right, size: 18, color: AppColors.outline),
    ],
  );
}

String _pageSizeLabel(PdfPageSize v) => v == PdfPageSize.auto ? 'Auto' : v.label;

class _ValuePill extends StatelessWidget {
  const _ValuePill(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: const BoxDecoration(color: AppColors.surfaceContainerLow, borderRadius: AppRadius.pill),
        child: Text(label, style: AppTypography.labelSm.copyWith(color: AppColors.onSurface)),
      );
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.surfaceContainerHigh,
          foregroundColor: AppColors.onSurface,
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
          textStyle: AppTypography.labelSm.copyWith(fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      );
}

/// Diálogo del prefijo de nombre automático con vista previa en vivo.
class _PrefixDialog extends StatefulWidget {
  const _PrefixDialog({required this.initial});
  final String initial;

  @override
  State<_PrefixDialog> createState() => _PrefixDialogState();
}

class _PrefixDialogState extends State<_PrefixDialog> {
  // El controlador vive en el State: el TextField sigue montado durante la
  // animación de cierre (ver modal_routes.dart).
  late final _controller = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);
  bool _closing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close([String? value]) {
    if (_closing) return;
    _closing = true;
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final prefix = AppSettings.sanitizePrefix(_controller.text);
    final preview = AppSettings(fileNamePrefix: prefix).newDocumentTitle(DateTime.now());
    return AlertDialog(
      title: const Text('Prefijo de nombre'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: AppSettings.maxPrefixLength,
            decoration: const InputDecoration(labelText: 'Prefijo', hintText: 'Apuntes_'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _close(prefix),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text('Vista previa', style: AppTypography.labelSm.copyWith(color: AppColors.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(
            preview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.labelLg.copyWith(color: AppColors.primary, fontFamily: 'monospace'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final suggestion in const [AppSettings.defaultFileNamePrefix, 'Apuntes_', 'Facultad_'])
                ActionChip(
                  label: Text(suggestion),
                  onPressed: () => setState(() {
                    _controller.text = suggestion;
                    _controller.selection = TextSelection.collapsed(offset: suggestion.length);
                  }),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _close, child: const Text('Cancelar')),
        FilledButton(onPressed: () => _close(prefix), child: const Text('Guardar')),
      ],
    );
  }
}
