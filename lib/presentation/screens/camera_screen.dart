import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/result.dart';
import '../../core/theme/app_theme.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/feedback.dart';
import 'document_detail_screen.dart';

/// Antesala del escáner (modo oscuro #090D16): elige el modo y dispara.
///
/// En Android/iOS el obturador abre el escáner nativo (ML Kit / VisionKit) con
/// detección de bordes y corrección de perspectiva; aquí solo hay controles
/// reales. Sin cámara (tests, escritorio) la captura genera una página
/// sintética.
class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({
    super.key,
    this.initialMode = CaptureMode.document,
    this.targetDocumentId,
  });

  final CaptureMode initialMode;

  /// Si se indica, las capturas se añaden a este documento.
  final String? targetDocumentId;

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen> {
  bool _flash = false;

  ScanSessionController get _session => ref.read(scanSessionProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _session.setMode(widget.initialMode);
    });
  }

  bool get _native => ref.read(processingServiceProvider).hasNativeScanner;

  Future<void> _shutter() async {
    HapticFeedback.mediumImpact();
    if (!_native) {
      // Destello solo en la captura simulada: el escáner nativo tiene su UI.
      setState(() => _flash = true);
      Future.delayed(const Duration(milliseconds: 140), () {
        if (mounted) setState(() => _flash = false);
      });
    }
    final before = ref.read(scanSessionProvider).count;
    final failure = await _session.capture();
    if (!mounted) return;
    if (failure != null) {
      showAppSnack(context, failure.message, error: true);
      return;
    }
    await _afterCapture(before);
  }

  Future<void> _import() async {
    final before = ref.read(scanSessionProvider).count;
    final failure = await _session.importFromGallery();
    if (!mounted) return;
    if (failure != null) {
      showAppSnack(context, failure.message, error: true);
      return;
    }
    await _afterCapture(before);
  }

  /// Guarda automáticamente según el modo (Lote espera a que se toque la pila).
  Future<void> _afterCapture(int before) async {
    final s = ref.read(scanSessionProvider);
    if (s.count == before) return; // cancelado
    // El escáner nativo ya es una sesión multipágina con su propia revisión:
    // al volver se guarda directamente (salvo DNI, que necesita dos caras).
    final needed = _native && s.mode != CaptureMode.idCard ? 1 : s.mode.autoFinishAt;
    if (needed != null && s.count >= needed) {
      await _finish();
    } else if (s.mode == CaptureMode.idCard) {
      showAppSnack(context, 'Anverso listo. Ahora gira la tarjeta.', icon: Symbols.flip);
    }
  }

  Future<void> _finish() async {
    final count = ref.read(scanSessionProvider).count;
    if (count == 0) {
      showAppSnack(
        context,
        'Captura al menos una página',
        icon: Symbols.photo_camera,
      );
      return;
    }
    // Se capturan antes de cualquier await: tras él, `context` puede estar
    // desmontado (p. ej. si el sistema recrea la vista al volver del escáner).
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await _session.finish(
      targetDocumentId: widget.targetDocumentId,
    );
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        // Deja terminar el frame en curso (reconstrucción por el reinicio de
        // la sesión y por las consultas invalidadas) antes de desmontar esta
        // ruta: navegar en mitad de ese frame dejaba dependientes colgando.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        final message = widget.targetDocumentId != null
            ? '$count página(s) añadida(s)'
            : 'Documento guardado con $count página(s)';
        if (widget.targetDocumentId != null) {
          nav.pop();
        } else {
          unawaited(
            nav.pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => DocumentDetailScreen(documentId: value),
              ),
            ),
          );
        }
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      case Failed(:final failure):
        showAppSnack(context, failure.message, error: true);
    }
  }

  Future<void> _close() async {
    if (ref.read(scanSessionProvider).busy) return; // guardando: no salir a medias
    final count = ref.read(scanSessionProvider).count;
    if (count > 0) {
      final discard = await showConfirmDialog(
        context,
        title: '¿Descartar capturas?',
        message: 'Tienes $count página(s) sin guardar.',
        confirmLabel: 'Descartar',
      );
      if (!discard || !mounted) return;
      _session.reset();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(scanSessionProvider);
    final native = ref.watch(processingServiceProvider).hasNativeScanner;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Theme(
        data: AppTheme.scanner,
        child: PopScope(
          canPop: s.count == 0 && !s.busy,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _close();
          },
          child: Scaffold(
            backgroundColor: AppColors.scannerBackground,
            body: Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _DotGridPainter()),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      _TopBar(
                        title: widget.targetDocumentId == null ? 'Nuevo escaneo' : 'Añadir páginas',
                        onClose: _close,
                      ),
                      Expanded(child: _Viewfinder(state: s, native: native)),
                      _ModeSelector(
                        mode: s.mode,
                        onMode: s.busy || s.count > 0 ? null : _session.setMode,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _ControlBar(
                        state: s,
                        onImport: s.busy ? null : _import,
                        onShutter: s.busy ? null : _shutter,
                        onStack: s.busy ? null : _finish,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                  ),
                ),
                IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _flash ? 0.8 : 0,
                    duration: AppDurations.slow,
                    child: const ColoredBox(
                      color: Colors.white,
                      child: SizedBox.expand(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------

Color get _glass => AppColors.inverseSurface.withValues(alpha: 0.78);

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onClose});
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.margin, AppSpacing.sm, AppSpacing.margin, 0),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Cerrar cámara',
            excludeSemantics: true,
            child: Pressable(
              onTap: onClose,
              scale: 0.9,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: _glass, shape: BoxShape.circle),
                child: const Icon(Symbols.close, size: 20, color: AppColors.surfaceBright),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              title,
              style: AppTypography.labelLg.copyWith(color: AppColors.surfaceBright),
            ),
          ),
        ],
      ),
    );
  }
}

