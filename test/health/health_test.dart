import 'dart:io';

import 'package:boarded/app.dart';
import 'package:boarded/health/app_version.dart';
import 'package:boarded/health/health.dart';
import 'package:boarded/health/health_log.dart';
import 'package:boarded/storage/board_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Android's answers, without Android.
class FakeNative extends HealthNative {
  FakeNative({this.exitList = const [], this.safe});
  final List<AppExit> exitList;
  bool? safe;

  @override
  Future<Map<String, String>> device() async => {'device': 'Test board'};
  @override
  Future<List<AppExit>> exits() async => exitList;
  @override
  Future<String> systemLog() async => 'E/flutter: system line';
  @override
  Future<bool?> safeGraphics() async => safe;
  @override
  Future<void> setSafeGraphics(bool on) async => safe = on;
  @override
  bool get canSwitchGraphics => safe != null;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('health'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('the app version is the one in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final v = RegExp(r'^version: (\S+)', multiLine: true).firstMatch(pubspec);
    expect(appVersion, v!.group(1));
  });

  group('HealthLog', () {
    test('a new session keeps the last one as the previous log', () {
      final a = HealthLog(dir);
      expect(a.start(['pid 1']), isNull);
      a.write('BEAT', 'one');
      a.close();
      final b = HealthLog(dir);
      final last = b.start(['pid 2']);
      expect(last, contains('START pid 1'));
      expect(last, contains('BEAT one'));
      expect(b.previous.readAsStringSync(), last);
      expect(b.read(), contains('START pid 2'));
      expect(b.read(), isNot(contains('BEAT one')));
      b.close();
    });

    test('the same error is counted, and errors stop at the limit', () {
      final log = HealthLog(dir)..start([]);
      for (var i = 0; i < 25; i++) {
        log.error('same');
      }
      for (var i = 0; i < 100; i++) {
        log.error('error $i');
      }
      final text = log.read();
      expect(' ERROR same'.allMatches(text), hasLength(1));
      expect(text, contains('the same error again (10 times)'));
      expect(
        ' ERROR error '.allMatches(text),
        hasLength(HealthLog.maxErrors - 1),
      );
      log.close();
    });

    test('a full log keeps its newer half', () {
      final log = HealthLog(dir, maxBytes: 4000)..start(['pid 9']);
      for (var i = 0; i < 400; i++) {
        log.write('BEAT', 'line $i');
      }
      final text = log.read();
      expect(text.length, lessThanOrEqualTo(4000));
      expect(text, contains('[older lines dropped]'));
      expect(text, contains('BEAT line 399'));
      expect(text, isNot(contains('BEAT line 0\n')));
      log.close();
    });
  });

