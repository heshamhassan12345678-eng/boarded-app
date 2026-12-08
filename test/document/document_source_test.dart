import 'package:boarded/document/document_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the kind of a document comes from its extension, in any case', () {
    expect(documentKindOf('a/B.PPTX'), DocumentKind.slides);
    for (final name in ['s.ppsx', 't.potx', 'm.pptm']) {
      expect(documentKindOf(name), DocumentKind.slides, reason: name);
    }
    expect(documentKindOf('/x/worksheet.pdf'), DocumentKind.pdf);
    expect(documentKindOf('old.ppt'), DocumentKind.oldPowerPoint);
    expect(documentKindOf('letter.docx'), isNull);
    expect(documentKindOf('no-extension'), isNull);
    expect(documentExtensions, ['pdf', 'pptx', 'ppsx', 'potx', 'pptm', 'ppt']);
  });

  test('an old .ppt is not opened: it asks for a .pptx', () async {
    await expectLater(
      openDocument('/lessons/week 3.ppt'),
      throwsA(
        isA<OldPowerPointException>().having(
          (e) => e.message,
          'message',
          'This is an old PowerPoint file (.ppt). Open it in PowerPoint and '
              'save it as .pptx.',
        ),
      ),
    );
  });
}
