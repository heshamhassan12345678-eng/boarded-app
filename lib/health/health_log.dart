import 'dart:io';

import 'package:clock/clock.dart';

/// The app's black box: short dated lines in a file in the app's data folder,
/// so a freeze or crash can be looked at after the app is opened again.
///
/// Each session writes `health-current.log`; when a new session starts, the
/// last one's file becomes `health-previous.log`. Lines are written straight
/// to the file (no buffering in the app), so what was written before a freeze
/// or a crash is kept.
class HealthLog {
  HealthLog(this.folder, {this.maxBytes = 512 * 1024});

  final Directory folder;

  /// A file that grows past this keeps only its newer half.
  final int maxBytes;

  /// Error lines a session writes at most (an error repeated every frame
  /// would fill the file otherwise).
  static const int maxErrors = 40;

  File get current => File('${folder.path}/health-current.log');
  File get previous => File('${folder.path}/health-previous.log');

  RandomAccessFile? _out;
  int _size = 0;
  int _errors = 0;
  String? _lastError;
  int _repeats = 0;

  /// Starts a session with [header] lines; returns the last session's log, or
  /// null when there was none.
  String? start(List<String> header) {
    String? last;
    try {
      folder.createSync(recursive: true);
      if (current.existsSync()) {
        last = current.readAsStringSync();
        current.renameSync(previous.path);
      } else if (previous.existsSync()) {
        last = previous.readAsStringSync();
      }
    } catch (_) {
      // An unreadable old log is not worth stopping the app for.
    }
    try {
      _out = current.openSync(mode: FileMode.write);
      _size = 0;
    } catch (_) {
      _out = null;
    }
    for (final line in header) {
      write('START', line);
    }
    return last;
  }

  /// Writes one line: the time, a [kind] word (BEAT, EVENT, ERROR, STALL...)
  /// and the [text].
  void write(String kind, String text) {
    final out = _out;
    if (out == null) return;
    final line = '${_stamp(clock.now())} $kind $text\n';
    try {
      out.writeStringSync(line);
      _size += line.length;
      if (_size > maxBytes) _trim();
    } catch (_) {
      // A full disk must not take the app down.
    }
  }

  /// Writes an error, at most [maxErrors] a session; the same error again
  /// and again is counted instead of written each time.
  void error(String what, [StackTrace? stack]) {
    if (what == _lastError) {
      _repeats++;
      if (_repeats == 10 || _repeats % 100 == 0) {
        write('ERROR', 'the same error again ($_repeats times)');
      }
      return;
    }
    _lastError = what;
    _repeats = 0;
    if (_errors >= maxErrors) return;
    _errors++;
    final trace = stack == null
        ? ''
        : '\n${stack.toString().split('\n').take(12).map((l) => '    $l').join('\n')}';
    write('ERROR', '$what$trace');
  }

  /// This session's lines so far.
  String read() {
    try {
      return current.readAsStringSync();
    } catch (_) {
      return '';
    }
  }

  void _trim() {
    final out = _out!;
    out.flushSync();
    final text = current.readAsStringSync();
    final cut = text.indexOf('\n', text.length ~/ 2);
    final keep = '[older lines dropped]\n${text.substring(cut + 1)}';
    out
      ..setPositionSync(0)
      ..truncateSync(0)
      ..writeStringSync(keep);
    _size = keep.length;
  }

  void close() {
    try {
      _out?.closeSync();
    } catch (_) {}
    _out = null;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// `2026-12-09 10:42:13` (local time).
  static String _stamp(DateTime t) =>
      '${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

  /// The time at the start of a log [line], or null.
  static DateTime? timeOf(String line) {
    if (line.length < 19) return null;
    return DateTime.tryParse(line.substring(0, 19));
  }
}

/// How Android says one run of the app ended (Android 11 and newer).
class AppExit {
  const AppExit({
    required this.pid,
    required this.time,
    required this.reason,
    this.description = '',
    this.trace = '',
  });

  final int pid;
  final DateTime time;

  /// ANR, CRASH, CRASH_NATIVE, LOW_MEMORY, USER_REQUESTED, OTHER...
  final String reason;
  final String description;

  /// The stack dump Android kept (for an ANR), if any.
  final String trace;

  static AppExit? fromMap(Object? m) {
    if (m is! Map) return null;
    final pid = m['pid'], time = m['time'], reason = m['reason'];
    if (pid is! int || time is! int || reason is! String) return null;
    return AppExit(
      pid: pid,
      time: DateTime.fromMillisecondsSinceEpoch(time),
      reason: reason,
      description: (m['description'] as String?) ?? '',
      trace: (m['trace'] as String?) ?? '',
    );
  }

  /// Endings that mean something went wrong.
  static const Set<String> bad = {
    'ANR',
    'CRASH',
    'CRASH_NATIVE',
    'LOW_MEMORY',
    'INITIALIZATION_FAILURE',
    'EXCESSIVE_RESOURCE_USAGE',
  };
}

/// What went wrong in the last session, read from its log and from how
/// Android says it ended.
class LastSession {
  LastSession._(this.problems, this.exit);

  /// Plain sentences, newest last; empty when nothing went wrong.
  final List<String> problems;

  /// How Android says the last session ended, when it says.
  final AppExit? exit;

  bool get troubled => problems.isNotEmpty;

  /// A gap this long without a heartbeat while the app was on screen, before
  /// it was closed, means it had stopped answering.
  static const Duration frozenAfter = Duration(seconds: 30);

  static LastSession read(String? log, List<AppExit> exits) {
    final problems = <String>[];
    if (log == null || log.isEmpty) return LastSession._(problems, null);
    final lines = log.split('\n');

    int? pid;
    DateTime? lastBeat;
    var onScreen = true;
    var errors = 0, stalls = 0;
    for (final line in lines) {
      final pidAt = line.indexOf(' START pid ');
      if (pidAt >= 0) {
        pid = int.tryParse(line.substring(pidAt + 11).split(' ').first);
      }
      if (line.contains(' BEAT ')) lastBeat = HealthLog.timeOf(line);
      if (line.contains(' EVENT app ')) {
        onScreen = line.endsWith(' resumed') || line.endsWith(' inactive');
      }
      if (line.contains(' ERROR ')) errors++;
      if (line.contains(' STALL ')) stalls++;
    }
    if (errors > 0) {
      problems.add('$errors error${errors == 1 ? '' : 's'} in the app.');
    }
    if (stalls > 0) {
      problems.add(
        'The screen stopped changing while it was touched '
        '($stalls time${stalls == 1 ? '' : 's'}).',
      );
    }

    AppExit? exit;
    for (final e in exits) {
      if (e.pid == pid) {
        exit = e;
        break;
      }
    }
    if (exit != null) {
      if (AppExit.bad.contains(exit.reason)) {
        problems.add('Android ended it: ${exit.reason}.');
      } else if (onScreen &&
          lastBeat != null &&
          exit.time.difference(lastBeat) > frozenAfter) {
        final s = exit.time.difference(lastBeat).inSeconds;
        problems.add(
          'It stopped answering at ${HealthLog._stamp(lastBeat)} and was '
          'closed $s seconds later.',
        );
      }
    }
    return LastSession._(problems, exit);
  }
}
