import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:mangayomi/glitch/providers/neural_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/download_manager/upscaled_image_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:mangayomi/utils/log/logger.dart';
import 'package:path_provider/path_provider.dart';

enum ColorOutcomeGlitch {
  colored,

  /// The page has colours of its own, or is a long strip.
  original,
  failed,
  noMemory,
  cancelled,
}

typedef ColorResultGlitch = ({ColorOutcomeGlitch outcome, String? path});

/// Colours [source] into [target]; answers with the native side's status.
typedef ColorProcessGlitch = Future<int> Function(
  int id,
  ColorModelGlitch model,
  String modelPath,
  String source,
  String target,
);

/// Someone waiting for a page. Pages in [background] are not on screen yet and
/// give way to the ones that are.
class ColorRequestGlitch {
  ColorRequestGlitch({this.background = false});
  bool background;
  bool get cancelled => _cancelled;
  bool _cancelled = false;
}

class _Task {
  _Task(this.key, this.source, this.model, this.target);
  final String key, source, target;
  final ColorModelGlitch model;
  final requests = <ColorRequestGlitch>{};
  final done = Completer<ColorResultGlitch>();
  int id = 0;
  bool stopped = false;
  bool get background => requests.every((request) => request.background);
}

/// Colours pages one at a time and keeps the results on disk.
class ColorEngineGlitch {
  ColorEngineGlitch({
    this.directory = getTemporaryDirectory,
    this.process = _native,
    this.cancelNative = _cancelNative,
    this._store,
    this.cacheBytes = 256 * 1024 * 1024,
  });

  static final instance = ColorEngineGlitch();
  static const _channel = MethodChannel('glitch/image_color');

  /// Part of every result's name; raise it when the same page and model would
  /// come out differently.
  static const _revision = 1;

  final Future<Directory> Function() directory;
  final ColorProcessGlitch process;
  final void Function(int id) cancelNative;
  final int cacheBytes;
  final UpscaleModelStoreGlitch? _store;
  UpscaleModelStoreGlitch get store =>
      _store ?? UpscaleModelStoreGlitch.instance;

  final _tasks = <String, _Task>{};

  /// Pages that will not come out differently if tried again.
  final _settled = <String, ColorOutcomeGlitch>{};
  _Task? _active;
  int _lastId = 0;
  int _untilPrune = 0;

  static Future<int> _native(
    int id,
    ColorModelGlitch model,
    String modelPath,
    String source,
    String target,
  ) async {
    await NeuralEngineGlitch.load();
    return await _channel.invokeMethod<int>('run', {
          'id': id,
          'kind': model.name,
          'model': modelPath,
          'source': source,
          'target': target,
          if (NeuralEngineGlitch.ready) 'runtime': NeuralEngineGlitch.npuDir,
        }) ??
        -1;
  }

  static void _cancelNative(int id) =>
      unawaited(_channel.invokeMethod<void>('cancel', {'id': id}));

  Future<ColorResultGlitch> run(
    ColorRequestGlitch request,
    String source,
    ColorModelGlitch model,
  ) async {
    const cancelled = (outcome: ColorOutcomeGlitch.cancelled, path: null);
    final stat = await File(source).stat();
    if (stat.type != FileSystemEntityType.file) {
      return (outcome: ColorOutcomeGlitch.failed, path: null);
    }
    final key = sha1
        .convert(
          utf8.encode(
            '$source|${stat.size}|${stat.modified.millisecondsSinceEpoch}|'
            '${model.name}|$_revision',
          ),
        )
        .toString();
    final settled = _settled[key];
    if (settled != null) return (outcome: settled, path: null);
    final folder = Directory('${(await directory()).path}/glitch_color');
    await folder.create(recursive: true);
    final target = File('${folder.path}/$key.jpg');
    if (await target.exists()) {
      try {
        // The oldest files go first when the cache is full.
        await target.setLastModified(DateTime.now());
      } on FileSystemException catch (_) {}
      return (outcome: ColorOutcomeGlitch.colored, path: target.path);
    }
    if (request.cancelled) return cancelled;
    final task = _tasks.putIfAbsent(
      key,
      () => _Task(key, source, model, target.path),
    );
    task.requests.add(request);
    _pump();
    final result = await task.done.future;
    return request.cancelled ? cancelled : result;
  }

