import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/controls.dart';

/// [text] as a page number from 1 to [count], or null. Western digits and both
/// kinds of Arabic-Indic digits (٣ and ۳) are read.
int? parsePageNumber(String text, int count) {
  final digits = text.trim();
  if (digits.isEmpty) return null;
  var n = 0;
  for (final c in digits.runes) {
    final int d;
    if (c >= 0x30 && c <= 0x39) {
      d = c - 0x30;
    } else if (c >= 0x660 && c <= 0x669) {
      d = c - 0x660;
    } else if (c >= 0x6F0 && c <= 0x6F9) {
      d = c - 0x6F0;
    } else {
      return null;
    }
    n = n * 10 + d;
    if (n > count) return null;
  }
  return n >= 1 ? n : null;
}

/// `‹  Page 3 / 12  ›` for a PDF, where the board has its next / new page
/// button: ‹ and › go to the page before and after; tapping the number opens
/// "Go to page".
class PdfPageButton extends StatelessWidget {
  const PdfPageButton({
    super.key,
    required this.page,
    required this.count,
    required this.onGoTo,
    this.noun = 'Page',
  });

  /// What the pages are called: "Page", or "Slide" for a PowerPoint.
  final String noun;

  /// The page shown, from 1.
  final int page;
  final int count;

  /// Called with the page to show, from 1.
  final ValueChanged<int> onGoTo;

  @override
  Widget build(BuildContext context) => Pill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PillButton(
          key: const ValueKey('pdf-page-prev'),
          icon: 'page_previous',
          tooltip: 'Previous ${noun.toLowerCase()}',
          onPressed: page > 1 ? () => onGoTo(page - 1) : null,
        ),
        Semantics(
          button: true,
          label: '$noun $page of $count. Go to ${noun.toLowerCase()}',
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('pdf-page'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _ask(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Text(
                '$noun $page / $count',
                style: const TextStyle(
                  color: BoardedColors.onPanel,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        PillButton(
          key: const ValueKey('pdf-page-next'),
          icon: 'page_next',
          tooltip: 'Next ${noun.toLowerCase()}',
          onPressed: page < count ? () => onGoTo(page + 1) : null,
        ),
      ],
    ),
  );

  Future<void> _ask(BuildContext context) async {
    final chosen = await showDialog<int>(
      context: context,
      builder: (_) => _GoToPage(count: count, noun: noun.toLowerCase()),
    );
    if (chosen != null) onGoTo(chosen);
  }
}

class _GoToPage extends StatefulWidget {
  const _GoToPage({required this.count, required this.noun});

  final String noun;

  final int count;

  @override
  State<_GoToPage> createState() => _GoToPageState();
}

class _GoToPageState extends State<_GoToPage> {
  final TextEditingController _text = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go() {
    final page = parsePageNumber(_text.text, widget.count);
    if (page == null) {
      setState(
        () => _problem = 'Type a ${widget.noun} from 1 to ${widget.count}',
      );
    } else {
      Navigator.of(context).pop(page);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: BoardedColors.panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Go to ${widget.noun}',
              style: const TextStyle(
                color: BoardedColors.onPanel,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 96,
                  child: TextField(
                    key: const ValueKey('pdf-goto-field'),
                    controller: _text,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _go(),
                    style: const TextStyle(
                      color: BoardedColors.onPanel,
                      fontSize: 20,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: BoardedColors.panelRaised,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'of ${widget.count}',
                  style: const TextStyle(
                    color: BoardedColors.onPanel,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _problem!,
                  style: const TextStyle(
                    color: Color(0xFFFF8A80),
                    fontSize: 13,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: const ValueKey('pdf-goto-go'),
                onPressed: _go,
                child: const Text('Go'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
