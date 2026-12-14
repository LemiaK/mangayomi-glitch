import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';

class _Store extends UpscaleModelStoreGlitch {
  int held = 0;
  bool missing = false;
  @override
  Future<String?> acquire(int mode) async {
    if (missing) return null;
    held++;
    return '/models/$mode';
  }

  @override
  void release(int mode) => held--;
}

void main() {
  late Directory root;
  late _Store store;
  late ColorEngineGlitch engine;
  final started = <String>[];
  final running = <int, Completer<int>>{};

  Future<String> page(String name) async {
    final file = File('${root.path}/$name');
    await file.writeAsString(name);
    return file.path;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  setUp(() async {
    root = await Directory.systemTemp.createTemp('color_engine');
    store = _Store();
    started.clear();
    running.clear();
    engine = ColorEngineGlitch(
      directory: () async => root,
      store: store,
      process: (id, model, modelPath, source, target) async {
        started.add('${source.split(RegExp(r'[/\\]')).last}:$modelPath');
        final status = await (running[id] = Completer<int>()).future;
        if (status == 0) await File(target).writeAsString('colored');
        return status;
      },
      cancelNative: (id) => running[id]?.complete(-2),
    );
  });
  tearDown(() => root.delete(recursive: true));

  test('one page is colored once for everyone and kept', () async {
    final source = await page('a');
    final results = [
      engine.run(
        ColorRequestGlitch(background: true),
        source,
        ColorModelGlitch.v6,
      ),
      engine.run(ColorRequestGlitch(), source, ColorModelGlitch.v6),
    ];
    await settle();
    expect(started, ['a:/models/30/model.onnx']);
    running[1]!.complete(0);
    final [first, second] = await Future.wait(results);
    expect(first.outcome, ColorOutcomeGlitch.colored);
    expect(await File(first.path!).readAsString(), 'colored');
    expect(second.path, first.path);

    final again = await engine.run(
      ColorRequestGlitch(),
      source,
      ColorModelGlitch.v6,
    );
    expect(again.path, first.path);
    expect(started, hasLength(1));
    expect(store.held, 0);
  });

  test('the page on screen goes first and the other starts over', () async {
    final ahead = engine.run(
      ColorRequestGlitch(background: true),
      await page('ahead'),
      ColorModelGlitch.int8,
    );
    await settle();
    final shown = engine.run(
      ColorRequestGlitch(),
      await page('shown'),
      ColorModelGlitch.int8,
    );
    await settle();
    expect(started.map((s) => s.split(':').first), ['ahead', 'shown']);
    running[2]!.complete(0);
    expect((await shown).outcome, ColorOutcomeGlitch.colored);
    await settle();
    expect(started.last, startsWith('ahead'));
    running[3]!.complete(0);
    expect((await ahead).outcome, ColorOutcomeGlitch.colored);
  });

  test('a page nobody waits for is dropped', () async {
    final active = ColorRequestGlitch();
    final queued = ColorRequestGlitch();
    final results = [
      engine.run(active, await page('a'), ColorModelGlitch.unet),
      engine.run(queued, await page('b'), ColorModelGlitch.unet),
    ];
    await settle();
    engine
      ..cancel(queued)
      ..cancel(active);
    for (final result in await Future.wait(results)) {
      expect(result.outcome, ColorOutcomeGlitch.cancelled);
    }
    expect(started, hasLength(1));
    expect(store.held, 0);
  });

  test('a page left as it is is not tried again, low memory is', () async {
    final source = await page('a');
    Future<ColorOutcomeGlitch> run(ColorModelGlitch model, int status) async {
      final result = engine.run(ColorRequestGlitch(), source, model);
      await settle();
      final open = running.values.where((job) => !job.isCompleted);
      if (open.isNotEmpty) open.single.complete(status);
      return (await result).outcome;
    }

    expect(await run(ColorModelGlitch.v6, 1), ColorOutcomeGlitch.original);
    expect(await run(ColorModelGlitch.v6, 0), ColorOutcomeGlitch.original);
    expect(started, hasLength(1));
    expect(await run(ColorModelGlitch.unet, -3), ColorOutcomeGlitch.noMemory);
    expect(await run(ColorModelGlitch.unet, 0), ColorOutcomeGlitch.colored);
  });

  test('a deleted model fails without blocking the next page', () async {
    store.missing = true;
    final source = await page('a');
    final failed = await engine.run(
      ColorRequestGlitch(),
      source,
      ColorModelGlitch.v6,
    );
    expect(failed.outcome, ColorOutcomeGlitch.failed);
    store.missing = false;
    final retried = engine.run(
      ColorRequestGlitch(),
      source,
      ColorModelGlitch.v6,
    );
    await settle();
    running[1]!.complete(0);
    expect((await retried).outcome, ColorOutcomeGlitch.colored);
  });

  test('the oldest pages leave when the cache is full', () async {
    final small = ColorEngineGlitch(
      directory: () async => root,
      store: store,
      cacheBytes: 10,
      process: (id, model, modelPath, source, target) async {
        await File(target).writeAsString('12345678');
        return 0;
      },
    );
    final paths = <String>[];
    for (var i = 0; i < 18; i++) {
      final result = await small.run(
        ColorRequestGlitch(),
        await page('p$i'),
        ColorModelGlitch.v6,
      );
      paths.add(result.path!);
    }
    expect(await File(paths.last).exists(), isTrue);
    expect(await File(paths.first).exists(), isFalse);
  });
}
