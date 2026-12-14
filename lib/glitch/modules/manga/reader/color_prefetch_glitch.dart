import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';

/// Colours the next pages while the current one is read.
class ColorPrefetchGlitch {
  ColorPrefetchGlitch({ColorEngineGlitch? engine})
    : engine = engine ?? ColorEngineGlitch.instance;

  /// Pages made ready after the current one, unless upscaling takes more.
  static const _least = 3;

  final ColorEngineGlitch engine;
  final _pages =
      <(int, String), ({ColorRequestGlitch request, Future<String?> result})>{};
  ColorModelGlitch _model = ColorModelGlitch.off;
  int _first = 0, _last = 0;

  /// Starts over from page [start], dropping what is no longer near it.
  /// Answers with how many pages to fetch ahead, at least [preload].
  int beginSession(
    WidgetRef ref,
    int? mangaId,
    int start, {
    required int toUpscale,
    required int preload,
  }) {
    final model = ref.read(effectiveMangaColorProviderGlitch(mangaId));
    if (model != _model) reset();
    _model = model;
    if (model == ColorModelGlitch.off) return preload;
    final ahead = max(_least, toUpscale);
    _first = start;
    _last = start + ahead;
    _pages.removeWhere((page, entry) {
      if (_near(page.$1)) return false;
      engine.cancel(entry.request);
      return true;
    });
    return max(preload, ahead);
  }

  bool _near(int index) => index >= _first && index <= _last;

  /// The file to upscale for the page at [index], once it is known: the
  /// coloured one, or [path] itself when the page stays as it is. Null while
  /// pages are not coloured at all.
  Future<String?>? add(int index, String? path) {
    if (_model == ColorModelGlitch.off || path == null) return null;
    if (!_near(index)) return Future.value();
    return _pages.putIfAbsent((index, path), () {
      final request = ColorRequestGlitch(background: true);
      return (
        request: request,
        result: engine
            .run(request, path, _model)
            .then<String?>(
              (result) => switch (result.outcome) {
                ColorOutcomeGlitch.colored => result.path,
                ColorOutcomeGlitch.cancelled => null,
                _ => path,
              },
            )
            .catchError((_) => path),
      );
    }).result;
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
  }

  void reset() {
    for (final entry in _pages.values) {
      engine.cancel(entry.request);
    }
    _pages.clear();
    _model = ColorModelGlitch.off;
  }
}
