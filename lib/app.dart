import 'package:material_ui/material_ui.dart';

import 'board/board_screen.dart';
import 'drawing/image_library.dart';
import 'more/insert_image.dart';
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
  });

  /// Where the board is kept; the app's data folder unless a test passes its own.
  final BoardStore? store;

  /// Closes the app (computers); tests pass their own.
  final Future<void> Function()? exitApp;

  /// Settings, pictures and the picture chooser; tests pass their own.
  final SettingsStore? settings;
  final ImageLibrary? images;
  final Future<PickedImage?> Function()? pickImage;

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
    ),
  );
}
