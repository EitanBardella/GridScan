import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/services/pdf_engine_service.dart' show StampPlacement;
import '../../data/services/signature_store.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/feedback.dart';
import '../widgets/signature_pad.dart';

/// Firma elegida (PNG transparente) lista para estampar.
class SignatureSelection {
  SignatureSelection(this.png) : aspectRatio = _aspect(png);

  final Uint8List png;

  /// Ancho / alto.
  final double aspectRatio;

  static double _aspect(Uint8List png) {
    final info = img.PngDecoder().startDecode(png);
    if (info == null || info.height == 0) return 3;
    return info.width / info.height;
  }
}

/// Tintas disponibles.
const signatureInks = <(String, Color)>[
  ('Negro', Color(0xFF111827)),
  ('Azul', Color(0xFF1D4ED8)),
  ('Rojo', Color(0xFFB91C1C)),
];

/// Abre el lienzo de firma. Devuelve la firma dibujada o elegida.
Future<SignatureSelection?> pickSignature(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<SignatureSelection>(fullscreenDialog: true, builder: (_) => const SignatureScreen()),
  );
}

/// Lienzo de firma con tinta seleccionable y firmas guardadas.
class SignatureScreen extends ConsumerStatefulWidget {
  const SignatureScreen({super.key});

  @override
  ConsumerState<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends ConsumerState<SignatureScreen> {
  final _controller = SignatureController(color: signatureInks.first.$2);
  List<SavedSignature> _saved = const [];
  bool _remember = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final saved = await ref.read(signatureStoreProvider).list();
      if (mounted) setState(() => _saved = saved);
    } catch (_) {
      // Sin firmas guardadas: el lienzo sigue funcionando.
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _useDrawn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _controller.toPng();
      if (png == null) {
        if (mounted) showAppSnack(context, 'Dibuja tu firma primero', error: true);
        return;
      }
      if (_remember) await ref.read(signatureStoreProvider).save(png);
      if (mounted) Navigator.pop(context, SignatureSelection(png));
    } catch (e) {
      if (mounted) showAppSnack(context, errorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useSaved(SavedSignature s) async {
    final png = await s.read();
    if (mounted) Navigator.pop(context, SignatureSelection(png));
  }

  Future<void> _deleteSaved(SavedSignature s) async {
    await ref.read(signatureStoreProvider).delete(s);
    await _loadSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tu firma'),
        actions: [
          ListenableBuilder(
            listenable: _controller,
            builder: (_, _) => IconButton(
              tooltip: 'Deshacer trazo',
              onPressed: _controller.isEmpty ? null : _controller.undo,
              icon: const Icon(Symbols.undo),
            ),
          ),
          ListenableBuilder(
            listenable: _controller,
            builder: (_, _) => TextButton(
              onPressed: _controller.isEmpty ? null : _controller.clear,
              child: const Text('Limpiar'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('TINTA',
                      style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant, letterSpacing: 1.1)),
                  const SizedBox(width: AppSpacing.sm),
                  ListenableBuilder(
                    listenable: _controller,
                    builder: (_, _) => Row(
                      children: [
                        for (final (name, color) in signatureInks)
                          Padding(
                            padding: const EdgeInsets.only(right: AppSpacing.xs),
                            child: _InkSwatch(
                              name: name,
                              color: color,
                              selected: _controller.color == color,
                              onTap: () => _controller.color = color,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLowest,
                    borderRadius: AppRadius.xlAll,
                    border: Border.all(color: AppColors.border),
                    boxShadow: AppShadows.card,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned(
                        left: AppSpacing.lg,
                        right: AppSpacing.lg,
                        bottom: 56,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Symbols.close, size: 18, color: AppColors.outline),
                            Container(height: 1.5, color: AppColors.outlineVariant),
                            const SizedBox(height: 6),
                            ListenableBuilder(
                              listenable: _controller,
                              builder: (_, _) => Text(
                                _controller.isEmpty ? 'Firma aquí con el dedo' : '',
                                style: AppTypography.bodySm.copyWith(color: AppColors.outline),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned.fill(child: SignaturePad(controller: _controller)),
                    ],
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _remember,
                onChanged: (v) => setState(() => _remember = v ?? true),
                title: Text('Guardar para reutilizarla',
                    style: AppTypography.bodyMd.copyWith(color: AppColors.onSurface)),
              ),
              if (_saved.isNotEmpty) ...[
                Text('FIRMAS GUARDADAS',
                    style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant, letterSpacing: 1.1)),
                const SizedBox(height: AppSpacing.xs),
                SizedBox(
                  height: 72,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _saved.length,
                    separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
                    itemBuilder: (_, i) => _SavedSignatureTile(
                      signature: _saved[i],
                      onTap: () => _useSaved(_saved[i]),
                      onDelete: () => _deleteSaved(_saved[i]),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              SizedBox(
                width: double.infinity,
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (_, _) => FilledButton.icon(
                    onPressed: _controller.isEmpty || _busy ? null : _useDrawn,
                    icon: const Icon(Symbols.check),
                    label: const Text('Usar esta firma'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InkSwatch extends StatelessWidget {
  const _InkSwatch({required this.name, required this.color, required this.selected, required this.onTap});

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: 'Tinta $name',
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: AnimatedContainer(
            duration: AppDurations.fast,
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: selected ? AppColors.brandBlue : Colors.transparent, width: 3),
              boxShadow: selected ? AppShadows.primaryGlow : null,
            ),
            child: selected ? const Icon(Symbols.check, size: 16, color: Colors.white) : null,
          ),
        ),
      );
}

class _SavedSignatureTile extends StatelessWidget {
  const _SavedSignatureTile({required this.signature, required this.onTap, required this.onDelete});

  final SavedSignature signature;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Usar firma guardada',
        child: GestureDetector(
          onTap: onTap,
          onLongPress: onDelete,
          child: Container(
            width: 132,
            padding: const EdgeInsets.all(AppSpacing.xs),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: AppRadius.lgAll,
              border: Border.all(color: AppColors.border),
            ),
            child: Stack(
              children: [
                Positioned.fill(child: Image.file(File(signature.path), fit: BoxFit.contain)),
                Positioned(
                  right: -6,
                  top: -6,
                  child: IconButton(
                    tooltip: 'Eliminar firma',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDelete,
                    icon: const Icon(Symbols.close, size: 16, color: AppColors.outline),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Coloca la firma sobre la página: arrastrar para mover, deslizador para
/// el tamaño. Devuelve la posición normalizada.
class SignaturePlacementScreen extends StatefulWidget {
  const SignaturePlacementScreen({
    super.key,
    required this.signature,
    required this.pageAspectRatio,
    this.imagePath,
    this.pageLabel,
    this.hint = 'Arrastra la firma hasta su lugar y ajusta el tamaño.',
  });

  /// Instrucción bajo la barra superior.
  final String hint;

  final SignatureSelection signature;

  /// Ancho / alto de la página.
  final double pageAspectRatio;

  /// Imagen de fondo (página escaneada) o `null` para una hoja en blanco.
  final String? imagePath;
  final String? pageLabel;

  @override
  State<SignaturePlacementScreen> createState() => _SignaturePlacementScreenState();
}

class _SignaturePlacementScreenState extends State<SignaturePlacementScreen> {
  StampPlacement _p = StampPlacement.bottomRight;

  double get _heightFraction => _p.width / widget.signature.aspectRatio * widget.pageAspectRatio;

  void _move(Offset delta, Size page) {
    final maxLeft = 1 - _p.width, maxTop = 1 - _heightFraction;
    setState(() {
      _p = StampPlacement(
        left: (_p.left + delta.dx / page.width).clamp(0.0, maxLeft < 0 ? 0.0 : maxLeft),
        top: (_p.top + delta.dy / page.height).clamp(0.0, maxTop < 0 ? 0.0 : maxTop),
        width: _p.width,
      );
    });
  }

  void _resize(double width) {
    setState(() {
      final h = width / widget.signature.aspectRatio * widget.pageAspectRatio;
      _p = StampPlacement(
        left: _p.left.clamp(0.0, (1 - width).clamp(0.0, 1.0)),
        top: _p.top.clamp(0.0, (1 - h).clamp(0.0, 1.0)),
        width: width,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pageLabel ?? 'Colocar firma'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _p),
            child: const Text('Estampar'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
              child: Text(
                widget.hint,
                style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: widget.pageAspectRatio,
                    child: LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      return DecoratedBox(
                        decoration: const BoxDecoration(color: Colors.white, boxShadow: AppShadows.card),
                        child: Stack(
                          children: [
                            if (widget.imagePath != null)
                              Positioned.fill(
                                child: Image.file(
                                  File(widget.imagePath!),
                                  fit: BoxFit.fill,
                                  // Resolución de pantalla, no la foto completa.
                                  cacheWidth: (MediaQuery.sizeOf(context).width *
                                          MediaQuery.devicePixelRatioOf(context))
                                      .round(),
                                ),
                              ),
                            Positioned(
                              left: _p.left * size.width,
                              top: _p.top * size.height,
                              width: _p.width * size.width,
                              height: _heightFraction * size.height,
                              child: GestureDetector(
                                onPanUpdate: (d) => _move(d.delta, size),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border.all(color: AppColors.brandBlue, width: 1.5),
                                    color: AppColors.brandBlue.withValues(alpha: 0.06),
                                  ),
                                  child: Image.memory(widget.signature.png, fit: BoxFit.fill),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  const Icon(Symbols.photo_size_select_small, color: AppColors.onSurfaceVariant),
                  Expanded(
                    child: Slider(
                      value: _p.width,
                      min: 0.12,
                      max: 0.9,
                      label: 'Tamaño',
                      onChanged: _resize,
                    ),
                  ),
                  const Icon(Symbols.photo_size_select_large, color: AppColors.onSurfaceVariant),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, _p),
                  icon: const Icon(Symbols.approval),
                  label: const Text('Estampar firma'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