/// Guía visual del modo elegido y estado real de la sesión.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({required this.state, required this.native});
  final ScanSessionState state;
  final bool native;

  @override
  Widget build(BuildContext context) {
    final isCard = state.mode == CaptureMode.idCard;
    final isBook = state.mode == CaptureMode.book;
    final aspect = isCard ? 1.586 : (isBook ? 1.3 : 1 / 1.38);

    final (String status, IconData statusIcon) = switch (state) {
      ScanSessionState(busy: true) => (
          native ? 'Escáner abierto…' : 'Procesando captura…',
          Symbols.progress_activity,
        ),
      ScanSessionState(mode: CaptureMode.idCard, count: 0) => ('Anverso: encuadra la tarjeta', Symbols.badge),
      ScanSessionState(mode: CaptureMode.idCard) => ('Reverso: gira la tarjeta', Symbols.flip),
      ScanSessionState(mode: CaptureMode.batch, count: > 0) => (
          'Lote: ${state.count} página(s) · toca la pila para guardar',
          Symbols.burst_mode,
        ),
      _ when native => ('Toca el obturador para abrir el escáner', Symbols.document_scanner),
      _ => ('Encuadra el documento y captura', Symbols.crop_free),
    };

    return LayoutBuilder(
      builder: (context, c) {
        final maxH = math.max(0.0, c.maxHeight - 72);
        final width = [c.maxWidth - 48, 320.0, maxH * aspect].reduce(math.min).clamp(0.0, double.infinity);
        final height = width / aspect;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: width,
              height: height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Opacity(opacity: 0.55, child: _SimulatedSheet(mode: state.mode)),
                    ),
                  ),
                  const Positioned.fill(child: CustomPaint(painter: _CornerBracketsPainter())),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.margin),
              decoration: BoxDecoration(
                color: AppColors.inverseSurface.withValues(alpha: 0.9),
                borderRadius: AppRadius.pill,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, size: 16, color: AppColors.secondaryFixedDim),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      status,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelSm.copyWith(color: AppColors.surfaceContainerLowest),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Selector horizontal en píldora con los cuatro modos visibles.
