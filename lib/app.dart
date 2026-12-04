import 'package:material_ui/material_ui.dart';

import 'board/board_screen.dart';
import 'theme.dart';

class BoardedApp extends StatelessWidget {
  const BoardedApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Boarded App',
    debugShowCheckedModeBanner: false,
    theme: boardedTheme(),
    home: const BoardScreen(),
  );
}
