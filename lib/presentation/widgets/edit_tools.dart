import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/domain.dart';
import '../providers/profile_provider.dart';
import 'common.dart';
import 'dialogs.dart';
import 'feedback.dart';
import 'modal_routes.dart';

// -----------------------------------------------------------------------------
// Brillo y contraste
// -----------------------------------------------------------------------------

/// Ajuste elegido en [showAdjustSheet].
typedef ImageAdjustment = ({int brightness, int contrast});

/// Hoja con dos deslizadores (−100…100) y vista previa en vivo. El render
/// definitivo se hace en un isolate al confirmar.
Future<ImageAdjustment?> showAdjustSheet(BuildContext context, ScannedPage page) {
  return showSettledSheet<ImageAdjustment>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AdjustSheet(page: page),
  );
}

/// Matriz de color equivalente a `ImagePipeline.adjustmentLut` (sin el
/// recorte a 0–255, que hace el propio motor de render).
List<double> adjustmentMatrix(int brightness, int contrast) {
  final c = contrast.clamp(-100, 100) * 2.55;
  final f = (259 * (c + 255)) / (255 * (259 - c));
  final offset = 128 * (1 - f) + brightness.clamp(-100, 100) * 1.28;
  return [
    f, 0, 0, 0, offset, //
    0, f, 0, 0, offset,
    0, 0, f, 0, offset,
    0, 0, 0, 1, 0,
  ];
}

