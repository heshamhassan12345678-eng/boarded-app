import 'dart:io';
import 'dart:math' as math;

import 'package:boarded/document/document_source.dart';
import 'package:boarded/pdf/thumbnails.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_pdf.dart';

/// Opens fake PDFs slowly, counting how many are open at once.
class Opener {
  final List<String> opened = [];
  int open = 0, mostOpen = 0;

  Future<DocumentSource> call(String path) async {
    opened.add(path);
    open++;
    mostOpen = math.max(mostOpen, open);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    return _Counted(this);
  }
}

class _Counted extends FakePdf {
  _Counted(this.opener);

  final Opener opener;

  @override
  Future<void> dispose() async {
    opener.open--;
    await super.dispose();
  }
}

void main() {
  late Directory temp;
  late List<String> files;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('thumbs');
    files = [
      for (var i = 0; i < 20; i++)
        (File('${temp.path}/doc $i.pdf')..writeAsStringSync('%PDF $i')).path,
    ];
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Future<Directory?> folder() async => Directory('${temp.path}/cache');

  test('one PDF open at a time', () async {
    final opener = Opener();
    final queue = ThumbnailQueue(opener: opener.call);
    final images = await Future.wait(files.map(queue.request));
    expect(images.every((i) => i != null && i.width == 240), isTrue);
    expect(opener.mostOpen, 1);
    expect(opener.open, 0, reason: 'each PDF is closed after its picture');
    queue.dispose();
  });

  test('the newest request is drawn first', () async {
    final opener = Opener();
    final queue = ThumbnailQueue(opener: opener.call);
    final all = [for (final f in files.take(4)) queue.request(f)];
    await Future.wait(all);
    // The first starts at once; then the newest waiting one.
    expect(opener.opened, [files[0], files[3], files[2], files[1]]);
    queue.dispose();
  });

  test('cancelled tiles are never opened', () async {
    final opener = Opener();
    final queue = ThumbnailQueue(opener: opener.call);
    final a = queue.request(files[0]);
    final b = queue.request(files[1]);
    final c = queue.request(files[2]);
    queue.cancel(files[1]);
    expect(await b, isNull);
    await Future.wait([a, c]);
    expect(opener.opened, isNot(contains(files[1])));
    queue.dispose();
  });

  test('the next visit opens nothing', () async {
    final first = Opener();
    final queue = ThumbnailQueue(opener: first.call, folder: folder);
    await Future.wait(files.take(5).map(queue.request));
    queue.dispose();
    expect(first.opened, hasLength(5));

    final again = Opener();
    final next = ThumbnailQueue(opener: again.call, folder: folder);
    final images = await Future.wait(files.take(5).map(next.request));
    expect(again.opened, isEmpty);
    expect(images.every((i) => i != null && i.width == 240), isTrue);
    next.dispose();
  });

  test('a changed file gets a new picture', () async {
    final queue = ThumbnailQueue(opener: Opener().call, folder: folder);
    await queue.request(files[0]);
    queue.dispose();
    File(files[0]).setLastModifiedSync(DateTime(2031));
    final opener = Opener();
    final next = ThumbnailQueue(opener: opener.call, folder: folder);
    await next.request(files[0]);
    expect(opener.opened, [files[0]]);
    next.dispose();
  });

  test(
    'a PDF that cannot be opened gives no picture, and the rest go on',
    () async {
      final queue = ThumbnailQueue(
        opener: (path) async => path == files[1]
            ? throw const FormatException('broken')
            : FakePdf(),
      );
      final images = await Future.wait(files.take(3).map(queue.request));
      expect(images[1], isNull);
      expect(images[0], isNotNull);
      expect(images[2], isNotNull);
      queue.dispose();
    },
  );
}
