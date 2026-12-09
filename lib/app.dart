import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'board/board_screen.dart';
import 'health/health.dart';
import 'drawing/image_library.dart';
import 'more/insert_image.dart';
import 'pdf/pdf_library.dart';
import 'pdf/pdf_notes_store.dart';
import 'storage/board_store.dart';
import 'storage/settings_store.dart';
import 'theme.dart';
import 'document/document_source.dart';

class BoardedApp extends StatefulWidget {
  const BoardedApp({
    super.key,
    this.store,
    this.exitApp,
    this.settings,
    this.images,
    this.pickImage,
    this.pdfLibrary,
    this.pdfOpener,
    this.pdfNotes,
    this.random,
    this.health,
  });

  /// Where the board is kept; the app's data folder unless a test passes its own.
  final BoardStore? store;

  /// Closes the app (computers); tests pass their own.
  final Future<void> Function()? exitApp;

  /// Settings, pictures and the picture chooser; tests pass their own.
  final SettingsStore? settings;
  final ImageLibrary? images;
  final Future<PickedImage?> Function()? pickImage;

  /// PDF mode; tests pass their own.
  final PdfLibrary? pdfLibrary;
  final DocumentOpener? pdfOpener;
  final PdfNotesStore? pdfNotes;

  /// The dice and the name picker; tests pass a seeded one so screenshots repeat.
  final math.Random? random;

  /// The black box (freezes and crashes); none in tests.
  final Health? health;

  @override
  State<BoardedApp> createState() => _BoardedAppState();
}

class _BoardedAppState extends State<BoardedApp> {
  /// "Show speed" in the menu: frame times drawn over the app.
  final ValueNotifier<bool> _speedMeter = ValueNotifier(false);

  @override
  void dispose() {
    _speedMeter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _speedMeter,
    builder: (context, showSpeed, _) => MaterialApp(
      title: 'Boarded',
      debugShowCheckedModeBanner: false,
      showPerformanceOverlay: showSpeed,
      theme: boardedTheme(),
      home: BoardScreen(
        store: widget.store ?? FileBoardStore(),
        exitApp: widget.exitApp,
        settings: widget.settings,
        images: widget.images,
        pickImage: widget.pickImage,
        pdfLibrary: widget.pdfLibrary,
        pdfOpener: widget.pdfOpener,
        pdfNotes: widget.pdfNotes,
        random: widget.random,
        speedMeter: _speedMeter,
        health: widget.health,
      ),
    ),
  );
}
