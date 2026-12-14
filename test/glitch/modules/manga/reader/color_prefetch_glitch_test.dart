import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/manga/reader/color_prefetch_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/color_status_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_engine_glitch.dart';
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';
import 'package:material_ui/material_ui.dart';

class _Engine extends ColorEngineGlitch {
  final jobs = <String, (ColorRequestGlitch, Completer<ColorResultGlitch>)>{};
  @override
  Future<ColorResultGlitch> run(
    ColorRequestGlitch request,
    String source,
    ColorModelGlitch model,
  ) {
    final done = Completer<ColorResultGlitch>();
    jobs[source] = (request, done);
    return done.future;
  }
}

class _Amount extends ColorPrefetchAmountGlitch {
  @override
  Future<int> build() async => 2;
}

void main() {
  testWidgets('the next pages are prepared, shown and handed to upscaling', (
    tester,
  ) async {
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          effectiveMangaColorProviderGlitch(1)
              .overrideWithValue(ColorModelGlitch.v6),
          colorPrefetchAmountProviderGlitch.overrideWith(_Amount.new),
        ],
        child: Consumer(
          builder: (context, r, _) {
            ref = r..watch(colorPrefetchAmountProviderGlitch);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();
    final engine = _Engine();
    final prefetch = ColorPrefetchGlitch(engine: engine);
    final pages = [
      for (var i = 0; i < 6; i++)
        UChapDataPreload(null, null, null, true, null, i, null, i),
    ];

    expect(prefetch.beginSession(ref, 1, pages, 1, preload: 1), 2);
    expect(prefetch.add(0, 'p0'), completion(isNull));
    expect(prefetch.add(4, 'p4'), completion(isNull));
    final files = [
      for (final i in [1, 2, 3]) prefetch.add(i, 'p$i')!,
    ];
    expect(engine.jobs.keys, ['p1', 'p2', 'p3']);
    await tester.pump();
    expect(colorQueueStatusGlitch.value, [
      UpscaleStageGlitch.waiting,
      UpscaleStageGlitch.waiting,
    ]);

    engine.jobs['p2']!.$2.complete((
      outcome: ColorOutcomeGlitch.colored,
      path: 'c2',
    ));
    engine.jobs['p3']!.$2.complete((
      outcome: ColorOutcomeGlitch.failed,
      path: null,
    ));
    expect(await files[1], 'c2');
    expect(await files[2], 'p3', reason: 'the original is upscaled instead');
    await tester.pump();
    expect(colorQueueStatusGlitch.value, [
      UpscaleStageGlitch.ready,
      UpscaleStageGlitch.failed,
    ]);

    // Turning the page keeps what is near and drops what is behind.
    prefetch.beginSession(ref, 1, pages, 2, preload: 1);
    await tester.pump();
    expect(engine.jobs['p1']!.$1.cancelled, isTrue);
    expect(colorQueueStatusGlitch.value, [
      UpscaleStageGlitch.failed,
      UpscaleStageGlitch.waiting,
    ]);
    prefetch.reset();
    await tester.pump();
    expect(colorQueueStatusGlitch.value, isEmpty);
  });
}
