import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/domain.dart';
import 'feedback.dart';

/// Abre un enlace externo (`mailto:`, `https://wa.me/…`, `tel:`).
/// Inyectable en tests.
typedef UrlOpener = Future<bool> Function(Uri uri);

final urlOpenerProvider = Provider<UrlOpener>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Acción rápida derivada de un [SmartEntity].
class SmartAction {
  const SmartAction(this.icon, this.label, this.run);

  final IconData icon;
  final String label;
  final Future<void> Function(BuildContext context, WidgetRef ref) run;
}

/// Acciones para cada dato detectado ("Copiar CBU", "Enviar email",
/// "Abrir WhatsApp", "Copiar teléfono"…).
List<SmartAction> smartActionsFor(SmartEntity e) {
  SmartAction copy(IconData icon, String label, String what) => SmartAction(icon, label, (context, _) async {
        await Clipboard.setData(ClipboardData(text: e.value));
        if (context.mounted) showAppSnack(context, '$what copiado: ${e.label}', icon: Symbols.content_copy);
      });

  SmartAction open(IconData icon, String label, Uri uri) => SmartAction(icon, label, (context, ref) async {
        var ok = false;
        try {
          ok = await ref.read(urlOpenerProvider)(uri);
        } catch (_) {}
        if (!ok && context.mounted) showAppSnack(context, 'No hay ninguna app para abrir "${e.label}"', error: true);
      });

  return switch (e.kind) {
    SmartEntityKind.cbu => [copy(Symbols.account_balance, 'Copiar CBU', 'CBU')],
    SmartEntityKind.alias => [copy(Symbols.alternate_email, 'Copiar alias ${e.value}', 'Alias')],
    SmartEntityKind.email => [
        open(Symbols.mail, 'Enviar email', Uri(scheme: 'mailto', path: e.value)),
        copy(Symbols.content_copy, 'Copiar email', 'Email'),
      ],
    SmartEntityKind.phone => [
        open(Symbols.chat, 'Abrir WhatsApp', Uri.https('wa.me', '/${SmartOcrAnalyzer.whatsappNumber(e.value)}')),
        copy(Symbols.call, 'Copiar teléfono', 'Teléfono'),
      ],
    SmartEntityKind.url => [open(Symbols.open_in_new, 'Abrir ${_short(e.label)}', Uri.parse(e.value))],
    SmartEntityKind.dueDate => [copy(Symbols.event, 'Vence ${e.value}', 'Vencimiento')],
    SmartEntityKind.date => const [],
  };
}

String _short(String s) => s.length <= 24 ? s : '${s.substring(0, 22)}…';

/// Fila de chips con las acciones rápidas encontradas en [text]. No ocupa
/// espacio si no hay ninguna.
class SmartActionsBar extends ConsumerWidget {
  const SmartActionsBar({super.key, required this.text, this.padding = EdgeInsets.zero, this.title});

  final String text;
  final EdgeInsetsGeometry padding;

  /// Encabezado opcional ("Acciones rápidas").
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = [for (final e in SmartOcrAnalyzer.analyze(text)) ...smartActionsFor(e)];
    if (actions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                const Icon(Symbols.bolt, size: 16, color: AppColors.primary),
                const SizedBox(width: 4),
                Text(
                  title!.toUpperCase(),
                  style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant, letterSpacing: 1.1),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: actions.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (context, i) {
                final a = actions[i];
                return ActionChip(
                  avatar: Icon(a.icon, size: 16, color: AppColors.primary),
                  label: Text(a.label, maxLines: 1),
                  labelStyle: AppTypography.labelMd.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600),
                  backgroundColor: AppColors.primaryFixed,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => a.run(context, ref),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
