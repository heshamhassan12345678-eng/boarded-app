import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';
import 'board_document.dart';

/// Bottom right: previous / next page.
/// Before page 1 there is nothing (the button is dimmed); after the last page, next makes a new one.
class PageSwitcher extends StatelessWidget {
  const PageSwitcher({super.key, required this.document});

  final BoardDocument document;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: document,
    builder: (context, _) {
      final first = document.pageIndex == 0;
      final last = document.pageIndex == document.pageCount - 1;
      return Pill(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PillButton(
              key: const ValueKey('page-previous'),
              icon: 'page_previous',
              tooltip: 'Previous page',
              onPressed: first ? null : document.previousPage,
            ),
            Semantics(
              label: 'Page ${document.pageIndex + 1} of ${document.pageCount}',
              excludeSemantics: true,
              child: Text(
                '${document.pageIndex + 1} / ${document.pageCount}',
                key: const ValueKey('page-number'),
                style: const TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            PillButton(
              key: const ValueKey('page-next'),
              icon: 'page_next',
              tooltip: last ? 'New page' : 'Next page',
              onPressed: document.nextPage,
            ),
          ],
        ),
      );
    },
  );
}
