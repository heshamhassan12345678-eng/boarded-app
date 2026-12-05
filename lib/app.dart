import 'package:material_ui/material_ui.dart';

import 'board/board_screen.dart';
import 'storage/board_store.dart';
import 'theme.dart';

class BoardedApp extends StatelessWidget {
  const BoardedApp({super.key, this.store, this.exitApp});

  /// Where the board is kept; the app's data folder unless a test passes its own.
  final BoardStore? store;

  /// Closes the app (computers); tests pass their own.
  final Future<void> Function()? exitApp;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Boarded',
    debugShowCheckedModeBanner: false,
    theme: boardedTheme(),
    home: BoardScreen(store: store ?? FileBoardStore(), exitApp: exitApp),
  );
}
