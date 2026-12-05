import 'package:material_ui/material_ui.dart';

import 'board/board_screen.dart';
import 'drawing/image_library.dart';
import 'more/insert_image.dart';
import 'pdf/pdf_library.dart';
import 'pdf/pdf_notes_store.dart';
import 'pdf/pdf_source.dart';
import 'storage/board_store.dart';
import 'storage/settings_store.dart';
import 'theme.dart';

class BoardedApp extends StatelessWidget {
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
  final PdfOpener? pdfOpener;
  final PdfNotesStore? pdfNotes;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Boarded',
    debugShowCheckedModeBanner: false,
    theme: boardedTheme(),
    home: BoardScreen(
      store: store ?? FileBoardStore(),
      exitApp: exitApp,
      settings: settings,
      images: images,
      pickImage: pickImage,
      pdfLibrary: pdfLibrary,
      pdfOpener: pdfOpener,
      pdfNotes: pdfNotes,
    ),
  );
}