class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({required this.page});
  final ScannedPage page;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  late double _brightness = widget.page.brightness.toDouble();
  late double _contrast = widget.page.contrast.toDouble();

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    // La imagen mostrada ya lleva los ajustes actuales: la vista previa
    // aplica solo la diferencia (aproximación; el render final es exacto).
    final preview = adjustmentMatrix(
      _brightness.round() - page.brightness,
      _contrast.round() - page.contrast,
    );
    final height = MediaQuery.sizeOf(context).height;
    Widget slider(String label, IconData icon, double value, ValueChanged<double> onChanged) => Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: AppSpacing.xs),
            SizedBox(
              width: 76,
              child: Text(label, style: AppTypography.labelLg.copyWith(color: AppColors.onSurface)),
            ),
            Expanded(
              child: Slider(
                value: value,
                min: -100,
                max: 100,
                divisions: 40,
                label: '${value.round()}',
                semanticFormatterCallback: (v) => '$label ${v.round()}',
                onChanged: onChanged,
              ),
            ),
            SizedBox(
              width: 36,
              child: Text(
                value.round() > 0 ? '+${value.round()}' : '${value.round()}',
                textAlign: TextAlign.end,
                style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
          ],
        );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Brillo y contraste', style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
            Text(
              'Se aplica después del filtro "${page.filter.label}"',
              style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: math.min(300, height * 0.36),
              child: Center(
                child: ColorFiltered(
                  colorFilter: ColorFilter.matrix(preview),
                  child: PageImage(path: page.displayImagePath, fit: BoxFit.contain, cacheWidth: 700),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            slider('Brillo', Symbols.light_mode, _brightness, (v) => setState(() => _brightness = v)),
            slider('Contraste', Symbols.contrast, _contrast, (v) => setState(() => _contrast = v)),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _brightness = _contrast = 0),
                    icon: const Icon(Symbols.restart_alt, size: 18),
                    label: const Text('Restablecer', maxLines: 1, softWrap: false),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop<ImageAdjustment>(
                      context,
                      (brightness: _brightness.round(), contrast: _contrast.round()),
                    ),
                    icon: const Icon(Symbols.check, size: 18),
                    label: const Text('Aplicar', maxLines: 1, softWrap: false),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Rellenado rápido
// -----------------------------------------------------------------------------

/// Elige qué dato del perfil estampar. Si el perfil está vacío, abre antes
/// el formulario. Devuelve el texto o `null`.
Future<String?> pickFillText(BuildContext context, WidgetRef ref) async {
  var profile = await ref.read(fillProfileProvider.future);
  if (!context.mounted) return null;
  if (profile.isEmpty) {
    showAppSnack(context, 'Completa tus datos una vez y reutilízalos en cualquier formulario', icon: Symbols.badge);
    await editFillProfile(context);
    if (!context.mounted) return null;
    profile = await ref.read(fillProfileProvider.future);
    if (profile.isEmpty || !context.mounted) return null;
  }
  final choice = await showActionSheet<String>(
    context,
    title: 'Rellenar con mis datos',
    subtitle: 'Elige el texto y colócalo sobre la página',
    children: (sheet) => [
      for (final (field, value) in profile.filled)
        SheetAction(
          icon: _fieldIcon(field),
          label: '${field.label}: $value',
          onTap: () => Navigator.pop(sheet, value),
        ),
      SheetAction(
        icon: Symbols.edit_note,
        label: 'Editar mis datos',
        onTap: () => Navigator.pop(sheet, '\u0000edit'),
      ),
    ],
  );
  if (choice == '\u0000edit') {
    if (context.mounted) await editFillProfile(context);
    if (!context.mounted) return null;
    return pickFillText(context, ref);
  }
  return choice;
}

IconData _fieldIcon(FillField f) => switch (f) {
      FillField.fullName => Symbols.person,
      FillField.dni => Symbols.badge,
      FillField.cuil => Symbols.id_card,
      FillField.address => Symbols.home,
      FillField.email => Symbols.mail,
    };

/// Formulario del perfil (Ajustes y editor).
Future<void> editFillProfile(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const FillProfileScreen()),
    );

class FillProfileScreen extends ConsumerStatefulWidget {
  const FillProfileScreen({super.key});

  @override
  ConsumerState<FillProfileScreen> createState() => _FillProfileScreenState();
}

class _FillProfileScreenState extends ConsumerState<FillProfileScreen> {
  final _controllers = {for (final f in FillField.values) f: TextEditingController()};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    ref.read(fillProfileProvider.future).then((p) {
      if (!mounted) return;
      for (final f in FillField.values) {
        _controllers[f]!.text = p[f];
      }
      setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    var profile = const FillProfile();
    for (final f in FillField.values) {
      profile = profile.copyWith(f, _controllers[f]!.text);
    }
    await ref.read(fillProfileProvider.notifier).save(profile);
    if (!mounted) return;
    showAppSnack(context, 'Datos guardados en este dispositivo', icon: Symbols.check_circle);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis datos'),
        actions: [TextButton(onPressed: _loaded ? _save : null, child: const Text('Guardar'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            'Se guardan solo en este dispositivo. Úsalos en el editor de página con "Rellenar" '
            'para estamparlos sobre formularios escaneados.',
            style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final f in FillField.values) ...[
            TextField(
              controller: _controllers[f],
              enabled: _loaded,
              keyboardType: switch (f) {
                FillField.dni || FillField.cuil => TextInputType.number,
                FillField.email => TextInputType.emailAddress,
                _ => TextInputType.text,
              },
              textCapitalization: f == FillField.fullName || f == FillField.address
                  ? TextCapitalization.words
                  : TextCapitalization.none,
              decoration: InputDecoration(labelText: f.label, prefixIcon: Icon(_fieldIcon(f))),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// PNG transparente con [text] en tinta oscura, para estamparlo con el
/// mismo sistema que la firma.
Future<Uint8List> renderTextStamp(String text, {Color color = const Color(0xFF111827)}) async {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(color: color, fontSize: 96, fontWeight: FontWeight.w500, height: 1.15),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 3,
  )..layout(maxWidth: 4000);
  const pad = 12.0;
  final w = (painter.width + 2 * pad).ceil(), h = (painter.height + 2 * pad).ceil();
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), const Offset(pad, pad));
  final image = await recorder.endRecording().toImage(w, h);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
    painter.dispose();
  }
}