  void cancel(ColorRequestGlitch request) {
    if (request._cancelled) return;
    request._cancelled = true;
    for (final task in _tasks.values.toList()) {
      if (!task.requests.remove(request) || task.requests.isNotEmpty) continue;
      if (identical(task, _active)) {
        _stop(task);
      } else {
        _tasks.remove(task.key);
        task.done.complete((outcome: ColorOutcomeGlitch.cancelled, path: null));
      }
    }
  }

  /// Puts the page [request] waits for ahead of the ones not on screen.
  void promote(ColorRequestGlitch request) {
    request.background = false;
    _pump();
  }

  void _stop(_Task task) {
    if (task.stopped) return;
    task.stopped = true;
    if (task.id != 0) cancelNative(task.id);
  }

  void _pump() {
    final active = _active;
    final urgent = _tasks.values
        .where((task) => !identical(task, active) && !task.background)
        .firstOrNull;
    if (active != null) {
      // It starts over once the page on screen is done.
      if (urgent != null && active.background) _stop(active);
      return;
    }
    final task = urgent ?? _tasks.values.firstOrNull;
    if (task == null) return;
    _active = task;
    unawaited(_execute(task));
  }

  Future<void> _execute(_Task task) async {
    task
      ..stopped = false
      ..id = 0;
    var outcome = ColorOutcomeGlitch.failed;
    String? model;
    try {
      model = await store.acquire(task.model.id);
      if (task.stopped) {
        outcome = ColorOutcomeGlitch.cancelled;
      } else if (model != null) {
        final part = '${task.target}.part';
        task.id = ++_lastId;
        outcome = switch (await process(
          task.id,
          task.model,
          '$model/model.onnx',
          task.source,
          part,
        )) {
          0 => ColorOutcomeGlitch.colored,
          1 => ColorOutcomeGlitch.original,
          -2 => ColorOutcomeGlitch.cancelled,
          -3 => ColorOutcomeGlitch.noMemory,
          _ => ColorOutcomeGlitch.failed,
        };
        if (outcome == ColorOutcomeGlitch.colored) {
          if (await isUpscaledImageGlitch(task.source)) {
            // Colouring kept its size, so it is not upscaled a second time.
            await writeUpscaledImageGlitch(part, task.target);
            await File(part).delete();
          } else {
            await File(part).rename(task.target);
          }
          await _prune(File(task.target).parent);
        }
        if (outcome == ColorOutcomeGlitch.original ||
            outcome == ColorOutcomeGlitch.failed) {
          _settled[task.key] = outcome;
        }
      }
    } catch (error) {
      outcome = ColorOutcomeGlitch.failed;
      AppLogger.log('Page coloring failed: $error', logLevel: LogLevel.error);
    } finally {
      if (model != null) store.release(task.model.id);
    }
    _active = null;
    if (outcome != ColorOutcomeGlitch.cancelled || task.requests.isEmpty) {
      _tasks.remove(task.key);
      task.done.complete((
        outcome: outcome,
        path: outcome == ColorOutcomeGlitch.colored ? task.target : null,
      ));
    }
    _pump();
  }

  Future<void> _prune(Directory folder) async {
    if (_untilPrune-- > 0) return;
    _untilPrune = 16;
    final files = <(File, FileStat)>[
      await for (final file in folder.list())
        if (file is File) (file, await file.stat()),
    ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var bytes = 0;
    for (final (file, stat) in files) {
      bytes += stat.size;
      if (bytes <= cacheBytes) continue;
      try {
        await file.delete();
      } on FileSystemException catch (_) {}
    }
  }
}
