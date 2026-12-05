import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/services/processing_service.dart' show NormalizedRect;
import '../widgets/dialogs.dart';

/// Censurar: el usuario coloca uno o varios rectángulos negros sobre datos
/// sensibles. Devuelve las zonas (fracciones de la imagen) tras confirmar
/// que la operación es irreversible.
class RedactScreen extends StatefulWidget {
  const RedactScreen({super.key, required this.imagePath, required this.aspectRatio, this.pageLabel});

  final String imagePath;

  /// Ancho / alto de la imagen.
  final double aspectRatio;
  final String? pageLabel;

  @override
  State<RedactScreen> createState() => _RedactScreenState();
}

class _RedactScreenState extends State<RedactScreen> {
  static const double _minSide = 0.02;
  final List<Rect> _areas = []; // normalizadas (0–1)
  int? _selected;

  void _add() {
    setState(() {
      // Cada zona nueva aparece un poco más abajo para no taparse.
      final top = (0.2 + 0.1 * _areas.length) % 0.8;
      _areas.add(Rect.fromLTWH(0.15, top, 0.7, 0.07));
      _selected = _areas.length - 1;
    });
  }

  void _move(int i, Offset delta, Size page) {
    final r = _areas[i];
    final dx = (delta.dx / page.width).clamp(-r.left, 1 - r.right);
    final dy = (delta.dy / page.height).clamp(-r.top, 1 - r.bottom);
    setState(() => _areas[i] = r.shift(Offset(dx, dy)));
  }

  void _resize(int i, Offset delta, Size page) {
    final r = _areas[i];
    final right = (r.right + delta.dx / page.width).clamp(r.left + _minSide, 1.0);
    final bottom = (r.bottom + delta.dy / page.height).clamp(r.top + _minSide, 1.0);
    setState(() => _areas[i] = Rect.fromLTRB(r.left, r.top, right, bottom));
  }

  Future<void> _confirm() async {
    final ok = await showConfirmDialog(
      context,
      title: '¿Censurar ${_areas.length == 1 ? '1 zona' : '${_areas.length} zonas'}?',
      message: 'Los píxeles se reemplazan por negro de forma permanente, también en la imagen original, '
          'y se borra el texto OCR de la página. No se puede deshacer.',
      confirmLabel: 'Censurar',
    );
    if (!ok || !mounted) return;
    Navigator.pop(context, [for (final r in _areas) NormalizedRect(r.left, r.top, r.width, r.height)]);
  }

  @override
  Widget build(BuildContext context) {
    final cacheWidth = (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).round();
    return Scaffold(
      backgroundColor: AppColors.surfaceContainerLow,
      appBar: AppBar(
        title: Text(widget.pageLabel ?? 'Censurar'),
        actions: [
          TextButton(onPressed: _areas.isEmpty ? null : _confirm, child: const Text('Aplicar')),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
              child: Text(
                'Añade zonas negras sobre DNI, tarjetas o direcciones. Arrastra para moverlas y usa la esquina para cambiar su tamaño.',
                style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: widget.aspectRatio,
                    child: LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      return GestureDetector(
                        onTap: () => setState(() => _selected = null),
                        child: DecoratedBox(
                          decoration: const BoxDecoration(color: Colors.white, boxShadow: AppShadows.card),
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Image.file(File(widget.imagePath), fit: BoxFit.fill, cacheWidth: cacheWidth),
                              ),
                              for (final (i, r) in _areas.indexed) _box(i, r, size),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _add,
                      icon: const Icon(Symbols.add_box, size: 18),
                      label: const Text('Añadir zona', maxLines: 1, softWrap: false),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _areas.isEmpty ? null : _confirm,
                      style: FilledButton.styleFrom(backgroundColor: AppColors.inverseSurface),
                      icon: const Icon(Symbols.ink_eraser, size: 18),
                      label: Text(
                        _areas.isEmpty ? 'Censurar' : 'Censurar (${_areas.length})',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box(int i, Rect r, Size page) {
    final selected = i == _selected;
    return Positioned(
      left: r.left * page.width,
      top: r.top * page.height,
      width: r.width * page.width,
      height: r.height * page.height,
      child: Semantics(
        label: 'Zona censurada ${i + 1}',
        child: GestureDetector(
          onTap: () => setState(() => _selected = i),
          onPanStart: (_) => setState(() => _selected = i),
          onPanUpdate: (d) => _move(i, d.delta, page),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    border: Border.all(color: selected ? AppColors.brandBlue : Colors.black, width: 2),
                  ),
                ),
              ),
              if (selected) ...[
                // Quitar zona.
                Positioned(
                  right: -14,
                  top: -14,
                  child: _Handle(
                    icon: Symbols.close,
                    label: 'Quitar zona ${i + 1}',
                    onTap: () => setState(() {
                      _areas.removeAt(i);
                      _selected = null;
                    }),
                  ),
                ),
                // Redimensionar desde la esquina inferior derecha.
                Positioned(
                  right: -14,
                  bottom: -14,
                  child: GestureDetector(
                    onPanUpdate: (d) => _resize(i, d.delta, page),
                    child: const _Handle(icon: Symbols.open_in_full, label: 'Cambiar tamaño'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: AppColors.brandBlue,
              shape: BoxShape.circle,
              boxShadow: AppShadows.card,
            ),
            child: Icon(icon, size: 16, color: AppColors.onPrimary),
          ),
        ),
      );
}
