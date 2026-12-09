import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app_version.dart';
import 'health_log.dart';

/// What only Android can tell: the device, how the last runs ended, the
/// system log, and the "safe graphics" switch. Everywhere else every answer
/// is empty.
class HealthNative {
  const HealthNative();

  static const _channel = MethodChannel('boarded/health');

  /// Asks Android; null when it cannot answer within [wait] (the app must
  /// never hang waiting for its own black box).
  Future<T?> _call<T>(
    String method, [
    Object? args,
    Duration wait = const Duration(seconds: 3),
  ]) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, args).timeout(wait);
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, String>> device() async {
    final m = await _call<Map>('device');
    return {for (final e in (m ?? const {}).entries) '${e.key}': '${e.value}'};
  }

  Future<List<AppExit>> exits() async {
    final list = await _call<List>('exits');
    return [for (final m in list ?? const []) ?AppExit.fromMap(m)];
  }

  Future<String> systemLog() async =>
      await _call<String>('systemLog', null, const Duration(seconds: 10)) ?? '';

  /// Whether the app draws with the older, simpler graphics engine.
  Future<bool?> safeGraphics() => _call<bool>('getSafeGraphics');

  /// Takes effect the next time the app opens.
  Future<void> setSafeGraphics(bool on) => _call<void>('setSafeGraphics', on);

  bool get canSwitchGraphics => !kIsWeb && Platform.isAndroid;
}

/// Watches the running app and keeps a [HealthLog]: every [beat] a line with
/// the memory, the frames drawn and the touches; errors; what is on screen.
class Health {
  Health(
    this.log, {
    this.native = const HealthNative(),
    this.beat = const Duration(seconds: 5),
  });

  final HealthLog log;
  final HealthNative native;
  final Duration beat;

  /// What went wrong last time (known once [start] has finished).
  LastSession last = LastSession.read(null, const []);

  Map<String, String> _device = const {};
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  int _frames = 0, _touches = 0, _stalled = 0;
  Duration _worstBuild = Duration.zero, _worstRaster = Duration.zero;

  /// The app's data folder; null when there is none (tests).
  static Future<Health?> open() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return Health(HealthLog(Directory('${dir.path}/health')));
    } catch (_) {
      return null;
    }
  }

  /// Starts the session: reads how the last one ended, writes the header,
  /// catches errors and starts the heartbeat.
  Future<void> start() async {
    _device = await native.device();
    final previous = log.start([
      'pid $pid',
      'Boarded $appVersion on ${_platform()}',
      'graphics ${ui.ImageFilter.isShaderFilterSupported ? 'impeller' : 'skia'}',
      for (final e in _device.entries) '${e.key} ${e.value}',
    ]);
    last = LastSession.read(previous, await native.exits());
    _catchErrors();
    SchedulerBinding.instance.addTimingsCallback(_timings);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) => log.write('EVENT', 'app ${s.name}'),
    );
    _timer = Timer.periodic(beat, (_) => tick());
  }

  static String _platform() => kIsWeb
      ? 'web'
      : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

  FlutterExceptionHandler? _oldFlutterError;
  ui.ErrorCallback? _oldPlatformError;

  void _catchErrors() {
    final flutter = _oldFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      log.error(details.exceptionAsString(), details.stack);
      flutter?.call(details);
    };
    final platform = _oldPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      log.error('$error', stack);
      return platform?.call(error, stack) ?? false;
    };
  }

  void _timings(List<ui.FrameTiming> timings) {
    _frames += timings.length;
    for (final t in timings) {
      if (t.buildDuration > _worstBuild) _worstBuild = t.buildDuration;
      if (t.rasterDuration > _worstRaster) _worstRaster = t.rasterDuration;
    }
  }

  void _pointer(PointerEvent e) {
    if (e is PointerDownEvent) _touches++;
  }

  /// Something worth knowing happened (a mode, a file opened...).
  void event(String what) => log.write('EVENT', what);

  /// One heartbeat line; a STALL line when the screen was touched but drew
  /// nothing for two beats in a row.
  @visibleForTesting
  void tick() {
    String mb(int bytes) => (bytes / (1 << 20)).toStringAsFixed(0);
    final images = PaintingBinding.instance.imageCache;
    log.write(
      'BEAT',
      'mem ${mb(ProcessInfo.currentRss)} MB (top ${mb(ProcessInfo.maxRss)}) '
          'pictures ${mb(images.currentSizeBytes)} MB '
          'frames $_frames (slowest build ${_worstBuild.inMilliseconds} ms, '
          'draw ${_worstRaster.inMilliseconds} ms) touches $_touches',
    );
    _stalled = _touches > 0 && _frames == 0 ? _stalled + 1 : 0;
    if (_stalled == 2) {
      log.write(
        'STALL',
        'touched, but nothing drawn for ${beat.inSeconds * 2} seconds',
      );
    }
    _frames = _touches = 0;
    _worstBuild = _worstRaster = Duration.zero;
  }

  /// The text to send: device, what went wrong, both sessions' logs and the
  /// system log.
  Future<String> report() async {
    final b = StringBuffer()
      ..writeln('Boarded crash report')
      ..writeln('Made ${clock.now()}')
      ..writeln('Boarded $appVersion on ${_platform()}');
    for (final e in _device.entries) {
      b.writeln('${e.key}: ${e.value}');
    }
    b
      ..writeln()
      ..writeln('== Last time ==');
    if (last.troubled) {
      last.problems.forEach(b.writeln);
    } else {
      b.writeln('Nothing went wrong that the app noticed.');
    }
    final exit = last.exit;
    if (exit != null) {
      b.writeln(
        'Android: ${exit.reason} at ${exit.time} ${exit.description}'.trim(),
      );
      if (exit.trace.isNotEmpty) {
        b
          ..writeln()
          ..writeln('== What the app was doing (Android) ==')
          ..writeln(exit.trace);
      }
    }
    String tail(String text, int lines) {
      final all = text.trimRight().split('\n');
      return all.length <= lines
          ? all.join('\n')
          : '[${all.length - lines} older lines left out]\n'
                '${all.skip(all.length - lines).join('\n')}';
    }

    String previous = '';
    try {
      if (log.previous.existsSync()) previous = log.previous.readAsStringSync();
    } catch (_) {}
    b
      ..writeln()
      ..writeln('== Last session ==')
      ..writeln(previous.isEmpty ? '(none)' : tail(previous, 500))
      ..writeln()
      ..writeln('== This session ==')
      ..writeln(tail(log.read(), 200));
    final system = await native.systemLog();
    if (system.isNotEmpty) {
      b
        ..writeln()
        ..writeln('== System log ==')
        ..writeln(tail(system, 400));
    }
    return b.toString();
  }

  void dispose() {
    FlutterError.onError = _oldFlutterError;
    PlatformDispatcher.instance.onError = _oldPlatformError;
    _timer?.cancel();
    _lifecycle?.dispose();
    SchedulerBinding.instance.removeTimingsCallback(_timings);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
    log.close();
  }
}
