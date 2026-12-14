import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/more/settings/color_settings_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/settings_screen_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  late Directory root;
  setUp(() {
    colorSupportedGlitch = true;
    root = Directory.systemTemp.createTempSync('color_settings');
    PathProviderPlatform.instance = _Paths(root.path);
  });
  tearDown(() => root.deleteSync(recursive: true));

  ProviderContainer open(Set<int> installed) {
    final container = ProviderContainer(
      overrides: [
        installedUpscaleModelsProviderGlitch.overrideWith(
          (ref) async => installed,
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('a series choice wins and an absent model colors nothing', () async {
    final container = open({ColorModelGlitch.unet.id});
    await container.read(installedUpscaleModelsProviderGlitch.future);
    ColorModelGlitch effective(int? id) =>
        container.read(effectiveMangaColorProviderGlitch(id));
    expect(effective(7), ColorModelGlitch.off);

    await container
        .read(mangaColorProviderGlitch.notifier)
        .set(ColorModelGlitch.v6);
    expect(
      container.read(requestedMangaColorProviderGlitch(7)),
      ColorModelGlitch.v6,
    );
    expect(effective(7), ColorModelGlitch.off, reason: 'not downloaded');

    final own = container.read(mangaColorOverrideProviderGlitch(7).notifier);
    await own.set(ColorModelGlitch.unet);
    expect(effective(7), ColorModelGlitch.unet);
    expect(effective(8), ColorModelGlitch.off);

    final restarted = open({30, 31});
    await restarted.read(installedUpscaleModelsProviderGlitch.future);
    await restarted.read(mangaColorProviderGlitch.future);
    expect(
      await restarted.read(mangaColorOverrideProviderGlitch(7).future),
      ColorModelGlitch.unet,
    );
    expect(
      restarted.read(effectiveMangaColorProviderGlitch(8)),
      ColorModelGlitch.v6,
    );

    await own.set(null);
    expect(
      Directory('${root.path}/glitch_manga_color_overrides').listSync(),
      isEmpty,
    );
  });

  test('what the reader shows is remembered', () async {
    final container = open({});
    final queue = colorOptionProviderGlitch(ColorOptionGlitch.queue);
    expect(await container.read(queue.future), isFalse);
    expect(
      await container.read(
        colorOptionProviderGlitch(ColorOptionGlitch.label).future,
      ),
      isTrue,
    );
    await container.read(queue.notifier).set(true);
    expect(await open({}).read(queue.future), isTrue);
  });

  testWidgets('only downloaded models can be chosen', (tester) async {
    tester.view
      ..physicalSize = const Size(412, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        mangaColorProviderGlitch.overrideWith(_Chosen.new),
        installedUpscaleModelsProviderGlitch.overrideWith(
          (ref) async => {ColorModelGlitch.unet.id},
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ColorSettingsGlitch()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.text('Not on this device. Download it to color pages.'),
      findsOneWidget,
    );
    for (final model in ColorModelGlitch.models) {
      expect(find.text(model.label), findsWidgets);
      expect(find.textContaining(model.subtitle(false)), findsOneWidget);
    }
    expect(find.byTooltip('Download'), findsNWidgets(2));
    expect(find.byTooltip('Delete'), findsOneWidget);

    await tester.tap(find.text('Color model'));
    await tester.pumpAndSettle();
    final choices = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data);
    expect(choices, contains('Off'));
    expect(choices, contains(ColorModelGlitch.unet.label));
    expect(choices, isNot(contains(ColorModelGlitch.v6.label)));
    expect(choices, isNot(contains(ColorModelGlitch.int8.label)));
  });

  testWidgets('without a model the row says what to do first', (tester) async {
    final container = ProviderContainer(
      overrides: [
        mangaColorProviderGlitch.overrideWith(_Nothing.new),
        installedUpscaleModelsProviderGlitch.overrideWith((ref) async => {}),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ColorSettingsGlitch()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Download a model first.'), findsOneWidget);
    expect(find.text('No installed models'), findsOneWidget);
    await tester.tap(find.text('Color model'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  test('the Glitch page offers it where it can run', () {
    expect(GlitchSettingsScreen.features, contains('color'));
    expect(GlitchSectionGlitch.of('color'), isNotNull);
  });
}

class _Chosen extends MangaColorSettingGlitch {
  @override
  Future<ColorModelGlitch> build() async => ColorModelGlitch.v6;
}

class _Nothing extends MangaColorSettingGlitch {
  @override
  Future<ColorModelGlitch> build() async => ColorModelGlitch.off;
}
