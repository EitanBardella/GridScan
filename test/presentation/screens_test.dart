import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/presentation/widgets/gridscan_logo.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/screens/camera_screen.dart';
import 'package:gridscan/presentation/screens/document_detail_screen.dart';
import 'package:gridscan/presentation/screens/files_screen.dart';
import 'package:gridscan/presentation/screens/folder_screen.dart';
import 'package:gridscan/presentation/screens/main_shell.dart';
import 'package:gridscan/presentation/screens/page_editor_screen.dart';
import 'package:gridscan/presentation/screens/settings_screen.dart';
import 'package:gridscan/presentation/screens/tools_screen.dart';
import 'package:gridscan/presentation/widgets/app_bars.dart';
import 'package:gridscan/presentation/widgets/common.dart';
import 'package:gridscan/presentation/widgets/document_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

void main() {
  late AppHarness h;

  setUpAll(loadRealFonts);
  setUp(() async => h = await AppHarness.create());

  Future<List<DocumentProject>> docs(WidgetTester tester) async =>
      (await tester.runAsync(() => h.container.read(documentsProvider(allDocumentsQuery).future)))!;

  testWidgets('MainShell: Inicio muestra recientes y la barra navega entre pestañas', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const MainShell()));
    await tester.pump();

    expect(find.text('Escanear nuevo documento'), findsOneWidget);
    expect(find.text('Archivos recientes'), findsOneWidget);
    expect(find.text('Contrato de Alquiler 2025'), findsOneWidget);
    expect(find.textContaining('4 págs'), findsWidgets);
    expect(find.byType(GridScanLogo).hitTestable(), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Herramientas'));
    await tester.pump();
    expect(find.text('Extraer Texto (OCR)'), findsOneWidget);
    expect(find.byType(GridScanLogo).hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Proteger PDF'),
      300,
      scrollable: find.descendant(of: find.byType(ToolsScreen), matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Unir PDF'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Archivos'));
    await tester.pump();
    expect(find.text('Carpetas Clave'), findsOneWidget);
    expect(find.byType(GridScanLogo).hitTestable(), findsOneWidget);
    expect(find.text('Universidad'), findsWidgets);
    expect(find.text('Sin clasificar'), findsWidgets);

    await tester.tap(find.bySemanticsLabel('Ajustes'));
    await tester.pump();
    expect(find.byType(GridScanLogo).hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cargar datos de ejemplo'),
      300,
      scrollable: find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Cargar datos de ejemplo'), findsOneWidget);
  });

  testWidgets('Inicio: el menú contextual ofrece las acciones del documento', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const MainShell()));
    await tester.pump();

    final more = find.byTooltip('Opciones de archivo').first;
    await tester.ensureVisible(more);
    await tester.pump();
    await tester.tap(more);
    await tester.pumpAndSettle();
    for (final label in ['Abrir', 'Renombrar', 'Mover a carpeta', 'Exportar PDF', 'Eliminar']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('Archivos: alterna entre lista y grilla', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const MainShell(initialTab: ShellTab.files)));
    await tester.pump();

    final scrollable = find.descendant(of: find.byType(FilesScreen), matching: find.byType(Scrollable)).first;
    final recibo = find.text('Recibo_Supermercado');
    await tester.scrollUntilVisible(recibo, 300, scrollable: scrollable);
    expect(find.ancestor(of: recibo, matching: find.byType(FileDocumentTile)), findsOneWidget);

    final gridToggle = find.bySemanticsLabel('Vista de grilla');
    await tester.scrollUntilVisible(gridToggle, -300, scrollable: scrollable);
    await tester.tap(gridToggle);
    await tester.pump();
    await tester.scrollUntilVisible(recibo, 300, scrollable: scrollable);
    expect(find.ancestor(of: recibo, matching: find.byType(DocumentGridTile)), findsOneWidget);
    expect(find.byType(FileDocumentTile), findsNothing);
  });

  testWidgets('Carpeta: muestra cabecera y sus documentos', (tester) async {
    AppHarness.phoneViewport(tester);
    final personal = (await docs(tester)).firstWhere((d) => d.title.startsWith('Contrato')).folderId!;
    await h.prefetch(tester, folderIds: [personal]);
    await tester.pumpWidget(h.app(FolderScreen(folderId: personal)));
    await tester.pump();

    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Contrato de Alquiler 2025'), findsOneWidget);
    expect(find.text('DNI Anverso y Reverso'), findsOneWidget);
  });

  testWidgets('Detalle: miniaturas reordenables; tocar una página abre su editor', (tester) async {
    AppHarness.phoneViewport(tester);
    final contrato = (await docs(tester)).firstWhere((d) => d.title.startsWith('Contrato'));
    await tester.runAsync(() => h.container.read(documentProvider(contrato.id).future));
    await tester.pumpWidget(h.app(DocumentDetailScreen(documentId: contrato.id)));
    await tester.pump();

    expect(find.text('Página 1'), findsOneWidget);
    expect(find.byType(ReorderableListView), findsOneWidget);
    for (final t in ['Compartir', 'Exportar PDF']) {
      expect(find.bySemanticsLabel(t), findsOneWidget, reason: t);
    }
    // La lista solo decodifica miniaturas, a tamaño acotado.
    for (final image in tester.widgetList<Image>(find.byType(Image))) {
      final provider = image.image;
      expect(provider, isA<ResizeImage>());
      final file = ((provider as ResizeImage).imageProvider as FileImage).file.path;
      expect(contrato.pages.any((p) => p.thumbnailPath == file), isTrue, reason: file);
    }

    await tester.tap(find.text('Página 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PageEditorScreen), findsOneWidget);
    expect(find.text('Página 2 de ${contrato.pageCount}'), findsOneWidget);
    for (final t in ['Recortar', 'Girar', 'Filtros', 'OCR', 'Firmar']) {
      expect(find.bySemanticsLabel(t), findsOneWidget, reason: t);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cámara: sin controles decorativos y una sola fila de controles', (tester) async {
    AppHarness.phoneViewport(tester);
    await tester.pumpWidget(h.app(const CameraScreen()));
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, const Color(0xFF090D16));
    for (final fake in ['4K HDR', 'Auto bordes', 'Documento fijado (99.8%)']) {
      expect(find.textContaining(fake), findsNothing, reason: fake);
    }
    expect(find.bySemanticsLabel(RegExp('^Flash')), findsNothing);

    // Barra superior: solo cerrar y título.
    expect(find.bySemanticsLabel('Cerrar cámara'), findsOneWidget);
    expect(find.text('Nuevo escaneo'), findsOneWidget);

    // Los cuatro modos visibles en una píldora horizontal.
    final modeYs = [
      for (final m in ['Documento', 'DNI / Tarjeta', 'Libro', 'Lote']) tester.getCenter(find.text(m)).dy,
    ];
    for (final y in modeYs) {
      expect(y, closeTo(modeYs.first, 1));
    }

    // Debajo: Importar · obturador · pila comparten fila.
    final ys = [
      for (final f in [
        find.bySemanticsLabel('Importar'),
        find.bySemanticsLabel('Capturar'),
        find.bySemanticsLabel(RegExp('^Guardar 0 páginas')),
      ])
        tester.getCenter(f.first).dy,
    ];
    for (final y in ys) {
      expect(y, closeTo(ys.first, 12));
      expect(y, greaterThan(modeYs.first));
    }
    final xs = [
      for (final l in ['Importar', 'Capturar']) tester.getCenter(find.bySemanticsLabel(l)).dx,
      tester.getCenter(find.bySemanticsLabel(RegExp('^Guardar 0 páginas'))).dx,
    ];
    expect(xs, orderedEquals([...xs]..sort()));
    expect(find.text('0 Págs'), findsOneWidget);

    await tester.tap(find.text('DNI / Tarjeta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Anverso: encuadra la tarjeta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Herramientas: solo funciones reales y selector Lista / 2 / 3 columnas', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(ToolsScreen(onOpenCamera: (_) {})));
    await tester.pump();

    for (final gone in ['PDF a Word', 'QR y Barras', 'Lector QR', 'IA local activa']) {
      expect(find.textContaining(gone), findsNothing, reason: gone);
    }
    expect(find.bySemanticsLabel('Perfil'), findsNothing);

    Finder card(String name) => find.ancestor(of: find.text(name), matching: find.byType(Pressable)).first;
    final listWidth = tester.getSize(card('Unir PDF')).width;

    await tester.tap(find.bySemanticsLabel('Cuadrícula de 2 columnas'));
    await tester.pump();
    final w2 = tester.getSize(card('Unir PDF')).width;
    expect(w2, lessThan(listWidth * 0.6));

    await tester.tap(find.bySemanticsLabel('Cuadrícula de 3 columnas'));
    await tester.pump();
    expect(tester.getSize(card('Unir PDF')).width, lessThan(w2 * 0.8));
    expect(tester.takeException(), isNull);

    await tester.tap(find.bySemanticsLabel('Vista de lista'));
    await tester.pump();
    expect(tester.getSize(card('Unir PDF')).width, listWidth);
  });

  testWidgets('Ajustes: sin perfil ni nube, tarjeta de modo offline', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const SettingsScreen()));
    await tester.pump();

    expect(find.text('Procesamiento local activo'), findsOneWidget);
    for (final gone in ['Sincronización en la Nube', 'Perfil local', 'PRO', 'Bloqueo Biométrico', 'Calidad de imagen']) {
      expect(find.textContaining(gone), findsNothing, reason: gone);
    }
    expect(find.bySemanticsLabel('Perfil'), findsNothing);
  });
}