class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.mode, required this.onMode});

  final CaptureMode mode;
  final ValueChanged<CaptureMode>? onMode;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.margin),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.inverseSurface.withValues(alpha: 0.8),
          borderRadius: AppRadius.pill,
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))],
        ),
        child: Row(
          children: [
            for (final m in CaptureMode.values)
              Expanded(
                child: _ModeChip(
                  label: m.label,
                  selected: m == mode,
                  dimmed: onMode == null && m != mode,
                  onTap: onMode == null || m == mode ? null : () => onMode!(m),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.selected, required this.dimmed, required this.onTap});

  final String label;
  final bool selected;
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Modo $label',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 34,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: AppRadius.pill,
            boxShadow: selected ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.5), blurRadius: 14)] : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: AppTypography.labelMd.copyWith(
                color: selected
                    ? AppColors.onPrimary
                    : AppColors.surfaceContainerHigh.withValues(alpha: dimmed ? 0.4 : 0.85),
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila principal: Importar · obturador · pila de páginas.
class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.state,
    required this.onImport,
    required this.onShutter,
    required this.onStack,
  });

  final ScanSessionState state;
  final VoidCallback? onImport;
  final VoidCallback? onShutter;
  final VoidCallback? onStack;

  @override
  Widget build(BuildContext context) {
    final caption = AppTypography.labelSm.copyWith(
      color: AppColors.surfaceContainerHigh,
      fontWeight: FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Importar (galería)
          SizedBox(
            width: 64,
            child: Pressable(
              onTap: onImport,
              semanticLabel: 'Importar',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerHighest.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12)],
                    ),
                    child: const Icon(Symbols.add_photo_alternate, size: 24, color: AppColors.surfaceBright),
                  ),
                  const SizedBox(height: 4),
                  ExcludeSemantics(child: Text('Importar', style: caption)),
                ],
              ),
            ),
          ),
          // Obturador
          Semantics(
            button: true,
            label: 'Capturar',
            excludeSemantics: true,
            child: Pressable(
              onTap: onShutter,
              scale: 0.9,
              child: SizedBox(
                width: 84,
                height: 84,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Halo cian + anillo exterior translúcido
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surfaceContainerLowest.withValues(alpha: 0.2),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.secondaryContainer.withValues(alpha: 0.35),
                            blurRadius: 18,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                    // Núcleo blanco
                    Container(
                      width: 60,
                      height: 60,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surfaceContainerLowest,
                        boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 16, offset: Offset(0, 4))],
                      ),
                    ),
                    // Gradiente azul → cian
                    Container(
                      width: 50,
                      height: 50,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [AppColors.primary, AppColors.secondaryContainer],
                        ),
                      ),
                      child: const Icon(Symbols.photo_camera, size: 24, color: AppColors.onPrimary),
                    ),
                    if (state.busy)
                      const SizedBox(
                        width: 80,
                        height: 80,
                        child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.secondaryContainer),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Pila / contador de páginas
          SizedBox(
            width: 64,
            child: Pressable(
              onTap: onStack,
              semanticLabel: 'Guardar ${state.count} páginas',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PageStack(count: state.count),
                  const SizedBox(height: 4),
                  ExcludeSemantics(child: Text('${state.count} Págs', style: caption)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pila de hojas con insignia del número de páginas capturadas.
class _PageStack extends StatelessWidget {
  const _PageStack({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    Widget sheet(Color color, double angle, Offset offset) => Transform.translate(
          offset: offset,
          child: Transform.rotate(
            angle: angle,
            child: Container(
              width: 42,
              height: 50,
              decoration: BoxDecoration(color: color, borderRadius: AppRadius.mdAll),
            ),
          ),
        );
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          sheet(AppColors.surfaceContainerHighest.withValues(alpha: 0.4), 0.1, const Offset(4, -3)),
          sheet(AppColors.surfaceContainerHigh.withValues(alpha: active ? 1 : 0.5), -0.05, const Offset(-2, 2)),
          Container(
            width: 42,
            height: 50,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest.withValues(alpha: active ? 1 : 0.6),
              borderRadius: AppRadius.mdAll,
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10)],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: active ? AppColors.secondaryContainer : AppColors.outlineVariant,
                    borderRadius: AppRadius.pill,
                  ),
                ),
                const Spacer(),
                for (final f in [1.0, 0.65])
                  FractionallySizedBox(
                    widthFactor: f,
                    child: Container(
                      height: 2,
                      margin: const EdgeInsets.only(top: 3),
                      color: AppColors.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (active)
            Positioned(
              top: -4,
              right: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 20),
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: AppRadius.pill,
                  boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 6)],
                ),
                child: Text(
                  '$count',
                  style: AppTypography.labelSm.copyWith(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Documento simulado dentro del visor (se sustituirá por el preview real).
class _SimulatedSheet extends StatelessWidget {
  const _SimulatedSheet({required this.mode});
  final CaptureMode mode;

  @override
  Widget build(BuildContext context) {
    Widget bar(double f, Color c, [double h = 8]) => FractionallySizedBox(
      widthFactor: f,
      alignment: Alignment.centerLeft,
      child: Container(
        height: h,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: c, borderRadius: AppRadius.pill),
      ),
    );
    final paper = AppColors.surfaceContainerLowest.withValues(alpha: 0.9);

    if (mode == CaptureMode.book) {
      return Row(
        children: [
          for (var i = 0; i < 2; i++) ...[
            if (i == 1) Container(width: 2, color: AppColors.outline),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: paper,
                  borderRadius: AppRadius.smAll,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final f in [0.9, 1.0, 0.8, 0.95, 0.7, 0.85])
                      bar(f, AppColors.surfaceContainerHighest, 6),
                  ],
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: AppRadius.mdAll,
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30)],
      ),
      child: mode == CaptureMode.idCard
          ? Row(
              children: [
                Container(
                  width: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.outlineVariant,
                    borderRadius: AppRadius.smAll,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      bar(0.5, AppColors.secondary.withValues(alpha: 0.5)),
                      bar(0.9, AppColors.surfaceContainerHighest),
                      bar(0.7, AppColors.surfaceContainerHighest),
                      bar(0.6, AppColors.surfaceContainer),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconBox(
                      icon: Symbols.receipt_long,
                      background: AppColors.primaryContainer.withValues(
                        alpha: 0.2,
                      ),
                      foreground: AppColors.primaryContainer,
                      size: 24,
                      iconSize: 16,
                      radius: AppRadius.sm,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: bar(0.6, AppColors.surfaceContainerHigh, 10),
                    ),
                  ],
                ),
                const Spacer(),
                bar(0.83, AppColors.surfaceContainerHighest),
                bar(1, AppColors.surfaceContainerHighest),
                bar(0.75, AppColors.surfaceContainerHighest),
                bar(0.66, AppColors.surfaceContainer),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          bar(0.4, AppColors.surfaceContainer, 6),
                          bar(
                            0.5,
                            AppColors.primaryFixedDim.withValues(alpha: 0.6),
                            12,
                          ),
                        ],
                      ),
                    ),
                    Opacity(
                      opacity: 0.6,
                      child: Row(
                        children: [
                          for (final w in [2.0, 4.0, 2.0, 6.0, 2.0])
                            Container(
                              width: w,
                              height: 20,
                              margin: const EdgeInsets.only(left: 2),
                              color: AppColors.onSurface,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.secondaryFixedDim.withValues(alpha: 0.15);
    for (double y = 10; y < size.height; y += 20) {
      for (double x = 10; x < size.width; x += 20) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Esquinas cian con resplandor del marco de detección.
class _CornerBracketsPainter extends CustomPainter {
  const _CornerBracketsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const len = 24.0;
    const inset = 4.0;
    final glow = Paint()
      ..color = AppColors.secondaryContainer.withValues(alpha: 0.7)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final line = Paint()
      ..color = AppColors.secondaryContainer
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final r = Rect.fromLTRB(
      inset,
      inset,
      size.width - inset,
      size.height - inset,
    );
    final path = Path()
      ..moveTo(r.left, r.top + len)
      ..lineTo(r.left, r.top)
      ..lineTo(r.left + len, r.top)
      ..moveTo(r.right - len, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.top + len)
      ..moveTo(r.right, r.bottom - len)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.right - len, r.bottom)
      ..moveTo(r.left + len, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..lineTo(r.left, r.bottom - len);
    canvas
      ..drawPath(path, glow)
      ..drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
