import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/manga/reader/color_page_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/color_status_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/upscale_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/upscale_options_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

class _Engine extends ColorEngineGlitch {
  final requests = <(ColorRequestGlitch, String, ColorModelGlitch)>[];
  final results = <Completer<ColorResultGlitch>>[];
  final cancelled = <ColorRequestGlitch>[];
  final promoted = <ColorRequestGlitch>[];

  @override
  Future<ColorResultGlitch> run(
    ColorRequestGlitch request,
    String source,
    ColorModelGlitch model,
  ) {
    requests.add((request, source, model));
    results.add(Completer());
    return results.last.future;
  }

  @override
  void cancel(ColorRequestGlitch request) {
    cancelled.add(request);
    super.cancel(request);
  }

  @override
  void promote(ColorRequestGlitch request) {
    promoted.add(request);
    super.promote(request);
  }
}

class _Upscale extends MangaUpscaleSettingGlitch {
  @override
  Future<MangaUpscaleModeGlitch> build() async =>
      MangaUpscaleModeGlitch.anime4k;
}

class _Option extends UpscaleOptionSettingGlitch {
  _Option(super.option);
  @override
  Future<bool> build() async => false;
}

class _ColorOption extends ColorOptionSettingGlitch {
  _ColorOption(super.option);
  @override
  Future<bool> build() async => option.defaultValue;
}

void main() {
  late _Engine engine;
  late List<(UChapDataPreload, int)> shown;
  late List<String> upscaled;
  late ProviderContainer container;
  var missing = false;
  final model = NotifierProvider<_Model, ColorModelGlitch>(_Model.new);

  UChapDataPreload page(String path, {Rect? rect}) => UChapDataPreload(
    null,
    null,
    null,
    true,
    null,
    0,
    null,
    0,
    localImagePath: path,
    srcRect: rect,
  );

  setUp(() {
    missing = false;
    engine = _Engine();
    shown = [];
    upscaled = [];
    container = ProviderContainer(
      overrides: [
        colorEngineProviderGlitch.overrideWithValue(engine),
        effectiveMangaColorProviderGlitch(null)
            .overrideWith((ref) => ref.watch(model)),
        mangaColorMissingProviderGlitch(null).overrideWith((ref) => missing),
        availableMangaUpscaleModesProviderGlitch.overrideWith(
          (ref) => MangaUpscaleModeGlitch.local,
        ),
        mangaUpscaleProviderGlitch.overrideWith(_Upscale.new),
        for (final option in UpscaleOptionGlitch.values)
          upscaleOptionProviderGlitch(option)
              .overrideWith(() => _Option(option)),
        for (final option in ColorOptionGlitch.values)
          colorOptionProviderGlitch(option)
              .overrideWith(() => _ColorOption(option)),
        upscaleRunnerProviderGlitch.overrideWithValue((_, path, _) async {
          upscaled.add(path);
          return null;
        }),
      ],
    );
  });
  tearDown(() => container.dispose());

  Future<void> pump(
    WidgetTester tester,
    UChapDataPreload data, {
    bool visible = true,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: MangaColorGlitch(
            data: data,
            image: FileImage(File(data.localImagePath!)),
            visible: visible,
            builder: (data, scale, ready) {
              shown.add((data, scale));
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Color dot(WidgetTester tester) => tester
      .widget<ShioriStatusDot>(
        find.byKey(const ValueKey('color-current-stage')),
      )
      .color;

  testWidgets('a chosen model that is not on the device is named', (
    tester,
  ) async {
    missing = true;
    await pump(tester, page('/page.png'));
    expect(find.text('Original · No color model'), findsOneWidget);
    expect(dot(tester), ShioriStatusColors.failed);
    expect(engine.requests, isEmpty);
  });

  testWidgets('the colored page replaces the original, then is upscaled', (
    tester,
  ) async {
    container.read(model.notifier).set(ColorModelGlitch.v6);
    const rect = Rect.fromLTWH(0, 0, 30, 40);
    final data = page('/page.png', rect: rect);
    await pump(tester, data);
    await settle(tester);
    expect(engine.requests.single.$2, '/page.png');
    expect(shown.last.$1, same(data));
    expect(find.text('Waiting to color · Light V6'), findsOneWidget);
    expect(dot(tester), Colors.white38);
    expect(upscaled, isEmpty, reason: 'the original is about to be replaced');

    engine.results.single.complete((
      outcome: ColorOutcomeGlitch.colored,
      path: '/colored.jpg',
    ));
    await settle(tester);
    expect(shown.last.$1.localImagePath, '/colored.jpg');
    expect(shown.last.$1.srcRect, rect);
    expect(shown.last.$2, 1);
    expect(find.text('Colored · Light V6'), findsOneWidget);
    expect(dot(tester), ShioriStatusColors.ready);
    expect(upscaled, ['/colored.jpg']);
  });

  testWidgets('a page in color says so and goes on to upscaling', (
    tester,
  ) async {
    container.read(model.notifier).set(ColorModelGlitch.int8);
    final data = page('/page.png');
    await pump(tester, data);
    engine.results.single.complete((
      outcome: ColorOutcomeGlitch.inColor,
      path: null,
    ));
    await settle(tester);
    expect(shown.last.$1, same(data));
    expect(find.text('Original · In color'), findsOneWidget);
    expect(find.byKey(const ValueKey('color-current-stage')), findsNothing);
    expect(upscaled, ['/page.png']);
  });

  testWidgets('changing or turning off the model drops the old result', (
    tester,
  ) async {
    container.read(model.notifier).set(ColorModelGlitch.v6);
    final data = page('/page.png');
    await pump(tester, data);
    container.read(model.notifier).set(ColorModelGlitch.unet);
    await tester.pump();
    expect(engine.cancelled.single, engine.requests.first.$1);
    expect(engine.requests.last.$3, ColorModelGlitch.unet);
    engine.results.last.complete((
      outcome: ColorOutcomeGlitch.colored,
      path: '/colored.jpg',
    ));
    await settle(tester);
    expect(shown.last.$1.localImagePath, '/colored.jpg');
    container.read(model.notifier).set(ColorModelGlitch.off);
    await tester.pump();
    expect(shown.last.$1, same(data));
    expect(engine.requests, hasLength(2));
    expect(find.byType(ColorStatusGlitch), findsNothing);
  });

  testWidgets('a page waits its turn until it is on screen', (tester) async {
    container.read(model.notifier).set(ColorModelGlitch.v6);
    final data = page('/page.png');
    await pump(tester, data, visible: false);
    expect(engine.requests.single.$1.background, isTrue);
    await pump(tester, data);
    expect(engine.promoted.single, engine.requests.single.$1);
    await tester.pumpWidget(const SizedBox());
    expect(engine.cancelled, [engine.requests.single.$1]);
  });

  testWidgets('low memory is named and tried again on return', (tester) async {
    container.read(model.notifier).set(ColorModelGlitch.v6);
    final data = page('/page.png');
    await pump(tester, data);
    engine.results.single.complete((
      outcome: ColorOutcomeGlitch.noMemory,
      path: null,
    ));
    await settle(tester);
    expect(find.text('Original · Not enough memory'), findsOneWidget);
    expect(dot(tester), ShioriStatusColors.failed);
    await pump(tester, data, visible: false);
    expect(engine.requests, hasLength(1));
    await pump(tester, data);
    expect(engine.requests, hasLength(2));
  });
}

class _Model extends Notifier<ColorModelGlitch> {
  @override
  ColorModelGlitch build() => ColorModelGlitch.off;
  void set(ColorModelGlitch value) => state = value;
}
