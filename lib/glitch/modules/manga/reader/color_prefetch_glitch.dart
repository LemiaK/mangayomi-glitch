import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/manga/reader/color_status_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_engine_glitch.dart'
    show UpscaleStageGlitch;
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';

class _Ahead {
  _Ahead(this.request);
  final ColorRequestGlitch request;
  late final Future<String?> result;
  ColorOutcomeGlitch? outcome;

  UpscaleStageGlitch get stage => switch (outcome) {
    null || ColorOutcomeGlitch.cancelled =>
      request.running
          ? UpscaleStageGlitch.processing
          : UpscaleStageGlitch.waiting,
    ColorOutcomeGlitch.failed ||
    ColorOutcomeGlitch.noMemory => UpscaleStageGlitch.failed,
    _ => UpscaleStageGlitch.ready,
  };
}

/// Colours the next pages while the current one is read.
class ColorPrefetchGlitch {
  ColorPrefetchGlitch({ColorEngineGlitch? engine})
    : engine = engine ?? ColorEngineGlitch.instance;

  static ColorPrefetchGlitch? _shown;

  final ColorEngineGlitch engine;
  final _pages = <(int, String), _Ahead>{};

  /// The pages to prepare, the current one first.
  final _slots = <int>[];
  ColorModelGlitch _model = ColorModelGlitch.off;

  /// Starts over from page [start], dropping what is no longer near it.
  /// Answers with how many pages to fetch ahead, at least [preload].
  int beginSession(
    WidgetRef ref,
    int? mangaId,
    List<UChapDataPreload> pages,
    int start, {
    required int preload,
  }) {
    final model = ref.read(effectiveMangaColorProviderGlitch(mangaId));
    if (model != _model) reset();
    _model = model;
    if (model == ColorModelGlitch.off) return preload;
    _shown = this;
    final amount = ref.read(colorPrefetchAmountProviderGlitch).value ?? 3;
    final images = <(int?, int)>{};
    _slots.clear();
    for (var i = start; i < pages.length && images.length <= amount; i++) {
      final page = pages[i];
      if (page.isTransitionPage) continue;
      // Two halves of one image are colored together.
      if (images.add((page.chapter?.id, page.index ?? i))) _slots.add(i);
    }
    _pages.removeWhere((page, ahead) {
      if (_slots.contains(page.$1)) return false;
      engine.cancel(ahead.request);
      return true;
    });
    _publish();
    return _slots.isEmpty ? preload : max(preload, _slots.last - start);
  }

  void _publish() => scheduleMicrotask(() {
    if (_shown != this) return;
    colorQueueStatusGlitch.value = [
      for (final index in _slots.skip(1))
        _pages.entries
                .where((page) => page.key.$1 == index)
                .firstOrNull
                ?.value
                .stage ??
            UpscaleStageGlitch.waiting,
    ];
  });

  /// The file to upscale for the page at [index], once it is known: the
  /// coloured one, or [path] itself when the page stays as it is. Null while
  /// pages are not coloured at all.
  Future<String?>? add(int index, String? path) {
    if (_model == ColorModelGlitch.off || path == null) return null;
    if (!_slots.contains(index)) return Future.value();
    final known = _pages[(index, path)];
    if (known != null) return known.result;
    final ahead = _Ahead(
      ColorRequestGlitch(background: true, onStage: _publish),
    );
    _pages[(index, path)] = ahead;
    return ahead.result = engine
        .run(ahead.request, path, _model)
        .then<String?>((result) {
          ahead.outcome = result.outcome;
          return switch (result.outcome) {
            ColorOutcomeGlitch.colored => result.path,
            ColorOutcomeGlitch.cancelled => null,
            _ => path,
          };
        })
        .catchError((_) {
          ahead.outcome = ColorOutcomeGlitch.failed;
          return path;
        })
        .whenComplete(_publish);
  }

  void listenSettings(
    WidgetRef ref,
    int? mangaId,
    Future<void> Function() refresh,
  ) {
    ref.listenManual(effectiveMangaColorProviderGlitch(mangaId), (_, _) {
      reset();
      if (ref.context.mounted) unawaited(refresh());
    });
    ref.listenManual(colorPrefetchAmountProviderGlitch, (_, _) {
      if (ref.context.mounted) unawaited(refresh());
    });
  }

  void reset() {
    for (final ahead in _pages.values) {
      engine.cancel(ahead.request);
    }
    _pages.clear();
    _slots.clear();
    _model = ColorModelGlitch.off;
    _publish();
  }
}