  group('LastSession', () {
    String log(List<String> lines) => lines.join('\n');
    final t0 = DateTime(2026, 12, 9, 10, 0, 0);
    String at(int s) {
      final t = t0.add(Duration(seconds: s));
      String two(int n) => n.toString().padLeft(2, '0');
      return '${t.year}-${two(t.month)}-${two(t.day)} '
          '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    }

    final session = log([
      '${at(0)} START pid 42',
      '${at(1)} EVENT app resumed',
      '${at(5)} BEAT mem 200 MB',
      '${at(10)} BEAT mem 210 MB',
    ]);

    test('a quiet session that was closed in time is fine', () {
      final last = LastSession.read(session, [
        AppExit(
          pid: 42,
          time: t0.add(const Duration(seconds: 14)),
          reason: 'USER_REQUESTED',
        ),
      ]);
      expect(last.troubled, isFalse);
    });

    test('no heartbeat for a long time before it was closed: it froze', () {
      final last = LastSession.read(session, [
        AppExit(pid: 7, time: t0, reason: 'ANR'), // another run
        AppExit(
          pid: 42,
          time: t0.add(const Duration(minutes: 3)),
          reason: 'USER_REQUESTED',
        ),
      ]);
      expect(last.troubled, isTrue);
      expect(last.problems.single, startsWith('It stopped answering at'));
      expect(last.exit!.pid, 42);
    });

    test('a long gap in the background is not a freeze', () {
      final last = LastSession.read('$session\n${at(11)} EVENT app paused', [
        AppExit(
          pid: 42,
          time: t0.add(const Duration(hours: 1)),
          reason: 'OTHER',
        ),
      ]);
      expect(last.troubled, isFalse);
    });

    test('Android ending it badly, errors and stalls are all problems', () {
      final last = LastSession.read(
        '$session\n${at(12)} ERROR boom\n${at(13)} STALL touched',
        [
          AppExit(
            pid: 42,
            time: t0.add(const Duration(seconds: 14)),
            reason: 'ANR',
          ),
        ],
      );
      expect(last.problems, [
        '1 error in the app.',
        'The screen stopped changing while it was touched (1 time).',
        'Android ended it: ANR.',
      ]);
    });
  });

  group('Health', () {
    testWidgets('touched but nothing drawn for two beats: a STALL line', (
      tester,
    ) async {
      final health = Health(HealthLog(dir), native: FakeNative());
      await tester.runAsync(health.start);
      addTearDown(health.dispose);
      await tester.pumpWidget(const SizedBox());
      // Test frames are not timed, so a touch here never shows as drawn.
      await tester.tapAt(const Offset(10, 10));
      health.tick();
      expect(health.log.read(), isNot(contains(' STALL ')));
      await tester.tapAt(const Offset(10, 10));
      health.tick();
      expect(health.log.read(), contains(' STALL '));
      expect(' BEAT mem '.allMatches(health.log.read()), hasLength(2));
      // Untouched: no stall.
      health.tick();
      health.tick();
      expect(' STALL '.allMatches(health.log.read()), hasLength(1));
    });

    testWidgets('errors go into the log', (tester) async {
      // The test's own handler would fail the test: a quiet one underneath.
      final testHandler = FlutterError.onError;
      FlutterError.onError = (_) {};
      final health = Health(HealthLog(dir), native: FakeNative());
      await tester.runAsync(health.start);
      FlutterError.reportError(
        FlutterErrorDetails(exception: StateError('broken paint')),
      );
      health.dispose();
      FlutterError.onError = testHandler;
      expect(health.log.read(), contains('ERROR Bad state: broken paint'));
    });

    testWidgets(
      'troubled last time: the app offers the report; the menu copies it',
      (tester) async {
        // The last session froze: heartbeats stopped minutes before it closed.
        final first = HealthLog(dir)..start(['pid 42']);
        first.write('EVENT', 'app resumed');
        first.write('BEAT', 'mem 1 MB');
        first.close();
        final native = FakeNative(
          safe: false,
          exitList: [
            AppExit(
              pid: 42,
              time: DateTime.now().add(const Duration(minutes: 5)),
              reason: 'USER_REQUESTED',
            ),
          ],
        );
        final health = Health(HealthLog(dir), native: native);
        await tester.runAsync(health.start);
        addTearDown(health.dispose);
        expect(health.last.troubled, isTrue);

        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          BoardedApp(store: MemoryBoardStore(), health: health),
        );
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('trouble-notice')), findsOneWidget);
        expect(find.text('Copy crash report'), findsOneWidget);

        // The actions menu: Crash report, with the safe graphics switch.
        await tester.tap(find.byKey(const ValueKey('actions-handle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('action-crash-report')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('crash-report')), findsOneWidget);
        expect(find.textContaining('It stopped answering'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('safe-graphics')));
        await tester.pumpAndSettle();
        expect(native.safe, isTrue);

        await tester.tap(find.byKey(const ValueKey('copy-crash-report')));
        await tester.pumpAndSettle();
        expect(copied, isNotNull);
        expect(copied, contains('Boarded crash report'));
        expect(copied, contains('device: Test board'));
        expect(copied, contains('It stopped answering'));
        expect(copied, contains('== Last session =='));
        expect(copied, contains('START pid 42'));
        expect(copied, contains('safe graphics on (next start)'));
        expect(copied, contains('E/flutter: system line'));
        expect(find.textContaining('Crash report copied'), findsOneWidget);
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('a good last session: no notice', (tester) async {
      final health = Health(HealthLog(dir), native: FakeNative());
      await tester.runAsync(health.start);
      addTearDown(health.dispose);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BoardedApp(store: MemoryBoardStore(), health: health),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('trouble-notice')), findsNothing);
    });
  });
}
