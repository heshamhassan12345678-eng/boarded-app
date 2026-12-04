import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tools/tool.dart';
import '../tools/toolbar.dart';
import '../widgets/controls.dart';
import 'actions_menu.dart';
import 'board_document.dart';
import 'page_switcher.dart';

/// The main board (concept: "First: Main Board").
class BoardScreen extends StatefulWidget {
  const BoardScreen({super.key});

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _document = BoardDocument();
  final _tools = ToolController();

  @override
  void dispose() {
    _document.dispose();
    _tools.dispose();
    super.dispose();
  }

  void _openPdfMode() {
    Navigator.of(context).pop(); // close the actions menu
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PDF mode arrives in the next beta.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffold,
      backgroundColor: BoardedColors.board,
      endDrawer: ActionsDrawer(onPdfMode: _openPdfMode),
      drawerEdgeDragWidth: 28,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(
              child: ColoredBox(color: BoardedColors.board),
            ),
            Positioned(
              left: 12,
              top: 12,
              bottom: 76, // keep clear of the zoom and undo/redo pills
              child: Center(child: Toolbar(tools: _tools)),
            ),
            const Positioned(
              left: 12,
              bottom: 12,
              child: Row(
                children: [
                  ZoomPill(zoom: 1),
                  SizedBox(width: 10),
                  UndoRedoPill(),
                ],
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: PageSwitcher(document: _document),
            ),
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: ActionsHandle(
                  onOpen: () => _scaffold.currentState!.openEndDrawer(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
