import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'health/health.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The black box: a log of what the app does, for freezes and crashes.
  final health = await Health.open();
  try {
    await health?.start();
  } catch (e) {
    debugPrint('Boarded: the health log could not start ($e).');
  }
  runApp(BoardedApp(health: health));
}
